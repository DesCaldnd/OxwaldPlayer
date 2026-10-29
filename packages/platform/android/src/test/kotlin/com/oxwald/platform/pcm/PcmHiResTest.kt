package com.oxwald.platform.pcm

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.sin

/** High-resolution / multichannel decoder output (device report: FLAC tracks ended with NaN valence / arousal). */
class PcmHiResTest {
    private val rates = listOf(44100, 48000, 88200, 96000, 176400, 192000)
    private val channelCounts = listOf(1, 2, 6)

    private fun wave(frames: Int, channels: Int, rate: Int): DoubleArray =
        DoubleArray(frames * channels) { 0.8 * sin(2 * PI * 440.0 * (it / channels) / rate) }

    private fun encode(x: DoubleArray, enc: PcmEncoding): ByteBuffer {
        val b = ByteBuffer.allocate(x.size * enc.bytesPerSample).order(ByteOrder.LITTLE_ENDIAN)
        for (v in x) {
            when (enc) {
                PcmEncoding.PCM_16BIT -> b.putShort((v * 32767).toInt().toShort())
                PcmEncoding.PCM_8BIT -> b.put((v * 127 + 128).toInt().toByte())
                PcmEncoding.PCM_FLOAT -> b.putFloat(v.toFloat())
                PcmEncoding.PCM_32BIT -> b.putInt((v * 2147483647.0).toInt())
                PcmEncoding.PCM_24BIT_PACKED -> {
                    val i = (v * 8388607).toInt()
                    b.put(i.toByte()).put((i shr 8).toByte()).put((i shr 16).toByte())
                }
            }
        }
        b.flip()
        return b
    }

    @Test
    fun everyEncodingRateAndChannelCountConvertsFinite() {
        for (enc in PcmEncoding.entries) for (rate in rates) for (ch in channelCounts) {
            val frames = rate / 20
            val x = wave(frames, ch, rate)
            val acc = PcmAccumulator(rate, ch, frames)
            val kept = acc.append(encode(x, enc), enc, 0, PcmWindow(0, 1_000_000))
            assertEquals("$enc $rate $ch", frames, kept)
            val s = acc.samples()
            assertEquals(frames * ch, s.size)
            val tol = if (enc == PcmEncoding.PCM_8BIT) 0.02 else 1e-3
            for (i in s.indices) {
                assertTrue("$enc $rate $ch #$i = ${s[i]}", s[i].isFinite() && abs(s[i] - x[i]) < tol)
            }
            val mono = acc.process(PcmOptions(mono = true)).samples
            assertEquals(frames, mono.size)
            assertTrue(mono.all { it.isFinite() && abs(it) <= 1f })
            assertEquals(0L, acc.stats.nonFinite)
        }
    }

    @Test
    fun packed24BitFullScaleAndSign() {
        val b = ByteBuffer.wrap(byteArrayOf(0, 0, 0x80.toByte(), 0xFF.toByte(), 0xFF.toByte(), 0x7F, 1, 0, 0, 0xFF.toByte(), 0xFF.toByte(), 0xFF.toByte()))
        val out = FloatArray(4)
        PcmConvert.toFloat(b, PcmEncoding.PCM_24BIT_PACKED, 1, 0, 4, out, 0)
        assertEquals(-1f, out[0], 0f)
        assertEquals(8388607f / 8388608f, out[1], 0f)
        assertEquals(1f / 8388608f, out[2], 0f)
        assertEquals(-1f / 8388608f, out[3], 0f)
    }

    @Test
    fun int32FullScaleStaysInRange() {
        val b = ByteBuffer.allocate(8).order(ByteOrder.LITTLE_ENDIAN).putInt(Int.MIN_VALUE).putInt(Int.MAX_VALUE)
        b.flip()
        val out = FloatArray(2)
        PcmConvert.toFloat(b, PcmEncoding.PCM_32BIT, 1, 0, 2, out, 0)
        assertEquals(-1f, out[0], 0f)
        assertTrue(out[1] <= 1f)
    }

    @Test
    fun floatNanInfAreReplacedAndCounted() {
        // NaN fails every comparison, so the old `if (v > 1) ... else if (v < -1)` clamp let it through.
        val src = ByteBuffer.allocate(24).order(ByteOrder.LITTLE_ENDIAN)
        listOf(Float.NaN, Float.POSITIVE_INFINITY, Float.NEGATIVE_INFINITY, 3f, -3f, 0.25f).forEach { src.putFloat(it) }
        src.flip()
        val out = FloatArray(6)
        val stats = PcmStats()
        PcmConvert.toFloat(src, PcmEncoding.PCM_FLOAT, 1, 0, 6, out, 0, stats)
        assertEquals(listOf(0f, 0f, 0f, 1f, -1f, 0.25f), out.toList())
        assertEquals(3L, stats.nonFinite)
        assertEquals(2L, stats.clipped)
        assertTrue(stats.suspicious)
    }

    @Test
    fun smallShareOfNonFiniteIsNotSuspicious() {
        val s = PcmStats()
        s.samples = 100_000
        s.nonFinite = 50
        assertFalse(s.suspicious)
        s.nonFinite = 101
        assertTrue(s.suspicious)
    }

    @Test
    fun integerPcmMistakenForFloatIsDetected() {
        // The decoder delivers 24-bit audio in 32-bit ints; a stale output format claims float.
        val rate = 44100
        val x = wave(4096, 2, rate)
        val acc = PcmAccumulator(rate, 2, 4096)
        try {
            acc.append(encode(x, PcmEncoding.PCM_32BIT), PcmEncoding.PCM_FLOAT, 0, PcmWindow(0, 1_000_000))
            fail("expected PcmFormatMismatch")
        } catch (e: PcmFormatMismatch) {
            // retried without the float hint by PcmDecoder
        }
    }

    @Test
    fun legitimateFloatStreamIsNotFlagged() {
        val acc = PcmAccumulator(96000, 2, 4800)
        acc.append(encode(wave(4800, 2, 96000), PcmEncoding.PCM_FLOAT), PcmEncoding.PCM_FLOAT, 0, PcmWindow(0, 1_000_000))
        assertEquals(PcmEncoding.PCM_FLOAT, acc.encoding)
        assertEquals(0L, acc.stats.nonFinite)
    }

    @Test
    fun wireCarriesFormatForTheLog() {
        val acc = PcmAccumulator(96000, 6, 960)
        acc.append(encode(wave(960, 6, 96000), PcmEncoding.PCM_24BIT_PACKED), PcmEncoding.PCM_24BIT_PACKED, 0, PcmWindow(0, 1_000_000))
        val wire = acc.process(PcmOptions(mono = true)).toWire()
        assertEquals(96000, wire["sampleRate"])
        assertEquals(1, wire["channels"])
        assertEquals("PCM_24BIT_PACKED", wire["encoding"])
        assertEquals(0, wire["nonFinite"])
    }
}
