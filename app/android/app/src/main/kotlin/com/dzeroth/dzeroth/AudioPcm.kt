package com.dzeroth.dzeroth

import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import java.io.ByteArrayOutputStream
import java.util.concurrent.atomic.AtomicBoolean

/** Reads the sound of a recording or a video as 16-bit samples, mono at 16 kHz. In memory only. */
object AudioPcm {
    private const val WAIT_US = 10_000L

    /**
     * The sound between [startUs] and [endUs] of what [open] opens. Throws when it has none, cannot be read, or
     * [cancelled] becomes true.
     */
    fun decode(open: (MediaExtractor) -> Unit, startUs: Long, endUs: Long, cancelled: AtomicBoolean): ByteArray {
        val extractor = MediaExtractor()
        var decoder: MediaCodec? = null
        try {
            open(extractor)
            val track = (0 until extractor.trackCount).firstOrNull {
                extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME).orEmpty().startsWith("audio/")
            } ?: error("No audio track found.")
            val format = extractor.getTrackFormat(track)
            extractor.selectTrack(track)
            extractor.seekTo(startUs, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
            decoder = MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME)!!)
            decoder.configure(format, null, null, 0)
            decoder.start()
            return drain(extractor, decoder, resamplerOf(format), startUs, endUs, cancelled)
        } finally {
            runCatching { decoder?.stop() }
            runCatching { decoder?.release() }
            runCatching { extractor.release() }
        }
    }

    private fun resamplerOf(format: MediaFormat) = MonoResampler(
        format.getInteger(MediaFormat.KEY_SAMPLE_RATE),
        format.getInteger(MediaFormat.KEY_CHANNEL_COUNT).coerceAtLeast(1),
    )

    private fun drain(
        extractor: MediaExtractor,
        decoder: MediaCodec,
        first: MonoResampler,
        startUs: Long,
        endUs: Long,
        cancelled: AtomicBoolean,
    ): ByteArray {
        val out = ByteArrayOutputStream()
        val info = MediaCodec.BufferInfo()
        var resampler = first
        var allRead = false
        while (true) {
            if (cancelled.get()) error("Cancelled")
            if (!allRead) allRead = feed(extractor, decoder, endUs)
            val index = decoder.dequeueOutputBuffer(info, WAIT_US)
            if (index == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                // What comes out need not be what the file says: HE-AAC has twice the rate.
                resampler = resamplerOf(decoder.outputFormat)
            } else if (index >= 0) {
                if (info.size > 0 && info.presentationTimeUs in startUs..endUs) {
                    val buffer = decoder.getOutputBuffer(index)!!
                    buffer.position(info.offset)
                    buffer.limit(info.offset + info.size)
                    out.write(resampler.add(ByteArray(info.size).also { buffer.get(it) }))
                }
                decoder.releaseOutputBuffer(index, false)
                if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
            }
        }
        check(out.size() > 0) { "No decoded audio samples." }
        return out.toByteArray()
    }

    /** Hands the decoder its next piece; true when that was the end. */
    private fun feed(extractor: MediaExtractor, decoder: MediaCodec, endUs: Long): Boolean {
        val index = decoder.dequeueInputBuffer(WAIT_US)
        if (index < 0) return false
        val size = extractor.readSampleData(decoder.getInputBuffer(index)!!, 0)
        val at = extractor.sampleTime
        if (size < 0 || at > endUs) {
            decoder.queueInputBuffer(index, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
            return true
        }
        decoder.queueInputBuffer(index, 0, size, at, 0)
        extractor.advance()
        return false
    }
}
