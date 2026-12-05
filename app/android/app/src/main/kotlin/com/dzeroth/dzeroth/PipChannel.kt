package com.dzeroth.dzeroth

import android.app.Activity
import android.app.PictureInPictureParams
import android.content.pm.PackageManager
import android.os.Build
import android.util.Rational
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Picture-in-picture for the app's mini-player (Dart: `PictureInPicture`).
 *
 * Dart turns auto-enter on while a docked clip plays. Android 12 and up then
 * enter picture-in-picture by themselves when the user leaves the app;
 * Android 8 to 11 enter it from [onUserLeaveHint]. Mode changes go back to
 * Dart as `changed` ({inPip, dismissed}).
 */
class PipChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "dzeroth/pip")
    private var autoEnter = false
    private var aspect = Rational(16, 9)

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "setAutoEnter" -> {
                    autoEnter = call.argument<Boolean>("enabled") ?: false
                    aspect = clamped(
                        call.argument<Int>("width") ?: 16,
                        call.argument<Int>("height") ?: 9,
                    )
                    apply()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private val supported: Boolean
        get() = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            activity.packageManager.hasSystemFeature(
                PackageManager.FEATURE_PICTURE_IN_PICTURE,
            )

    /** The system refuses windows outside 1:2.39 .. 2.39:1. */
    private fun clamped(width: Int, height: Int): Rational {
        if (width <= 0 || height <= 0) return Rational(16, 9)
        val ratio = width.toDouble() / height
        return when {
            ratio > 2.39 -> Rational(239, 100)
            ratio < 1 / 2.39 -> Rational(100, 239)
            else -> Rational(width, height)
        }
    }

    @android.annotation.TargetApi(Build.VERSION_CODES.O)
    private fun params(): PictureInPictureParams {
        val builder = PictureInPictureParams.Builder().setAspectRatio(aspect)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            builder.setAutoEnterEnabled(autoEnter)
        }
        return builder.build()
    }

    private fun apply() {
        if (!supported) return
        try {
            activity.setPictureInPictureParams(params())
        } catch (_: IllegalStateException) {
        } catch (_: IllegalArgumentException) {
        }
    }

    /** Android 8 to 11 have no auto-enter: Home or Recents enters it here. */
    fun onUserLeaveHint() {
        if (!autoEnter || !supported || Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            return
        }
        try {
            activity.enterPictureInPictureMode(params())
        } catch (_: IllegalStateException) {
        } catch (_: IllegalArgumentException) {
        }
    }

    fun onModeChanged(inPip: Boolean, dismissed: Boolean) {
        channel.invokeMethod("changed", mapOf("inPip" to inPip, "dismissed" to dismissed))
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
    }
}
