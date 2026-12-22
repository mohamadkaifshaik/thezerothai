package com.dzeroth.dzeroth

import android.app.Application
import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import com.dzeroth.enginehook.EngineHookPlugin

/**
 * Process-wide setup that must not wait for MainActivity: a push can start the process with no activity at all.
 *
 *  - The notification channels the backend names (fcm.go: "social", "social_direct", "messages"). Android 8+ drops a
 *    push whose channel does not exist into a generic fallback channel (audit P1-3: "social_direct" was never created).
 *  - The app's notification method channel on every Flutter engine (audit P0-1). The FCM background isolate runs on
 *    its own engine, where MainActivity.configureFlutterEngine never runs: before this, a data-only direct-message push
 *    woke the isolate, `dzeroth/local_notifications` was missing there and the notification was silently dropped.
 *  - The vault key channel on every engine too: the background isolate opens the vault, to read only, when the person
 *    asked for the text of a message in its notification.
 */
class DzerothApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        createNotificationChannels()
        EngineHookPlugin.setHook { context, messenger ->
            val notifications = MessageNotificationChannel(context, messenger)
            val vaultKey = VaultKeyChannel(context, messenger)
            EngineHookPlugin.Attachment {
                notifications.dispose()
                vaultKey.dispose()
            }
        }
    }

    private fun createNotificationChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java) ?: return
        manager.createNotificationChannels(
            listOf(
                NotificationChannel(SOCIAL, "Activity", NotificationManager.IMPORTANCE_DEFAULT).apply {
                    description = "Likes, reposts and follows"
                },
                NotificationChannel(SOCIAL_DIRECT, "Replies and requests", NotificationManager.IMPORTANCE_HIGH).apply {
                    description = "Replies, mentions, quotes, follow requests, plans and communities"
                },
                NotificationChannel(
                    MessageNotificationChannel.MESSAGES_CHANNEL_ID,
                    "Messages",
                    NotificationManager.IMPORTANCE_HIGH,
                ).apply {
                    description = "Direct and group messages"
                },
            ),
        )
    }

    companion object {
        /** fcm.go: engagement types (likes, reposts, follows). */
        const val SOCIAL = "social"

        /** fcm.go: directSocial types (replies, mentions, quotes, follow requests and accepts, plans, communities). */
        const val SOCIAL_DIRECT = "social_direct"
    }
}
