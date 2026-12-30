package com.dzeroth.dzeroth

import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.roundToInt

/**
 * 16-bit sound of any rate and number of channels, as one channel at 16 kHz.
 *
 * It keeps its place between two pieces, so a long recording comes out exactly as long as it was. Each sample is the mean
 * of the stretch it stands for, which also takes away what 16 kHz cannot hold.
 */
class MonoResampler(srcRate: Int, private val channels: Int) {
    /** Samples of the source for one of ours. */
    private val ratio = srcRate.toDouble() / RATE

    /** What the sample being made still needs of the source, and its sum so far. */
    private var need = ratio
    private var sum = 0.0

    /** [pcm16]: little-endian, whole frames. */
    fun add(pcm16: ByteArray): ByteArray {
        val source = ByteBuffer.wrap(pcm16).order(ByteOrder.LITTLE_ENDIAN).asShortBuffer()
        val frames = source.remaining() / channels
        val out = ByteBuffer.allocate(((frames / ratio).toInt() + 2) * 2).order(ByteOrder.LITTLE_ENDIAN)
        repeat(frames) {
            var mixed = 0
            repeat(channels) { mixed += source.get() }
            val sample = mixed.toDouble() / channels
            var left = 1.0
            while (left >= need) {
                out.putShort(((sum + sample * need) / ratio).roundToInt().toShort())
                left -= need
                need = ratio
                sum = 0.0
            }
            sum += sample * left
            need -= left
        }
        return out.array().copyOf(out.position())
    }

    companion object {
        const val RATE = 16_000
    }
}
