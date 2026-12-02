package com.dzeroth.dzeroth

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.media.MediaMuxer
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.annotation.OptIn
import androidx.media3.common.Effect
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.BitmapOverlay
import androidx.media3.effect.FrameDropEffect
import androidx.media3.effect.OverlayEffect
import androidx.media3.effect.Presentation
import androidx.media3.effect.StaticOverlaySettings
import androidx.media3.effect.TextureOverlay
import androidx.media3.transformer.Composition
import androidx.media3.transformer.DefaultEncoderFactory
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.Effects
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.Transformer
import androidx.media3.transformer.VideoEncoderSettings
import com.google.common.collect.ImmutableList
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Native Android video transcoder backed by AndroidX Media3 Transformer,
 * MediaMetadataRetriever, and MediaCodec/MediaMuxer.
 *
 * Channel `dzeroth/video_transcoder`:
 * - `transcode`: H.264/AAC MP4 with trim, mute, max-1920 scale, 30fps cap, and timed PNG overlays.
 * - `probe`: Display width/height (rotation-aware) and durationSeconds.
 * - `extractPoster`: Scaled JPEG frame at a requested timestamp.
 * - `extractCaptionAudio`: Mono 16 kHz Ogg Opus segment for backend speech transcription.
 * - `cancel`: Best-effort cancellation of an in-flight job by `jobId`.
 */
@OptIn(UnstableApi::class)
class VideoTranscoderChannel(
    private val context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, CHANNEL_NAME)
    private val mainHandler = Handler(Looper.getMainLooper())
    private val worker: ExecutorService = Executors.newSingleThreadExecutor { runnable ->
        Thread(runnable, "dzeroth-video-transcoder").apply { isDaemon = true }
    }
    private val activeTransformers = ConcurrentHashMap<String, Transformer>()
    private val cancelledAudioJobs = ConcurrentHashMap<String, AtomicBoolean>()

    init {
        channel.setMethodCallHandler(this)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        mainHandler.post {
            for (transformer in activeTransformers.values) {
                transformer.cancel()
            }
            activeTransformers.clear()
        }
        for (flag in cancelledAudioJobs.values) {
            flag.set(true)
        }
        cancelledAudioJobs.clear()
        worker.shutdownNow()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "transcode" -> handleTranscode(call, result)
            "probe" -> worker.execute { handleProbe(call, result) }
            "extractPoster" -> worker.execute { handleExtractPoster(call, result) }
            "extractCaptionAudio" -> worker.execute { handleExtractCaptionAudio(call, result) }
            "cancel" -> handleCancel(call, result)
            else -> result.notImplemented()
        }
    }

    private fun handleCancel(call: MethodCall, result: MethodChannel.Result) {
        val jobId = call.argument<String>("jobId")
        if (jobId != null) {
            cancelledAudioJobs[jobId]?.set(true)
            mainHandler.post {
                activeTransformers.remove(jobId)?.cancel()
            }
        }
        result.success(null)
    }

    private fun handleTranscode(call: MethodCall, result: MethodChannel.Result) {
        val jobId = call.argument<String>("jobId")
        val inputPath = call.argument<String>("inputPath")
        val outputPath = call.argument<String>("outputPath")
        if (jobId == null || inputPath == null || outputPath == null) {
            result.error("invalid_args", "Missing transcode arguments.", null)
            return
        }
        val startMs = (call.argument<Number>("startMs")?.toLong() ?: 0L).coerceAtLeast(0L)
        val lengthMs = (call.argument<Number>("lengthMs")?.toLong() ?: 301_000L).coerceAtLeast(1L)
        val muted = call.argument<Boolean>("muted") ?: false
        val maxDimension = (call.argument<Number>("maxDimension")?.toInt() ?: 1920).coerceAtLeast(16)
        val videoBitrate = (call.argument<Number>("videoBitrate")?.toInt() ?: 2_100_000).coerceAtLeast(250_000)
        val maxFps = (call.argument<Number>("maxFps")?.toInt() ?: 30).coerceAtLeast(1)
        @Suppress("UNCHECKED_CAST")
        val rawOverlays = call.argument<List<Map<String, Any?>>>("overlays") ?: emptyList()

        worker.execute {
            try {
                val inputFile = File(inputPath)
                if (!inputFile.exists()) {
                    replyError(result, "io_error", "Input video not found.")
                    return@execute
                }
                val probed = probeVideoFile(inputPath)
                val (targetW, targetH) = computeScaledDimensions(
                    probed.width,
                    probed.height,
                    maxDimension,
                )
                val overlays = rawOverlays.mapNotNull { map ->
                    val path = map["path"] as? String ?: return@mapNotNull null
                    val bitmap = BitmapFactory.decodeFile(path) ?: return@mapNotNull null
                    val position = map["position"] as? String ?: "center"
                    val startUs = (map["startMs"] as? Number)?.toLong()?.times(1000L)
                    val endUs = (map["endMs"] as? Number)?.toLong()?.times(1000L)
                    TimedBitmapOverlay(bitmap, position, startUs, endUs)
                }

                val clipBuilder = MediaItem.ClippingConfiguration.Builder()
                    .setStartPositionMs(startMs)
                    .setEndPositionMs(startMs + lengthMs)
                val mediaItem = MediaItem.Builder()
                    .setUri(Uri.fromFile(inputFile))
                    .setClippingConfiguration(clipBuilder.build())
                    .build()

                val videoEffects = mutableListOf<Effect>()
                if (targetW > 0 && targetH > 0) {
                    videoEffects.add(
                        Presentation.createForWidthAndHeight(
                            targetW,
                            targetH,
                            Presentation.LAYOUT_SCALE_TO_FIT,
                        ),
                    )
                }
                videoEffects.add(FrameDropEffect.createDefaultFrameDropEffect(maxFps.toFloat()))
                if (overlays.isNotEmpty()) {
                    videoEffects.add(OverlayEffect(ImmutableList.copyOf<TextureOverlay>(overlays)))
                }

                val editedItem = EditedMediaItem.Builder(mediaItem)
                    .setRemoveAudio(muted)
                    .setEffects(Effects(emptyList(), videoEffects))
                    .build()

                val encoderFactory = DefaultEncoderFactory.Builder(context)
                    .setRequestedVideoEncoderSettings(
                        VideoEncoderSettings.Builder()
                            .setBitrate(videoBitrate)
                            .build(),
                    )
                    .build()

                val completed = AtomicBoolean(false)
                mainHandler.post {
                    val outFile = File(outputPath)
                    if (outFile.exists()) outFile.delete()
                    val transformer = Transformer.Builder(context)
                        .setVideoMimeType(MimeTypes.VIDEO_H264)
                        .setAudioMimeType(MimeTypes.AUDIO_AAC)
                        .setEncoderFactory(encoderFactory)
                        .addListener(object : Transformer.Listener {
                            override fun onCompleted(
                                composition: Composition,
                                exportResult: ExportResult,
                            ) {
                                activeTransformers.remove(jobId)
                                overlays.forEach { it.releaseBitmap() }
                                if (completed.compareAndSet(false, true)) {
                                    result.success(null)
                                }
                            }

                            override fun onError(
                                composition: Composition,
                                exportResult: ExportResult,
                                exportException: ExportException,
                            ) {
                                activeTransformers.remove(jobId)
                                overlays.forEach { it.releaseBitmap() }
                                if (completed.compareAndSet(false, true)) {
                                    result.error(
                                        "transcode_failed",
                                        exportException.message ?: "Could not transcode video.",
                                        null,
                                    )
                                }
                            }
                        })
                        .build()
                    activeTransformers[jobId] = transformer
                    transformer.start(editedItem, outputPath)
                }
            } catch (error: Exception) {
                replyError(result, "transcode_failed", error.message ?: "Could not transcode video.")
            }
        }
    }

    private fun handleProbe(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path")
        if (path == null) {
            replyError(result, "invalid_args", "Missing path.")
            return
        }
        try {
            val probed = probeVideoFile(path)
            replySuccess(
                result,
                mapOf(
                    "width" to probed.width,
                    "height" to probed.height,
                    "durationSeconds" to probed.durationSeconds,
                ),
            )
        } catch (error: Exception) {
            replyError(result, "probe_failed", error.message ?: "Could not probe video.")
        }
    }

    private fun handleExtractPoster(call: MethodCall, result: MethodChannel.Result) {
        val inputPath = call.argument<String>("inputPath")
        val outputPath = call.argument<String>("outputPath")
        val atMs = (call.argument<Number>("atMs")?.toLong() ?: 0L).coerceAtLeast(0L)
        val maxWidth = (call.argument<Number>("maxWidth")?.toInt() ?: 480).coerceAtLeast(16)
        if (inputPath == null || outputPath == null) {
            replyError(result, "invalid_args", "Missing poster arguments.")
            return
        }
        val retriever = MediaMetadataRetriever()
        var bitmap: Bitmap? = null
        var scaled: Bitmap? = null
        try {
            retriever.setDataSource(inputPath)
            val atUs = atMs * 1000L
            bitmap = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
                retriever.getScaledFrameAtTime(
                    atUs,
                    MediaMetadataRetriever.OPTION_CLOSEST_SYNC,
                    maxWidth,
                    maxWidth,
                )
            } else {
                retriever.getFrameAtTime(atUs, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
            }
            if (bitmap == null) {
                replySuccess(result, false)
                return
            }
            val target = if (bitmap.width > maxWidth) {
                val targetHeight = ((bitmap.height.toDouble() * maxWidth) / bitmap.width)
                    .roundToInt()
                    .coerceAtLeast(1)
                scaled = Bitmap.createScaledBitmap(bitmap, maxWidth, targetHeight, true)
                scaled
            } else {
                bitmap
            }
            FileOutputStream(outputPath).use { out ->
                val ok = target.compress(Bitmap.CompressFormat.JPEG, 85, out)
                out.flush()
                replySuccess(result, ok)
            }
        } catch (_: Exception) {
            replySuccess(result, false)
        } finally {
            if (scaled != null && scaled !== bitmap) scaled.recycle()
            bitmap?.recycle()
            runCatching { retriever.release() }
        }
    }

    /**
     * Decodes audio in [startMs, startMs + lengthMs), downmixes/resamples to mono 16 kHz PCM16,
     * encodes as Opus (20 kbps) via MediaCodec, and muxes into an Ogg container (API 29+).
     */
    private fun handleExtractCaptionAudio(call: MethodCall, result: MethodChannel.Result) {
        val jobId = call.argument<String>("jobId") ?: "audio"
        val inputPath = call.argument<String>("inputPath")
        val outputPath = call.argument<String>("outputPath")
        val startMs = (call.argument<Number>("startMs")?.toLong() ?: 0L).coerceAtLeast(0L)
        val lengthMs = (call.argument<Number>("lengthMs")?.toLong() ?: 0L).coerceAtLeast(1L)
        if (inputPath == null || outputPath == null) {
            replyError(result, "invalid_args", "Missing caption audio arguments.")
            return
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            replyError(result, "unsupported", "Ogg Opus muxing requires Android 10+.")
            return
        }
        val cancelled = AtomicBoolean(false)
        cancelledAudioJobs[jobId] = cancelled
        try {
            extractMonoOpusOgg(
                inputPath = inputPath,
                outputPath = outputPath,
                startUs = startMs * 1000L,
                endUs = (startMs + lengthMs) * 1000L,
                cancelled = cancelled,
            )
            replySuccess(result, null)
        } catch (error: Exception) {
            File(outputPath).delete()
            replyError(result, "audio_extract_failed", error.message ?: "Could not extract audio.")
        } finally {
            cancelledAudioJobs.remove(jobId)
        }
    }

    private data class ProbedVideo(
        val width: Int,
        val height: Int,
        val durationSeconds: Double,
    )

    private fun probeVideoFile(path: String): ProbedVideo {
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(path)
            val rawW = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)
                ?.toIntOrNull() ?: 0
            val rawH = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)
                ?.toIntOrNull() ?: 0
            val rotation = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)
                ?.toIntOrNull() ?: 0
            val durationMs = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                ?.toLongOrNull() ?: 0L
            val rotated = (rotation % 180) != 0
            val width = if (rotated) rawH else rawW
            val height = if (rotated) rawW else rawH
            return ProbedVideo(
                width = width,
                height = height,
                durationSeconds = durationMs / 1000.0,
            )
        } finally {
            runCatching { retriever.release() }
        }
    }

    private fun computeScaledDimensions(width: Int, height: Int, maxDim: Int): Pair<Int, Int> {
        if (width <= 0 || height <= 0) return 0 to 0
        val scale = min(1.0, min(maxDim.toDouble() / width, maxDim.toDouble() / height))
        val scaledW = ((width * scale).toInt() / 2) * 2
        val scaledH = ((height * scale).toInt() / 2) * 2
        return scaledW.coerceAtLeast(2) to scaledH.coerceAtLeast(2)
    }

    @android.annotation.TargetApi(Build.VERSION_CODES.Q)
    private fun extractMonoOpusOgg(
        inputPath: String,
        outputPath: String,
        startUs: Long,
        endUs: Long,
        cancelled: AtomicBoolean,
    ) {
        val extractor = MediaExtractor()
        var decoder: MediaCodec? = null
        var encoder: MediaCodec? = null
        var muxer: MediaMuxer? = null
        try {
            extractor.setDataSource(inputPath)
            var audioTrack = -1
            var inputFormat: MediaFormat? = null
            for (i in 0 until extractor.trackCount) {
                val fmt = extractor.getTrackFormat(i)
                val mime = fmt.getString(MediaFormat.KEY_MIME) ?: ""
                if (mime.startsWith("audio/")) {
                    audioTrack = i
                    inputFormat = fmt
                    break
                }
            }
            if (audioTrack < 0 || inputFormat == null) {
                error("No audio track found.")
            }
            extractor.selectTrack(audioTrack)
            extractor.seekTo(startUs, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)

            val inputMime = inputFormat.getString(MediaFormat.KEY_MIME)!!
            val srcRate = inputFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            val srcChannels = inputFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT)

            val pcmOut = java.io.ByteArrayOutputStream()
            decoder = MediaCodec.createDecoderByType(inputMime)
            decoder.configure(inputFormat, null, null, 0)
            decoder.start()

            val decInfo = MediaCodec.BufferInfo()
            var decInputDone = false
            var decOutputDone = false
            while (!decOutputDone) {
                if (cancelled.get()) error("Cancelled")
                if (!decInputDone) {
                    val inIdx = decoder.dequeueInputBuffer(10_000)
                    if (inIdx >= 0) {
                        val inBuf = decoder.getInputBuffer(inIdx)!!
                        val sampleSize = extractor.readSampleData(inBuf, 0)
                        val pts = extractor.sampleTime
                        if (sampleSize < 0 || pts > endUs) {
                            decoder.queueInputBuffer(
                                inIdx, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM,
                            )
                            decInputDone = true
                        } else {
                            decoder.queueInputBuffer(inIdx, 0, sampleSize, pts, 0)
                            extractor.advance()
                        }
                    }
                }
                val outIdx = decoder.dequeueOutputBuffer(decInfo, 10_000)
                if (outIdx >= 0) {
                    if (decInfo.size > 0 && decInfo.presentationTimeUs in startUs..endUs) {
                        val outBuf = decoder.getOutputBuffer(outIdx)!!
                        outBuf.position(decInfo.offset)
                        outBuf.limit(decInfo.offset + decInfo.size)
                        val chunk = ByteArray(decInfo.size)
                        outBuf.get(chunk)
                        pcmOut.write(downmixAndResampleTo16kMono(chunk, srcRate, srcChannels))
                    }
                    decoder.releaseOutputBuffer(outIdx, false)
                    if ((decInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                        decOutputDone = true
                    }
                }
            }
            decoder.stop()
            decoder.release()
            decoder = null

            val pcmBytes = pcmOut.toByteArray()
            if (pcmBytes.isEmpty()) error("No decoded audio samples.")

            val targetRate = 16_000
            val encFormat = MediaFormat.createAudioFormat(
                MediaFormat.MIMETYPE_AUDIO_OPUS,
                targetRate,
                1,
            ).apply {
                setInteger(MediaFormat.KEY_BIT_RATE, 20_000)
                setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 16_384)
            }
            encoder = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_OPUS)
            encoder.configure(encFormat, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            encoder.start()

            muxer = MediaMuxer(outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_OGG)
            var muxTrack = -1
            var muxStarted = false
            val encInfo = MediaCodec.BufferInfo()
            var offset = 0
            var totalSamples = 0L
            val frameBytes = 640 // 20 ms at 16 kHz mono PCM16 (320 samples * 2 bytes)
            var encInputDone = false
            var encOutputDone = false

            while (!encOutputDone) {
                if (cancelled.get()) error("Cancelled")
                if (!encInputDone) {
                    val inIdx = encoder.dequeueInputBuffer(10_000)
                    if (inIdx >= 0) {
                        val inBuf = encoder.getInputBuffer(inIdx)!!
                        inBuf.clear()
                        if (offset >= pcmBytes.size) {
                            encoder.queueInputBuffer(
                                inIdx, 0, 0,
                                (totalSamples * 1_000_000L) / targetRate,
                                MediaCodec.BUFFER_FLAG_END_OF_STREAM,
                            )
                            encInputDone = true
                        } else {
                            val toWrite = min(min(frameBytes, inBuf.capacity()), pcmBytes.size - offset)
                            inBuf.put(pcmBytes, offset, toWrite)
                            val ptsUs = (totalSamples * 1_000_000L) / targetRate
                            encoder.queueInputBuffer(inIdx, 0, toWrite, ptsUs, 0)
                            offset += toWrite
                            totalSamples += toWrite / 2
                        }
                    }
                }
                val outIdx = encoder.dequeueOutputBuffer(encInfo, 10_000)
                when {
                    outIdx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                        if (!muxStarted) {
                            muxTrack = muxer.addTrack(encoder.outputFormat)
                            muxer.start()
                            muxStarted = true
                        }
                    }
                    outIdx >= 0 -> {
                        val outBuf = encoder.getOutputBuffer(outIdx)!!
                        if (encInfo.size > 0 &&
                            (encInfo.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) == 0 &&
                            muxStarted
                        ) {
                            outBuf.position(encInfo.offset)
                            outBuf.limit(encInfo.offset + encInfo.size)
                            muxer.writeSampleData(muxTrack, outBuf, encInfo)
                        }
                        encoder.releaseOutputBuffer(outIdx, false)
                        if ((encInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                            encOutputDone = true
                        }
                    }
                }
            }
            if (muxStarted) muxer.stop()
        } finally {
            runCatching { decoder?.stop() }
            runCatching { decoder?.release() }
            runCatching { encoder?.stop() }
            runCatching { encoder?.release() }
            runCatching { muxer?.release() }
            runCatching { extractor.release() }
        }
    }

    private fun downmixAndResampleTo16kMono(
        pcm16: ByteArray,
        srcRate: Int,
        srcChannels: Int,
    ): ByteArray {
        val channels = srcChannels.coerceAtLeast(1)
        val frameCount = pcm16.size / (2 * channels)
        if (frameCount <= 0) return ByteArray(0)
        val bb = ByteBuffer.wrap(pcm16).order(ByteOrder.LITTLE_ENDIAN)
        val mono = ShortArray(frameCount)
        for (i in 0 until frameCount) {
            var sum = 0
            for (c in 0 until channels) {
                sum += bb.short.toInt()
            }
            mono[i] = (sum / channels).toShort()
        }
        val targetRate = 16_000
        if (srcRate == targetRate) {
            val out = ByteBuffer.allocate(mono.size * 2).order(ByteOrder.LITTLE_ENDIAN)
            for (s in mono) out.putShort(s)
            return out.array()
        }
        val outCount = ((frameCount.toLong() * targetRate) / srcRate).toInt().coerceAtLeast(1)
        val out = ByteBuffer.allocate(outCount * 2).order(ByteOrder.LITTLE_ENDIAN)
        val ratio = srcRate.toDouble() / targetRate.toDouble()
        for (i in 0 until outCount) {
            val srcPos = i * ratio
            val idx = srcPos.toInt().coerceIn(0, frameCount - 1)
            val nextIdx = (idx + 1).coerceIn(0, frameCount - 1)
            val frac = srcPos - idx
            val sample = (mono[idx] * (1.0 - frac) + mono[nextIdx] * frac).roundToInt()
                .coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt())
            out.putShort(sample.toShort())
        }
        return out.array()
    }

    private fun replySuccess(result: MethodChannel.Result, value: Any?) {
        mainHandler.post { result.success(value) }
    }

    private fun replyError(result: MethodChannel.Result, code: String, message: String) {
        mainHandler.post { result.error(code, message, null) }
    }

    private class TimedBitmapOverlay(
        private val bitmap: Bitmap,
        private val position: String,
        private val startUs: Long?,
        private val endUs: Long?,
    ) : BitmapOverlay() {
        private val blankBitmap: Bitmap = Bitmap.createBitmap(1, 1, Bitmap.Config.ARGB_8888)
        private val settings: StaticOverlaySettings = run {
            val (overlayY, bgY) = when (position) {
                "top" -> 1f to 0.86f
                "bottom" -> -1f to -0.86f
                else -> 0f to 0f
            }
            StaticOverlaySettings.Builder()
                .setOverlayFrameAnchor(0f, overlayY)
                .setBackgroundFrameAnchor(0f, bgY)
                .build()
        }

        override fun getBitmap(presentationTimeUs: Long): Bitmap {
            if (startUs != null && endUs != null &&
                (presentationTimeUs < startUs || presentationTimeUs >= endUs)
            ) {
                return blankBitmap
            }
            return bitmap
        }

        override fun getOverlaySettings(presentationTimeUs: Long): StaticOverlaySettings = settings

        fun releaseBitmap() {
            if (!bitmap.isRecycled) bitmap.recycle()
            if (!blankBitmap.isRecycled) blankBitmap.recycle()
        }
    }

    companion object {
        const val CHANNEL_NAME = "dzeroth/video_transcoder"
    }
}
