package com.dzeroth.dzeroth

import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.os.Build
import android.os.PersistableBundle
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Copies text Android must treat as sensitive (messages of an encrypted chat): Android 13 and later do not show it in the
 * clipboard preview. Flutter's own clipboard has no way to say so.
 *
 * Channel "dzeroth/clipboard": copySensitive(text) -> null.
 */
class ClipboardChannel(private val context: Context, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "dzeroth/clipboard").apply {
        setMethodCallHandler { call, result ->
            val text = call.arguments as? String
            val clipboard = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
            when {
                call.method != "copySensitive" -> result.notImplemented()
                text == null || clipboard == null -> result.error("unavailable", "not copied", null)
                else -> {
                    val clip = ClipData.newPlainText("", text)
                    clip.description.extras = PersistableBundle().apply { putBoolean(SENSITIVE, true) }
                    clipboard.setPrimaryClip(clip)
                    result.success(null)
                }
            }
        }
    }

    fun dispose() = channel.setMethodCallHandler(null)

    private companion object {
        /** ClipDescription.EXTRA_IS_SENSITIVE, which older systems ignore. */
        val SENSITIVE: String =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                ClipDescription.EXTRA_IS_SENSITIVE
            } else {
                "android.content.extra.IS_SENSITIVE"
            }
    }
}
