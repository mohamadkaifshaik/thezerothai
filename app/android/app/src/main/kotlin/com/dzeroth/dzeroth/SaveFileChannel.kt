package com.dzeroth.dzeroth

import android.app.Activity
import android.content.ContentResolver
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.contract.ActivityResultContracts
import androidx.fragment.app.FragmentActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.OutputStream
import java.util.concurrent.Executors

/**
 * `dzeroth/save_file`: writes a received chat file to the place the person picks in the system's own dialog. The bytes go
 * straight there; the app keeps no copy, and needs no storage permission.
 *
 * Made with its activity (the launcher has to be registered before the activity starts); [attach] gives it an engine.
 */
class SaveFileChannel(private val activity: FragmentActivity) {
    private class Open(val uri: Uri, val stream: OutputStream)

    private val resolver: ContentResolver get() = activity.applicationContext.contentResolver
    private val writer = Executors.newSingleThreadExecutor()
    private val open = HashMap<Int, Open>()
    private var nextId = 1
    private var waiting: MethodChannel.Result? = null
    private var channel: MethodChannel? = null

    private val launcher: ActivityResultLauncher<Intent> =
        activity.registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { answer ->
            val result = waiting ?: return@registerForActivityResult
            waiting = null
            val uri = answer.data?.data
            if (answer.resultCode != Activity.RESULT_OK || uri == null) {
                result.success(null)
                return@registerForActivityResult
            }
            run(result) {
                val stream = resolver.openOutputStream(uri, "w") ?: error("no stream")
                val id = nextId++
                open[id] = Open(uri, stream)
                id
            }
        }

    fun attach(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, "dzeroth/save_file").apply { setMethodCallHandler(::onCall) }
    }

    fun detach() {
        channel?.setMethodCallHandler(null)
        channel = null
        waiting = null
        writer.execute {
            open.values.forEach { it.abandon() }
            open.clear()
        }
    }

    private fun onCall(call: MethodCall, result: MethodChannel.Result) {
        val id = call.argument<Int>("id")
        when (call.method) {
            "create" -> {
                if (waiting != null) {
                    result.error("busy", "A file is being saved.", null)
                    return
                }
                waiting = result
                try {
                    launcher.launch(
                        Intent(Intent.ACTION_CREATE_DOCUMENT)
                            .addCategory(Intent.CATEGORY_OPENABLE)
                            .setType(call.argument<String>("mimeType") ?: "application/octet-stream")
                            .putExtra(Intent.EXTRA_TITLE, call.argument<String>("name")),
                    )
                } catch (error: Exception) {
                    waiting = null
                    result.error("unavailable", "Files can't be saved here.", null)
                }
            }
            "write" -> run(result) {
                open.getValue(id!!).stream.write(call.argument<ByteArray>("bytes")!!)
                null
            }
            "close" -> run(result) {
                open.remove(id!!)!!.stream.close()
                null
            }
            "abandon" -> run(result) {
                open.remove(id!!)?.abandon()
                null
            }
            else -> result.notImplemented()
        }
    }

    private fun Open.abandon() {
        runCatching { stream.close() }
        runCatching { DocumentsContract.deleteDocument(resolver, uri) }
    }

    /** Runs [work] off the main thread, one at a time, and answers with what it returns. */
    private fun run(result: MethodChannel.Result, work: () -> Any?) {
        writer.execute {
            val answer = runCatching(work)
            activity.runOnUiThread {
                answer.fold(
                    { result.success(it) },
                    { result.error("write", "The file could not be saved.", null) },
                )
            }
        }
    }
}
