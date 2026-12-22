package com.spendtrack.app

import android.Manifest
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.provider.Telephony
import androidx.core.content.ContextCompat
import org.json.JSONArray
import org.json.JSONObject

class SmsBroadcastReceiver : BroadcastReceiver() {

    companion object {
        private const val PENDING_PREFS = "paisa_flow_pending_sms"
        private const val PENDING_KEY = "queue"
        private const val MAX_PENDING = 50
        private val lock = Any()

        @Volatile
        var liveSmsListener: ((Map<String, Any>) -> Unit)? = null

        @Volatile
        var isAppForeground: Boolean = false

        fun enqueuePendingSms(context: Context, payload: Map<String, Any>) {
            synchronized(lock) {
                val prefs = context.getSharedPreferences(PENDING_PREFS, Context.MODE_PRIVATE)
                val raw = prefs.getString(PENDING_KEY, null)
                val arr = try {
                    if (raw.isNullOrBlank()) JSONArray() else JSONArray(raw)
                } catch (_: Exception) {
                    JSONArray()
                }
                val id = payload["id"]?.toString() ?: ""
                for (i in 0 until arr.length()) {
                    val existing = arr.optJSONObject(i)
                    if (existing != null && existing.optString("id") == id && id.isNotEmpty()) {
                        return
                    }
                }
                val obj = JSONObject().apply {
                    put("id", id)
                    put("sender", payload["sender"]?.toString() ?: "UNKNOWN")
                    put("body", payload["body"]?.toString() ?: "")
                    put("dateMs", (payload["dateMs"] as? Number)?.toLong() ?: System.currentTimeMillis())
                    put("notificationShown", payload["notificationShown"] == true)
                }
                arr.put(obj)
                while (arr.length() > MAX_PENDING) {
                    arr.remove(0)
                }
                prefs.edit().putString(PENDING_KEY, arr.toString()).apply()
            }
        }

        fun drainPendingSms(context: Context): List<Map<String, Any>> {
            synchronized(lock) {
                val prefs = context.getSharedPreferences(PENDING_PREFS, Context.MODE_PRIVATE)
                val raw = prefs.getString(PENDING_KEY, null) ?: return emptyList()
                prefs.edit().remove(PENDING_KEY).apply()
                val arr = try {
                    JSONArray(raw)
                } catch (_: Exception) {
                    return emptyList()
                }
                val result = mutableListOf<Map<String, Any>>()
                for (i in 0 until arr.length()) {
                    val obj = arr.optJSONObject(i) ?: continue
                    val body = obj.optString("body", "")
                    if (body.isBlank()) continue
                    result.add(
                        mapOf(
                            "id" to obj.optString("id", ""),
                            "sender" to obj.optString("sender", "UNKNOWN"),
                            "body" to body,
                            "dateMs" to obj.optLong("dateMs", System.currentTimeMillis()),
                            "notificationShown" to obj.optBoolean("notificationShown", false)
                        )
                    )
                }
                return result
            }
        }
    }

    override fun onReceive(context: Context?, intent: Intent?) {
        if (context == null || intent?.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return

        val hasReceive = ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.RECEIVE_SMS
        ) == PackageManager.PERMISSION_GRANTED
        if (!hasReceive) return

        val messages = Telephony.Sms.Intents.getMessagesFromIntent(intent)
        if (messages.isNullOrEmpty()) return

        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val autoTracking = prefs.getBoolean("flutter.auto_tracking_enabled", true)
        if (!autoTracking) return

        val grouped = linkedMapOf<String, StringBuilder>()
        var latestTimestamp = System.currentTimeMillis()

        for (sms in messages) {
            val sender = sms.displayOriginatingAddress?.takeIf { it.isNotBlank() }
                ?: sms.originatingAddress?.takeIf { it.isNotBlank() }
                ?: "UNKNOWN"
            val body = sms.messageBody ?: ""
            if (sms.timestampMillis > 0L) {
                latestTimestamp = sms.timestampMillis
            }
            grouped.getOrPut(sender) { StringBuilder() }.append(body)
        }

        val listener = liveSmsListener
        val foreground = isAppForeground && listener != null

        for ((sender, bodyBuilder) in grouped) {
            val body = bodyBuilder.toString().trim()
            if (body.isEmpty()) continue

            val baseId = "live_${latestTimestamp}_${sender.hashCode()}"
            if (foreground) {
                val payload = mapOf<String, Any>(
                    "id" to baseId,
                    "sender" to sender,
                    "body" to body,
                    "dateMs" to latestTimestamp,
                    "notificationShown" to false
                )
                listener?.invoke(payload)
            } else {
                val parsed = NativeSmsParser.parseForNotification(context, sender, body)
                var notified = false
                if (parsed != null) {
                    NotificationHelper.showTransactionNotification(
                        context,
                        parsed.title,
                        parsed.message
                    )
                    notified = true
                }

                val payload = mapOf<String, Any>(
                    "id" to baseId,
                    "sender" to sender,
                    "body" to body,
                    "dateMs" to latestTimestamp,
                    "notificationShown" to notified
                )
                if (listener != null) {
                    listener.invoke(payload)
                } else {
                    enqueuePendingSms(context, payload)
                }
            }
        }
    }
}
