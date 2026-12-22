package com.spendtrack.app

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.provider.Telephony
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.spendtrack.app/sms"
        private const val STREAM_CHANNEL = "com.spendtrack.app/sms_stream"
        private const val SMS_PERMISSION_REQUEST_CODE = 4207
    }

    private var pendingPermissionResult: MethodChannel.Result? = null
    private var smsReceiver: SmsBroadcastReceiver? = null
    private var smsEventSink: EventChannel.EventSink? = null
    private val smsQueryExecutor: ExecutorService = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "checkSmsPermission" -> {
                        val granted = hasReadSmsPermission()
                        result.success(if (granted) "granted" else "denied")
                    }

                    "requestSmsPermission" -> {
                        if (hasReadSmsPermission()) {
                            result.success("granted")
                        } else if (pendingPermissionResult != null) {
                            result.error("IN_PROGRESS", "Permission request already active", null)
                        } else {
                            pendingPermissionResult = result
                            val permissionsToRequest = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                                arrayOf(
                                    Manifest.permission.READ_SMS,
                                    Manifest.permission.RECEIVE_SMS,
                                    Manifest.permission.POST_NOTIFICATIONS
                                )
                            } else {
                                arrayOf(
                                    Manifest.permission.READ_SMS,
                                    Manifest.permission.RECEIVE_SMS
                                )
                            }
                            ActivityCompat.requestPermissions(
                                this,
                                permissionsToRequest,
                                SMS_PERMISSION_REQUEST_CODE
                            )
                        }
                    }

                    "openAppSettings" -> {
                        try {
                            val intent = Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.fromParts("package", packageName, null)
                            )
                            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }

                    "readInboxSms" -> {
                        if (!hasReadSmsPermission()) {
                            result.success(emptyList<Map<String, Any>>())
                            return@setMethodCallHandler
                        }
                        val requestedLimit = call.argument<Int>("limit") ?: 0
                        val safeLimit = if (requestedLimit <= 0) Int.MAX_VALUE else requestedLimit
                        val sinceMs = call.argument<Number>("sinceMs")?.toLong()
                        smsQueryExecutor.execute {
                            val messages = queryInboxSms(safeLimit, sinceMs)
                            runOnUiThread {
                                result.success(messages)
                            }
                        }
                    }

                    "readInboxSmsPage" -> {
                        if (!hasReadSmsPermission()) {
                            result.success(
                                mapOf(
                                    "messages" to emptyList<Map<String, Any>>(),
                                    "totalCount" to 0,
                                    "nextOffset" to 0,
                                    "hasMore" to false
                                )
                            )
                            return@setMethodCallHandler
                        }
                        val pageSize = (call.argument<Int>("pageSize") ?: 400).coerceIn(1, 1000)
                        val offset = (call.argument<Int>("offset") ?: 0).coerceAtLeast(0)
                        val sinceMs = call.argument<Number>("sinceMs")?.toLong()
                        smsQueryExecutor.execute {
                            val page = queryInboxSmsPage(pageSize, offset, sinceMs)
                            runOnUiThread {
                                result.success(page)
                            }
                        }
                    }

                    "showTransactionNotification" -> {
                        val title = call.argument<String>("title") ?: "SpendTrack"
                        val message = call.argument<String>("message") ?: "New transaction detected"
                        showAndroidNotification(title, message)
                        result.success(null)
                    }

                    else -> result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, STREAM_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    smsEventSink = events
                    registerLiveSmsReceiver()
                }

                override fun onCancel(arguments: Any?) {
                    unregisterLiveSmsReceiver()
                    smsEventSink = null
                }
            })
    }

    private fun registerLiveSmsReceiver() {
        if (smsReceiver != null) return
        val receiver = SmsBroadcastReceiver { payload ->
            runOnUiThread {
                smsEventSink?.success(payload)
            }
        }
        val filter = IntentFilter(Telephony.Sms.Intents.SMS_RECEIVED_ACTION)
        // Require system BROADCAST_SMS permission so untrusted apps cannot spoof bank SMS intents
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(
                receiver,
                filter,
                Manifest.permission.BROADCAST_SMS,
                null,
                RECEIVER_EXPORTED
            )
        } else {
            @Suppress("DEPRECATION")
            registerReceiver(
                receiver,
                filter,
                Manifest.permission.BROADCAST_SMS,
                null
            )
        }
        smsReceiver = receiver
    }

    private fun unregisterLiveSmsReceiver() {
        val receiver = smsReceiver ?: return
        try {
            unregisterReceiver(receiver)
        } catch (_: Exception) {
        }
        smsReceiver = null
    }

    override fun onDestroy() {
        unregisterLiveSmsReceiver()
        smsQueryExecutor.shutdownNow()
        super.onDestroy()
    }

    private fun hasReadSmsPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.READ_SMS
        ) == PackageManager.PERMISSION_GRANTED
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == SMS_PERMISSION_REQUEST_CODE) {
            val result = pendingPermissionResult
            pendingPermissionResult = null
            if (result != null) {
                val granted = grantResults.isNotEmpty() &&
                    grantResults[0] == PackageManager.PERMISSION_GRANTED
                if (granted) {
                    result.success("granted")
                } else {
                    val permanentlyDenied = !ActivityCompat.shouldShowRequestPermissionRationale(
                        this,
                        Manifest.permission.READ_SMS
                    )
                    result.success(if (permanentlyDenied) "permanentlyDenied" else "denied")
                }
            }
        }
    }

    private fun queryInboxSms(limit: Int, sinceMs: Long?): List<Map<String, Any>> {
        val list = mutableListOf<Map<String, Any>>()
        val projection = arrayOf(
            Telephony.Sms._ID,
            Telephony.Sms.ADDRESS,
            Telephony.Sms.BODY,
            Telephony.Sms.DATE
        )
        val selection = if (sinceMs != null) "${Telephony.Sms.DATE} > ?" else null
        val selectionArgs = if (sinceMs != null) arrayOf(sinceMs.toString()) else null

        try {
            contentResolver.query(
                Telephony.Sms.Inbox.CONTENT_URI,
                projection,
                selection,
                selectionArgs,
                "${Telephony.Sms.DATE} DESC"
            )?.use { cursor ->
                val idCol = cursor.getColumnIndexOrThrow(Telephony.Sms._ID)
                val senderCol = cursor.getColumnIndexOrThrow(Telephony.Sms.ADDRESS)
                val bodyCol = cursor.getColumnIndexOrThrow(Telephony.Sms.BODY)
                val dateCol = cursor.getColumnIndexOrThrow(Telephony.Sms.DATE)

                var count = 0
                while (cursor.moveToNext() && count < limit) {
                    val id = cursor.getString(idCol) ?: ""
                    val sender = cursor.getString(senderCol) ?: "UNKNOWN"
                    val body = cursor.getString(bodyCol) ?: ""
                    val dateMs = cursor.getLong(dateCol)

                    if (body.isNotBlank()) {
                        list.add(
                            mapOf(
                                "id" to id,
                                "sender" to sender,
                                "body" to body,
                                "dateMs" to dateMs
                            )
                        )
                        count++
                    }
                }
            }
        } catch (_: Exception) {
            return emptyList()
        }
        return list
    }

    private fun queryInboxSmsPage(limit: Int, offset: Int, sinceMs: Long?): Map<String, Any> {
        val list = mutableListOf<Map<String, Any>>()
        val projection = arrayOf(
            Telephony.Sms._ID,
            Telephony.Sms.ADDRESS,
            Telephony.Sms.BODY,
            Telephony.Sms.DATE
        )
        val selection = if (sinceMs != null) "${Telephony.Sms.DATE} > ?" else null
        val selectionArgs = if (sinceMs != null) arrayOf(sinceMs.toString()) else null
        var totalCount = 0
        var nextOffset = offset
        var hasMore = false

        try {
            contentResolver.query(
                Telephony.Sms.Inbox.CONTENT_URI,
                projection,
                selection,
                selectionArgs,
                "${Telephony.Sms.DATE} DESC"
            )?.use { cursor ->
                totalCount = cursor.count
                if (offset < totalCount && cursor.moveToPosition(offset)) {
                    val idCol = cursor.getColumnIndexOrThrow(Telephony.Sms._ID)
                    val senderCol = cursor.getColumnIndexOrThrow(Telephony.Sms.ADDRESS)
                    val bodyCol = cursor.getColumnIndexOrThrow(Telephony.Sms.BODY)
                    val dateCol = cursor.getColumnIndexOrThrow(Telephony.Sms.DATE)

                    var scannedInPage = 0
                    do {
                        val id = cursor.getString(idCol) ?: ""
                        val sender = cursor.getString(senderCol) ?: "UNKNOWN"
                        val body = cursor.getString(bodyCol) ?: ""
                        val dateMs = cursor.getLong(dateCol)
                        nextOffset++
                        scannedInPage++

                        if (body.isNotBlank()) {
                            list.add(
                                mapOf(
                                    "id" to id,
                                    "sender" to sender,
                                    "body" to body,
                                    "dateMs" to dateMs
                                )
                            )
                        }
                    } while (scannedInPage < limit && cursor.moveToNext())
                    hasMore = nextOffset < totalCount
                }
            }
        } catch (_: Exception) {
            return mapOf(
                "messages" to emptyList<Map<String, Any>>(),
                "totalCount" to 0,
                "nextOffset" to offset,
                "hasMore" to false
            )
        }
        return mapOf(
            "messages" to list,
            "totalCount" to totalCount,
            "nextOffset" to nextOffset,
            "hasMore" to hasMore
        )
    }

    private fun showAndroidNotification(title: String, message: String) {
        val notificationManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val channelId = "transaction_alerts"

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                channelId,
                "Transaction Alerts",
                NotificationManager.IMPORTANCE_DEFAULT
            ).apply {
                description = "Notifications for auto-detected bank SMS transactions"
            }
            notificationManager.createNotificationChannel(channel)
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            if (ContextCompat.checkSelfPermission(
                    this,
                    Manifest.permission.POST_NOTIFICATIONS
                ) != PackageManager.PERMISSION_GRANTED
            ) {
                return
            }
        }

        val builder = NotificationCompat.Builder(this, channelId)
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentTitle(title)
            .setContentText(message)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setAutoCancel(true)

        try {
            NotificationManagerCompat.from(this).notify(System.currentTimeMillis().toInt(), builder.build())
        } catch (_: SecurityException) {
        }
    }
}
