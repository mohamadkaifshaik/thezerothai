package com.dzeroth.dzeroth

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import org.json.JSONObject

/**
 * Handles the action of Android MessagingStyle notifications:
 *   - ACTION_MARK_READ: cancels the conversation notification and queues a mark-read for Dart.
 *
 * There is no typed reply: this receiver cannot encrypt, so one would wait in the clear until the app is next opened.
 */
class MessageNotificationActionReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        val conversationId = intent.getStringExtra(MessageNotificationChannel.EXTRA_CONVERSATION_ID)
            ?.takeIf { it.isNotEmpty() } ?: return
        if (intent.action != ACTION_MARK_READ) return

        MessageNotificationChannel.cancelConversation(context, conversationId)
        MessageNotificationChannel.enqueueAction(
            context,
            JSONObject()
                .put("action", "mark_read")
                .put("conversationId", conversationId)
                .put("atMs", System.currentTimeMillis()),
        )
    }

    companion object {
        const val ACTION_MARK_READ = "com.dzeroth.dzeroth.ACTION_MARK_READ"
    }
}
