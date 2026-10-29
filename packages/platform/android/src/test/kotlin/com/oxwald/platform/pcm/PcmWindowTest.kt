package com.oxwald.platform.pcm

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.FileNotFoundException
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.TimeoutException

class PcmWindowTest {
    private fun pcm16(vararg samples: Int): ByteBuffer {
        val b = ByteBuffer.allocate(samples.size * 2).order(ByteOrder.LITTLE_ENDIAN)
        samples.forEach { b.putShort(it.toShort()) }
        b.flip()
        return b
    }

    @Test
    fun windowIsValidatedAndCapped() {
        val w = PcmWindow.of(1000, 30_000)
        assertEquals(1_000_000L, w.startUs)
        assertEquals(12_000_000L, w.durationUs)
        assertEquals(13_000_000L, w.endUs)
        assertEquals(PcmWindow(0, 5_000_000), PcmWindow.of(0, 5000))
        assertThrows { PcmWindow.of(-1, 10) }
        assertThrows { PcmWindow.of(0, 0) }
    }

    @Test
    fun targetFrames() {
        assertEquals(44100 * 3, PcmWindow.of(0, 3000).targetFrames(44100))
        assertEquals(16, PcmWindow.of(0, 1).targetFrames(16000))
    }

    @Test
    fun sliceDropsFramesBeforeStart() {
        val w = PcmWindow.of(1000, 1000) // [1 s, 2 s) at 1 kHz → 1000 frames
        // Buffer starts 0.5 s before the window: the first 500 frames are dropped.
        assertEquals(500 to 524, w.slice(500_000, 1024, 1000, 0))
        // Starts inside the window.
        assertEquals(0 to 1000, w.slice(1_000_000, 1024, 1000, 0))
        assertEquals(0 to 1000, w.slice(1_200_000, 1024, 1000, 0))
        // Entirely before the window.
        assertEquals(100 to 0, w.slice(0, 100, 1000, 0))
        // Fractional offsets round up (no frame earlier than the start).
        assertEquals(1 to 9, w.slice(999_500, 10, 1000, 0))
    }

    @Test
    fun sliceLimitsByFrameCountOnceStarted() {
        val w = PcmWindow.of(0, 1000)
        assertEquals(0 to 200, w.slice(5_000_000, 1024, 1000, 800)) // pts jitter ignored after the start
        assertEquals(10 to 0, w.slice(0, 10, 1000, 1000))
        assertEquals(0 to 0, w.slice(0, 0, 1000, 0))
        assertEquals(0 to 0, w.slice(0, 10, 0, 0))
    }

    @Test
    fun encodings() {
        assertEquals(PcmEncoding.PCM_16BIT, PcmEncoding.fromAndroid(null))
        assertEquals(PcmEncoding.PCM_16BIT, PcmEncoding.fromAndroid(2))
        assertEquals(PcmEncoding.PCM_8BIT, PcmEncoding.fromAndroid(3))
        assertEquals(PcmEncoding.PCM_FLOAT, PcmEncoding.fromAndroid(4))
        assertEquals(PcmEncoding.PCM_24BIT_PACKED, PcmEncoding.fromAndroid(21))
        assertEquals(PcmEncoding.PCM_32BIT, PcmEncoding.fromAndroid(22))
        assertThrows { PcmEncoding.fromAndroid(99) }
    }

    @Test
    fun pcm16ToFloatKeepsInterleavingAndHonorsSkip() {
        val src = pcm16(0, 16384, -32768, 32767, 100, -100) // 3 stereo frames
        val dest = FloatArray(4)
        val n = PcmConvert.toFloat(src, PcmEncoding.PCM_16BIT, 2, 1, 2, dest, 0)
        assertEquals(4, n)
        assertArrayEquals(floatArrayOf(-1f, 32767 / 32768f, 100 / 32768f, -100 / 32768f), dest, 1e-7f)
        assertEquals(0, src.position()) // source untouched
        assertEquals(0, PcmConvert.toFloat(src, PcmEncoding.PCM_16BIT, 2, 0, 0, dest, 0))
        assertEquals(3, PcmConvert.framesIn(12, PcmEncoding.PCM_16BIT, 2))
        assertEquals(0, PcmConvert.framesIn(12, PcmEncoding.PCM_16BIT, 0))
    }

    @Test
    fun otherEncodingsToFloat() {
        val f = ByteBuffer.allocate(12).order(ByteOrder.LITTLE_ENDIAN).putFloat(0.5f).putFloat(2f).putFloat(-3f)
        f.flip()
        val out = FloatArray(3)
        PcmConvert.toFloat(f, PcmEncoding.PCM_FLOAT, 1, 0, 3, out, 0)
        assertArrayEquals(floatArrayOf(0.5f, 1f, -1f), out, 0f) // clamped

        val u8 = ByteBuffer.wrap(byteArrayOf(0, 128.toByte(), 255.toByte()))
        PcmConvert.toFloat(u8, PcmEncoding.PCM_8BIT, 1, 0, 3, out, 0)
        assertArrayEquals(floatArrayOf(-1f, 0f, 127 / 128f), out, 1e-7f)

        // 24-bit packed: 0x400000 (0.5), 0xC00000 (-0.5), 0x000001
        val p24 = ByteBuffer.wrap(byteArrayOf(0, 0, 0x40, 0, 0, 0xC0.toByte(), 1, 0, 0))
        PcmConvert.toFloat(p24, PcmEncoding.PCM_24BIT_PACKED, 1, 0, 3, out, 0)
        assertArrayEquals(floatArrayOf(0.5f, -0.5f, 1 / 8388608f), out, 1e-9f)

        val i32 = ByteBuffer.allocate(8).order(ByteOrder.LITTLE_ENDIAN).putInt(Int.MIN_VALUE).putInt(1 shl 30)
        i32.flip()
        PcmConvert.toFloat(i32, PcmEncoding.PCM_32BIT, 2, 0, 1, out, 1)
        assertArrayEquals(floatArrayOf(0.5f, -1f, 0.5f), out, 1e-7f)
    }

    @Test
    fun accumulatorCollectsTheWindowAcrossBuffers() {
        // 1 kHz mono, window [2 ms, 7 ms) → 5 frames; buffers of 4 frames starting at 0, 4 ms, 8 ms.
        val w = PcmWindow(2000, 5000)
        val acc = PcmAccumulator(1000, 1, w.targetFrames(1000))
        assertEquals(5, acc.capacityFrames)
        assertEquals(2, acc.append(pcm16(0, 1, 2, 3), PcmEncoding.PCM_16BIT, 0, w))
        assertFalse(acc.isFull)
        assertEquals(3, acc.append(pcm16(4, 5, 6, 7), PcmEncoding.PCM_16BIT, 4000, w))
        assertTrue(acc.isFull)
        assertEquals(0, acc.append(pcm16(8, 9), PcmEncoding.PCM_16BIT, 8000, w))
        assertArrayEquals(floatArrayOf(2f, 3f, 4f, 5f, 6f).map { it / 32768f }.toFloatArray(), acc.samples(), 0f)

        val bytes = acc.toLittleEndianBytes()
        assertEquals(20, bytes.size)
        val back = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)
        assertEquals(2f / 32768f, back.getFloat(0), 0f)
        assertEquals(6f / 32768f, back.getFloat(16), 0f)
        val wire = acc.toWire()
        assertEquals(1000, wire["sampleRate"])
        assertEquals(1, wire["channels"])
        assertArrayEquals(bytes, wire["pcm"] as ByteArray)
    }

    @Test
    fun accumulatorStereoAndEmpty() {
        val w = PcmWindow(0, 2000)
        val acc = PcmAccumulator(1000, 2, w.targetFrames(1000))
        acc.append(pcm16(1, -1, 2, -2, 3, -3), PcmEncoding.PCM_16BIT, 0, w)
        assertEquals(2, acc.frames)
        assertEquals(4, acc.samples().size)
        assertEquals(-2f / 32768f, acc.samples()[3], 0f)
        val empty = PcmAccumulator(0, 0, 0)
        assertEquals(0, empty.capacityFrames)
        assertEquals(0, empty.toLittleEndianBytes().size)
    }

    @Test
    fun errorCodes() {
        assertEquals("unsupported", PcmErrors.code(PcmDecodeException("unsupported", "x")))
        assertEquals("bad_args", PcmErrors.code(IllegalArgumentException()))
        assertEquals("timeout", PcmErrors.code(TimeoutException()))
        assertEquals("not_found", PcmErrors.code(FileNotFoundException()))
        assertEquals("unsupported", PcmErrors.code(UnsupportedOperationException()))
        assertEquals("decode_failed", PcmErrors.code(IllegalStateException()))
    }

    private fun assertThrows(block: () -> Unit) {
        try {
            block()
        } catch (_: Exception) {
            return
        }
        throw AssertionError("expected an exception")
    }
}
