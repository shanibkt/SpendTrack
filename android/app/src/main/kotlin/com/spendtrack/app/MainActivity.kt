package com.spendtrack.app

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.provider.Telephony
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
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
        private const val NOTIFICATION_PERMISSION_REQUEST_CODE = 4208
    }

    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingNotificationResult: MethodChannel.Result? = null
    private var smsEventSink: EventChannel.EventSink? = null
    private val smsQueryExecutor: ExecutorService = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "checkSmsPermission" -> {
                        val granted = hasSmsPermissions()
                        result.success(if (granted) "granted" else "denied")
                    }

                    "requestSmsPermission" -> {
                        if (pendingPermissionResult != null) {
                            result.error("IN_PROGRESS", "Permission request already active", null)
                            return@setMethodCallHandler
                        }
                        val missing = mutableListOf<String>()
                        if (ContextCompat.checkSelfPermission(this, Manifest.permission.READ_SMS) != PackageManager.PERMISSION_GRANTED) {
                            missing.add(Manifest.permission.READ_SMS)
                        }
                        if (ContextCompat.checkSelfPermission(this, Manifest.permission.RECEIVE_SMS) != PackageManager.PERMISSION_GRANTED) {
                            missing.add(Manifest.permission.RECEIVE_SMS)
                        }
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                            !NotificationHelper.hasNotificationPermission(this)
                        ) {
                            missing.add(Manifest.permission.POST_NOTIFICATIONS)
                        }

                        if (missing.isEmpty()) {
                            result.success("granted")
                        } else {
                            pendingPermissionResult = result
                            ActivityCompat.requestPermissions(
                                this,
                                missing.toTypedArray(),
                                SMS_PERMISSION_REQUEST_CODE
                            )
                        }
                    }

                    "checkNotificationPermission" -> {
                        result.success(NotificationHelper.hasNotificationPermission(this))
                    }

                    "requestNotificationPermission" -> {
                        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
                            NotificationHelper.hasNotificationPermission(this)
                        ) {
                            result.success(true)
                        } else if (pendingNotificationResult != null) {
                            result.success(false)
                        } else {
                            pendingNotificationResult = result
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                NOTIFICATION_PERMISSION_REQUEST_CODE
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

                    "drainPendingSms" -> {
                        val drained = SmsBroadcastReceiver.drainPendingSms(this)
                        result.success(drained)
                    }

                    "showTransactionNotification" -> {
                        val title = call.argument<String>("title") ?: "SpendTrack"
                        val message = call.argument<String>("message") ?: "New transaction detected"
                        NotificationHelper.showTransactionNotification(this, title, message)
                        result.success(null)
                    }

                    "getAppVersion" -> {
                        try {
                            val pkgInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                                packageManager.getPackageInfo(
                                    packageName,
                                    PackageManager.PackageInfoFlags.of(0)
                                )
                            } else {
                                @Suppress("DEPRECATION")
                                packageManager.getPackageInfo(packageName, 0)
                            }
                            val versionName = pkgInfo.versionName ?: "1.0.0"
                            val buildNumber = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                                pkgInfo.longVersionCode
                            } else {
                                @Suppress("DEPRECATION")
                                pkgInfo.versionCode.toLong()
                            }
                            result.success("$versionName (Build $buildNumber)")
                        } catch (_: Exception) {
                            result.success(null)
                        }
                    }

                    else -> result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, STREAM_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    smsEventSink = events
                    SmsBroadcastReceiver.liveSmsListener = { payload ->
                        runOnUiThread {
                            smsEventSink?.success(payload)
                        }
                    }
                }

                override fun onCancel(arguments: Any?) {
                    SmsBroadcastReceiver.liveSmsListener = null
                    smsEventSink = null
                }
            })
    }

    override fun onResume() {
        super.onResume()
        SmsBroadcastReceiver.isAppForeground = true
    }

    override fun onPause() {
        SmsBroadcastReceiver.isAppForeground = false
        super.onPause()
    }

    override fun onDestroy() {
        SmsBroadcastReceiver.isAppForeground = false
        SmsBroadcastReceiver.liveSmsListener = null
        smsEventSink = null
        smsQueryExecutor.shutdownNow()
        super.onDestroy()
    }

    private fun hasReadSmsPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.READ_SMS
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun hasSmsPermissions(): Boolean {
        val readGranted = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.READ_SMS
        ) == PackageManager.PERMISSION_GRANTED
        val receiveGranted = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.RECEIVE_SMS
        ) == PackageManager.PERMISSION_GRANTED
        return readGranted && receiveGranted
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
                if (hasSmsPermissions()) {
                    result.success("granted")
                } else {
                    val permanentlyDenied =
                        !ActivityCompat.shouldShowRequestPermissionRationale(
                            this,
                            Manifest.permission.READ_SMS
                        ) && !ActivityCompat.shouldShowRequestPermissionRationale(
                            this,
                            Manifest.permission.RECEIVE_SMS
                        )
                    result.success(if (permanentlyDenied) "permanentlyDenied" else "denied")
                }
            }
        } else if (requestCode == NOTIFICATION_PERMISSION_REQUEST_CODE) {
            val result = pendingNotificationResult
            pendingNotificationResult = null
            result?.success(NotificationHelper.hasNotificationPermission(this))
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
}
