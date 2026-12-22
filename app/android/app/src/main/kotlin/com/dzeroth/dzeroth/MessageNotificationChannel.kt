package com.dzeroth.dzeroth

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.app.Person
import androidx.core.app.RemoteInput
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject

/**
 * Native Android MessagingStyle notifications for locally decrypted E2EE messages.
 *
 * Channel: "dzeroth/local_notifications"
 * Methods:
 *   - showMessageNotification(conversationId, senderName, preview, timestampMs)
 *   - cancelConversation(conversationId)
 *   - takePendingActions() -> List<Map<String, Any>>
 *   - takeOpenedConversation() -> String? (the conversation of a tapped message notification, once)
 *   - messagePreviewsOf() -> String?, setMessagePreviewsOf(alias?) (whose notifications show the message text)
 *   - cancelSocial() (clears posted activity notifications: they were seen on another device)
 */
class MessageNotificationChannel(
    private val context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    private val channel = MethodChannel(messenger, CHANNEL_NAME).apply {
        setMethodCallHandler(this@MessageNotificationChannel)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "showMessageNotification" -> {
                val args = call.arguments as? Map<*, *>
                val conversationId = args?.get("conversationId") as? String
                if (conversationId.isNullOrEmpty()) {
                    result.error("invalid_args", "conversationId is required", null)
                    return
                }
                val senderName = (args["senderName"] as? String)?.trim().orEmpty()
                val preview = (args["preview"] as? String)?.trim().orEmpty()
                val timestampMs = (args["timestampMs"] as? Number)?.toLong()
                    ?: System.currentTimeMillis()
                showMessageNotification(
                    context = context,
                    conversationId = conversationId,
                    senderName = senderName,
                    preview = preview,
                    timestampMs = timestampMs,
                )
                result.success(null)
            }
            "cancelConversation" -> {
                val conversationId = call.arguments as? String
                if (!conversationId.isNullOrEmpty()) {
                    cancelConversation(context, conversationId)
                }
                result.success(null)
            }
            "takePendingActions" -> {
                result.success(takePendingActions(context))
            }
            "takeOpenedConversation" -> {
                result.success(takeOpenedConversation())
            }
            "messagePreviewsOf" -> {
                result.success(previewPrefs(context).getString(KEY_PREVIEWS_OF, null))
            }
            "setMessagePreviewsOf" -> {
                val alias = call.arguments as? String
                val edit = previewPrefs(context).edit()
                if (alias.isNullOrEmpty()) edit.remove(KEY_PREVIEWS_OF) else edit.putString(KEY_PREVIEWS_OF, alias)
                if (edit.commit()) result.success(null) else result.error("not_saved", "not saved", null)
            }
            "cancelSocial" -> {
                cancelSocial(context)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
    }

    companion object {
        const val CHANNEL_NAME = "dzeroth/local_notifications"
        const val MESSAGES_CHANNEL_ID = "messages"
        const val MESSAGES_GROUP_KEY = "com.dzeroth.dzeroth.MESSAGES"
        const val KEY_REPLY_TEXT = "key_reply_text"
        const val EXTRA_CONVERSATION_ID = "conversationId"
        private const val PREFS_NAME = "dzeroth_notif_actions"
        private const val PREVIEW_PREFS_NAME = "dzeroth_notif_previews"
        private const val KEY_PREVIEWS_OF = "previews_of"
        private const val KEY_ACTIONS_JSON = "pending_actions"
        private const val MAX_STACKED_MESSAGES = 6

        /** Set by MainActivity from a tapped message notification's intent; read once by Dart. */
        @Volatile
        private var openedConversation: String? = null

        private val conversationIdPattern = Regex("^[0-9a-f]{32}$")

        /**
         * Remembers the conversation a tapped message notification names (audit P0-2: the extras were never read).
         * Only a well-formed id is kept, and only from our own notification's intent (type "message").
         */
        fun noteOpenedFromIntent(intent: Intent?) {
            if (intent?.getStringExtra("type") != "message") return
            val id = intent.getStringExtra(EXTRA_CONVERSATION_ID) ?: return
            if (conversationIdPattern.matches(id)) openedConversation = id
        }

        fun takeOpenedConversation(): String? {
            val id = openedConversation
            openedConversation = null
            return id
        }

        /** Channels whose notifications are inbox activity (fcm.go), cleared together by a badge_sync. */
        private val socialChannels = setOf("social", "social_direct")

        /**
         * Cancels this app's posted activity notifications (audit P1-6: they were marked seen on another device).
         * Message notifications are left alone: a conversation is read per conversation.
         */
        fun cancelSocial(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val manager = context.getSystemService(NotificationManager::class.java) ?: return
            for (active in manager.activeNotifications) {
                if (active.notification.channelId in socialChannels) {
                    manager.cancel(active.tag, active.id)
                }
            }
        }

        private fun previewPrefs(context: Context) =
            context.getSharedPreferences(PREVIEW_PREFS_NAME, Context.MODE_PRIVATE)

        fun notificationIdFor(conversationId: String): Int =
            conversationId.hashCode() and 0x7fffffff

        fun ensureMessagesChannel(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val manager = context.getSystemService(NotificationManager::class.java) ?: return
            if (manager.getNotificationChannel(MESSAGES_CHANNEL_ID) != null) return
            val channel = NotificationChannel(
                MESSAGES_CHANNEL_ID,
                "Messages",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "Direct messages"
            }
            manager.createNotificationChannel(channel)
        }

        fun showMessageNotification(
            context: Context,
            conversationId: String,
            senderName: String,
            preview: String,
            timestampMs: Long,
        ) {
            ensureMessagesChannel(context)
            val notifId = notificationIdFor(conversationId)
            val displaySender = senderName.ifEmpty { "New message" }
            val displayBody = preview.ifEmpty { "You have a new message" }

            val me = Person.Builder().setName("You").build()
            val sender = Person.Builder()
                .setName(displaySender)
                .setKey(conversationId)
                .build()

            // Preserve existing stacked messages in the same conversation notification.
            val style = existingMessagingStyle(context, notifId, me)
                ?: NotificationCompat.MessagingStyle(me)
            style.addMessage(displayBody, timestampMs, sender)
            while (style.messages.size > MAX_STACKED_MESSAGES) {
                style.messages.removeAt(0)
            }

            val openIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra("type", "message")
                putExtra(EXTRA_CONVERSATION_ID, conversationId)
            }
            val openPending = PendingIntent.getActivity(
                context,
                notifId,
                openIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )

            // Mark as Read action.
            val markReadIntent = Intent(context, MessageNotificationActionReceiver::class.java).apply {
                action = MessageNotificationActionReceiver.ACTION_MARK_READ
                putExtra(EXTRA_CONVERSATION_ID, conversationId)
            }
            val markReadPending = PendingIntent.getBroadcast(
                context,
                notifId xor 0x1001,
                markReadIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val markReadAction = NotificationCompat.Action.Builder(
                0,
                "Mark as read",
                markReadPending,
            ).setSemanticAction(NotificationCompat.Action.SEMANTIC_ACTION_MARK_AS_READ)
                .setShowsUserInterface(false)
                .build()

            // Inline Reply action (RemoteInput).
            val remoteInput = RemoteInput.Builder(KEY_REPLY_TEXT)
                .setLabel("Reply")
                .build()
            val replyIntent = Intent(context, MessageNotificationActionReceiver::class.java).apply {
                action = MessageNotificationActionReceiver.ACTION_INLINE_REPLY
                putExtra(EXTRA_CONVERSATION_ID, conversationId)
            }
            val replyFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            val replyPending = PendingIntent.getBroadcast(
                context,
                notifId xor 0x2002,
                replyIntent,
                replyFlags,
            )
            val replyAction = NotificationCompat.Action.Builder(
                0,
                "Reply",
                replyPending,
            ).addRemoteInput(remoteInput)
                .setSemanticAction(NotificationCompat.Action.SEMANTIC_ACTION_REPLY)
                .setShowsUserInterface(false)
                .build()

            val builder = NotificationCompat.Builder(context, MESSAGES_CHANNEL_ID)
                .setSmallIcon(R.mipmap.ic_launcher)
                .setStyle(style)
                .setCategory(NotificationCompat.CATEGORY_MESSAGE)
                // A lock screen set to hide sensitive content shows this one instead: no name, no text.
                .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
                .setPublicVersion(
                    NotificationCompat.Builder(context, MESSAGES_CHANNEL_ID)
                        .setSmallIcon(R.mipmap.ic_launcher)
                        .setContentTitle("New message")
                        .setCategory(NotificationCompat.CATEGORY_MESSAGE)
                        .build(),
                )
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setAutoCancel(true)
                .setGroup(MESSAGES_GROUP_KEY)
                .setContentIntent(openPending)
                .addAction(markReadAction)
                .addAction(replyAction)

            try {
                NotificationManagerCompat.from(context).notify(notifId, builder.build())
            } catch (_: SecurityException) {
                // POST_NOTIFICATIONS permission not granted; fail silently.
            }
        }

        fun cancelConversation(context: Context, conversationId: String) {
            NotificationManagerCompat.from(context).cancel(notificationIdFor(conversationId))
        }

        internal fun existingMessagingStyle(
            context: Context,
            notifId: Int,
            fallbackUser: Person,
        ): NotificationCompat.MessagingStyle? {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return null
            val manager = context.getSystemService(NotificationManager::class.java) ?: return null
            val active = manager.activeNotifications.firstOrNull { it.id == notifId } ?: return null
            return NotificationCompat.MessagingStyle
                .extractMessagingStyleFromNotification(active.notification)
                ?: NotificationCompat.MessagingStyle(fallbackUser)
        }

        internal fun enqueueAction(context: Context, action: JSONObject) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val existing = prefs.getString(KEY_ACTIONS_JSON, null)
            val arr = if (existing != null) {
                try {
                    JSONArray(existing)
                } catch (_: Exception) {
                    JSONArray()
                }
            } else {
                JSONArray()
            }
            arr.put(action)
            prefs.edit().putString(KEY_ACTIONS_JSON, arr.toString()).apply()
        }

        fun takePendingActions(context: Context): List<Map<String, Any>> {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val raw = prefs.getString(KEY_ACTIONS_JSON, null) ?: return emptyList()
            prefs.edit().remove(KEY_ACTIONS_JSON).apply()
            val arr = try {
                JSONArray(raw)
            } catch (_: Exception) {
                return emptyList()
            }
            val out = ArrayList<Map<String, Any>>(arr.length())
            for (i in 0 until arr.length()) {
                val obj = arr.optJSONObject(i) ?: continue
                val map = HashMap<String, Any>()
                val keys = obj.keys()
                while (keys.hasNext()) {
                    val k = keys.next()
                    val v = obj.opt(k)
                    if (v != null && v != JSONObject.NULL) {
                        map[k] = v
                    }
                }
                out.add(map)
            }
            return out
        }
    }
}
