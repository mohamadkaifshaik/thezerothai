package com.dzeroth.dzeroth

import android.app.Application
import android.app.Notification
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.graphics.Color
import androidx.core.app.NotificationCompat
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.io.File

/**
 * What a message notification shows, opens and remembers. A plain Application and no merged manifest, so no Flutter engine, no
 * Firebase and no plugin receiver starts (one, from the Amazon store SDK, does not even load on a desktop Java).
 *   cd app/android && ./gradlew :app:testDebugUnitTest
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class)
class MessageNotificationChannelTest {
    private val context: Context get() = RuntimeEnvironment.getApplication()
    private val manager get() = context.getSystemService(NotificationManager::class.java)
    private val chat = "0123456789abcdef0123456789abcdef"
    private val otherChat = "fedcba9876543210fedcba9876543210"

    @Before
    fun nothingRemembered() {
        MessageNotificationChannel.takeOpenedConversation()
    }

    private fun show(id: String = chat, sender: String = "Asha", text: String = "See you at six", at: Long = 1) =
        MessageNotificationChannel.showMessageNotification(context, id, sender, text, at)

    private fun posted(id: String = chat): Notification? =
        shadowOf(manager).getNotification(MessageNotificationChannel.notificationIdFor(id))

    private fun messages(id: String = chat) =
        NotificationCompat.MessagingStyle.extractMessagingStyleFromNotification(posted(id)!!)!!.messages

    private fun opened(type: String?, id: String?): String? {
        MessageNotificationChannel.noteOpenedFromIntent(
            Intent().putExtra("type", type).putExtra(MessageNotificationChannel.EXTRA_CONVERSATION_ID, id),
        )
        return MessageNotificationChannel.takeOpenedConversation()
    }

    @Test
    fun `the lock screen version holds no name and no text`() {
        show()
        val notification = posted()!!
        assertEquals(Notification.VISIBILITY_PRIVATE, notification.visibility)
        val public = notification.publicVersion.extras.keySet()
            .joinToString { "$it=${notification.publicVersion.extras.get(it)}" }
        assertTrue(public, public.contains("New message"))
        assertFalse(public, public.contains("Asha") || public.contains("See you"))
    }

    @Test
    fun `both versions show our mark, in the colour that Firebase's own notifications use`() {
        show()
        val inXml = Regex("""<color name="dz_notification">(#\w{8})</color>""")
            .find(File("src/main/res/values/colors.xml").readText())!!.groupValues[1]
        for (shown in listOf(posted()!!, posted()!!.publicVersion)) {
            assertEquals(Color.parseColor(inXml), shown.color)
            assertEquals(R.drawable.ic_notification, shown.smallIcon.resId)
        }
    }

    @Test
    fun `without a sender or text it says only that a message came`() {
        show(sender = "", text = "")
        assertEquals("You have a new message", messages().single().text)
        assertEquals("New message", messages().single().person!!.name)
    }

    @Test
    fun `a conversation keeps its last six messages, and chats do not mix`() {
        for (i in 1..8) show(text = "m$i", at = i.toLong())
        show(id = otherChat, text = "other")
        assertEquals((3..8).map { "m$it" }, messages().map { it.text })
        assertEquals(listOf("other"), messages(otherChat).map { it.text })
    }

    @Test
    fun `a tap names the conversation once`() {
        show()
        val intent = shadowOf(posted()!!.contentIntent).savedIntent
        assertEquals(MainActivity::class.java.name, intent.component!!.className)
        MessageNotificationChannel.noteOpenedFromIntent(intent)
        assertEquals(chat, MessageNotificationChannel.takeOpenedConversation())
        assertNull(MessageNotificationChannel.takeOpenedConversation())
    }

    @Test
    fun `an intent that is not our own opens nothing`() {
        assertNull(opened("social", chat))
        assertNull(opened(null, chat))
        assertNull(opened("message", null))
        assertNull(opened("message", "../settings"))
        assertNull(opened("message", chat.uppercase()))
    }

    @Test
    fun `mark as read clears the notification and is handed over once`() {
        show()
        MessageNotificationActionReceiver().onReceive(context, shadowOf(posted()!!.actions.single().actionIntent).savedIntent)
        assertNull(posted())
        val action = MessageNotificationChannel.takePendingActions(context).single()
        assertEquals("mark_read", action["action"])
        assertEquals(chat, action["conversationId"])
        assertTrue(MessageNotificationChannel.takePendingActions(context).isEmpty())
    }

    @Test
    fun `the receiver ignores other intents`() {
        show()
        val receiver = MessageNotificationActionReceiver()
        receiver.onReceive(context, Intent("other").putExtra(MessageNotificationChannel.EXTRA_CONVERSATION_ID, chat))
        receiver.onReceive(context, Intent(MessageNotificationActionReceiver.ACTION_MARK_READ))
        assertTrue(MessageNotificationChannel.takePendingActions(context).isEmpty())
        assertTrue(posted() != null)
    }

    @Test
    fun `clearing activity leaves messages alone`() {
        show()
        manager.notify("like", 7, Notification.Builder(context, "social").setSmallIcon(1).build())
        manager.notify("reply", 8, Notification.Builder(context, "social_direct").setSmallIcon(1).build())
        MessageNotificationChannel.cancelSocial(context)
        assertEquals(1, manager.activeNotifications.size)
        assertTrue(posted() != null)
    }
}
