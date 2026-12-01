package com.dzeroth.dzeroth

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.app.Person
import androidx.core.app.RemoteInput
import org.json.JSONObject

/**
 * Handles inline notification actions from Android MessagingStyle notifications:
 *   - ACTION_MARK_READ: cancels the conversation notification and queues a mark-read for Dart.
 *   - ACTION_INLINE_REPLY: extracts RemoteInput text, updates the notification optimistically,
 *     and queues the reply for the Flutter encrypted outbox to encrypt and send.
 */
class MessageNotificationActionReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        val conversationId = intent.getStringExtra(MessageNotificationChannel.EXTRA_CONVERSATION_ID)
            ?.takeIf { it.isNotEmpty() } ?: return

        when (intent.action) {
            ACTION_MARK_READ -> {
                MessageNotificationChannel.cancelConversation(context, conversationId)
                MessageNotificationChannel.enqueueAction(
                    context,
                    JSONObject()
                        .put("action", "mark_read")
                        .put("conversationId", conversationId)
                        .put("atMs", System.currentTimeMillis()),
                )
            }
            ACTION_INLINE_REPLY -> {
                val input = RemoteInput.getResultsFromIntent(intent)
                val text = input?.getCharSequence(MessageNotificationChannel.KEY_REPLY_TEXT)
                    ?.toString()?.trim().orEmpty()
                if (text.isEmpty()) return

                MessageNotificationChannel.enqueueAction(
                    context,
                    JSONObject()
                        .put("action", "inline_reply")
                        .put("conversationId", conversationId)
                        .put("text", text)
                        .put("atMs", System.currentTimeMillis()),
                )

                // Acknowledge the RemoteInput immediately by appending the outgoing bubble
                // to the MessagingStyle notification (required by Android so the spinner stops).
                val notifId = MessageNotificationChannel.notificationIdFor(conversationId)
                val me = Person.Builder().setName("You").build()
                val style = MessageNotificationChannel.existingMessagingStyle(context, notifId, me)
                    ?: NotificationCompat.MessagingStyle(me)
                style.addMessage(text, System.currentTimeMillis(), me)

                val updated = NotificationCompat.Builder(
                    context,
                    MessageNotificationChannel.MESSAGES_CHANNEL_ID,
                )
                    .setSmallIcon(R.mipmap.ic_launcher)
                    .setStyle(style)
                    .setCategory(NotificationCompat.CATEGORY_MESSAGE)
                    .setPriority(NotificationCompat.PRIORITY_LOW)
                    .setOnlyAlertOnce(true)
                    .setGroup(MessageNotificationChannel.MESSAGES_GROUP_KEY)
                    .setAutoCancel(true)
                    .build()
                try {
                    NotificationManagerCompat.from(context).notify(notifId, updated)
                } catch (_: SecurityException) {
                    // Permission revoked meanwhile.
                }
            }
        }
    }

    companion object {
        const val ACTION_MARK_READ = "com.dzeroth.dzeroth.ACTION_MARK_READ"
        const val ACTION_INLINE_REPLY = "com.dzeroth.dzeroth.ACTION_INLINE_REPLY"
    }
}
