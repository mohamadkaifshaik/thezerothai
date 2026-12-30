package com.dzeroth.dzeroth

import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.sin
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** Sound on its way to the speech engine: mono, 16 kHz, and exactly as long as it was. */
class MonoResamplerTest {
    private fun bytes(vararg samples: Int): ByteArray =
        ByteBuffer.allocate(samples.size * 2).order(ByteOrder.LITTLE_ENDIAN)
            .apply { samples.forEach { putShort(it.toShort()) } }.array()

    private fun samples(pcm: ByteArray): List<Int> =
        ByteBuffer.wrap(pcm).order(ByteOrder.LITTLE_ENDIAN).asShortBuffer()
            .let { b -> List(b.remaining()) { b.get().toInt() } }

    private fun tone(rate: Int, hertz: Double, seconds: Double) =
        bytes(*IntArray((rate * seconds).toInt()) { (10_000 * sin(2 * PI * hertz * it / rate)).toInt() })

    @Test
    fun soundInPiecesLosesNothing() {
        // Decoders hand out 1024 frames at a time. Rounding each piece down would make a five-minute message 0.4 s
        // shorter, and a tap on one of its last words would play another one.
        for (rate in listOf(44_100, 48_000, 24_000, 16_000, 8_000)) {
            val resampler = MonoResampler(rate, 1)
            val pieces = 60 * rate / 1024
            var got = 0L
            repeat(pieces) { got += resampler.add(ByteArray(2048)).size / 2 }
            val want = pieces * 1024L * 16_000 / rate
            assertTrue("$rate Hz: $got samples, not $want", abs(got - want) <= 1)
        }
    }

    @Test
    fun piecesGiveTheSameAsTheWhole() {
        val sound = tone(44_100, 440.0, 0.5)
        val whole = MonoResampler(44_100, 1).add(sound)
        val resampler = MonoResampler(44_100, 1)
        val pieces = sound.toList().chunked(1000).map { resampler.add(it.toByteArray()) }
        assertArrayEquals(whole, pieces.reduce { a, b -> a + b })
    }

    @Test
    fun sixteenKilohertzMonoStaysAsItIs() {
        val sound = bytes(0, 1, -1, 32_767, -32_768, 5)
        assertArrayEquals(sound, MonoResampler(16_000, 1).add(sound))
    }

    @Test
    fun channelsAreMixed() {
        assertEquals(listOf(150, -20_000), samples(MonoResampler(16_000, 2).add(bytes(100, 200, -10_000, -30_000))))
    }

    @Test
    fun aVoiceKeepsItsLoudnessAndWhatIsAboveItGoes() {
        fun loudest(hertz: Double) =
            samples(MonoResampler(48_000, 1).add(tone(48_000, hertz, 0.2))).maxOf { abs(it) }
        assertTrue(loudest(440.0) > 9_800)
        assertTrue("16 kHz must not come back as another tone", loudest(16_000.0) < 200)
    }
}
