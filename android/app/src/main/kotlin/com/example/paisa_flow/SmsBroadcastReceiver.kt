package com.example.paisa_flow

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Telephony

class SmsBroadcastReceiver(
    private val onSmsReceived: ((Map<String, Any>) -> Unit)? = null
) : BroadcastReceiver() {

    override fun onReceive(context: Context?, intent: Intent?) {
        if (intent?.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
        val messages = Telephony.Sms.Intents.getMessagesFromIntent(intent)
        if (messages.isNullOrEmpty()) return

        val grouped = linkedMapOf<String, StringBuilder>()
        var latestTimestamp = System.currentTimeMillis()

        for (sms in messages) {
            val sender = sms.displayOriginatingAddress ?: "UNKNOWN"
            val body = sms.messageBody ?: ""
            latestTimestamp = sms.timestampMillis
            grouped.getOrPut(sender) { StringBuilder() }.append(body)
        }

        for ((sender, bodyBuilder) in grouped) {
            val body = bodyBuilder.toString().trim()
            if (body.isNotEmpty()) {
                val payload = mapOf(
                    "id" to "live_${latestTimestamp}_${sender.hashCode()}",
                    "sender" to sender,
                    "body" to body,
                    "dateMs" to latestTimestamp
                )
                onSmsReceived?.invoke(payload)
            }
        }
    }
}
