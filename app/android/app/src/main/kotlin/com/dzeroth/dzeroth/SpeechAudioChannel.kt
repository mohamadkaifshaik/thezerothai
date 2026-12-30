package com.dzeroth.dzeroth

import android.media.MediaDataSource
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Sound for the speech engine (lib/core/speech/speech_audio_io.dart).
 *
 * Channel `dzeroth/speech_audio`; every answer is 16-bit little-endian, mono, 16 kHz:
 * - `bytes`: of a recording in memory, such as an opened voice message. It never touches the disk.
 * - `source`: of a file, or of the loopback address a chat video is played from, between two times.
 * - `cancel`: gives up the job `jobId`.
 *
 * An error says only that it did not work: not what was read, nor from where.
 */
class SpeechAudioChannel(messenger: BinaryMessenger) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, "dzeroth/speech_audio")
    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor { Thread(it, "dzeroth-speech-audio").apply { isDaemon = true } }
    private val jobs = ConcurrentHashMap<Int, AtomicBoolean>()

    init {
        channel.setMethodCallHandler(this)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        jobs.values.forEach { it.set(true) }
        worker.shutdownNow()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val job = call.argument<Int>("jobId") ?: return result.notImplemented()
        when (call.method) {
            "bytes" -> {
                val sound = call.argument<ByteArray>("sound") ?: return failed(result)
                decode(job, result) { cancelled ->
                    AudioPcm.decode({ it.setDataSource(InMemory(sound)) }, 0, LONGEST_US, cancelled)
                }
            }
            "source" -> {
                val source = call.argument<String>("source") ?: return failed(result)
                val start = (call.argument<Number>("startMs")?.toLong() ?: 0) * 1000
                val length = (call.argument<Number>("lengthMs")?.toLong() ?: 0) * 1000
                decode(job, result) { cancelled ->
                    AudioPcm.decode({ it.setDataSource(source) }, start, start + length, cancelled)
                }
            }
            "cancel" -> {
                jobs[job]?.set(true)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun decode(job: Int, result: MethodChannel.Result, work: (AtomicBoolean) -> ByteArray) {
        val cancelled = AtomicBoolean(false)
        jobs[job] = cancelled
        try {
            worker.execute {
                // OutOfMemoryError as well: a damaged file may ask for anything.
                val sound = runCatching { work(cancelled) }.getOrNull()
                jobs.remove(job)
                main.post { if (sound != null) result.success(sound) else failed(result) }
            }
        } catch (_: RejectedExecutionException) {
            failed(result)
        }
    }

    private fun failed(result: MethodChannel.Result) = result.error("speech_audio", "The sound could not be read.", null)

    private companion object {
        /**
         * Twice as long as a voice message can be. Somebody else made the file: a small one can hold days of silence,
         * which would take all the memory there is.
         */
        const val LONGEST_US = 10 * 60 * 1_000_000L
    }

    private class InMemory(private val bytes: ByteArray) : MediaDataSource() {
        override fun getSize(): Long = bytes.size.toLong()

        override fun readAt(position: Long, buffer: ByteArray, offset: Int, size: Int): Int {
            if (position >= bytes.size) return -1
            val from = position.toInt()
            val n = minOf(size, bytes.size - from)
            bytes.copyInto(buffer, offset, from, from + n)
            return n
        }

        override fun close() = Unit
    }
}
