package com.oxwald.platform.equalizer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.sqrt

class EqualizerMathTest {
    private val centers = EqualizerMath.STANDARD_CENTERS

    @Test
    fun backendByApiLevel() {
        assertEquals(EqualizerBackend.LEGACY_EQUALIZER, EqualizerMath.backendFor(26))
        assertEquals(EqualizerBackend.LEGACY_EQUALIZER, EqualizerMath.backendFor(27))
        assertEquals(EqualizerBackend.DYNAMICS_PROCESSING, EqualizerMath.backendFor(28))
        assertEquals(EqualizerBackend.DYNAMICS_PROCESSING, EqualizerMath.backendFor(35))
    }

    @Test
    fun bandEdgesAreGeometricMeans() {
        val edges = EqualizerMath.bandEdges(centers)
        assertEquals(10, edges.size)
        assertEquals(sqrt(31.0 * 62.0), edges[0], 1e-9)
        assertEquals(sqrt(8000.0 * 16000.0), edges[8], 1e-9)
        assertEquals(EqualizerMath.MAX_CUTOFF_HZ, edges[9], 0.0)
        assertTrue(edges.zipWithNext().all { (a, b) -> a < b })
        edges.forEachIndexed { i, e -> assertTrue(e > centers[i]) }
    }

    @Test
    fun bandEdgesSmallInputs() {
        assertEquals(emptyList<Double>(), EqualizerMath.bandEdges(emptyList()))
        assertEquals(listOf(sqrt(2.0) * 100), EqualizerMath.bandEdges(listOf(100.0)))
        assertEquals(sqrt(100.0 * 200.0), EqualizerMath.bandEdges(listOf(100.0, 200.0))[0], 1e-9)
    }

    @Test
    fun decibelMillibelConversion() {
        assertEquals(1250, EqualizerMath.dbToMillibel(12.5))
        assertEquals(-600, EqualizerMath.dbToMillibel(-6.0))
        assertEquals(1, EqualizerMath.dbToMillibel(0.006))
        assertEquals(-3.5, EqualizerMath.millibelToDb(-350), 0.0)
        assertEquals(1000, EqualizerMath.clamp(5000, -1500, 1000))
        assertEquals(-1500, EqualizerMath.clamp(-5000, -1500, 1000))
        assertEquals(200, EqualizerMath.clamp(200, -1500, 1000))
        assertEquals(60.0, EqualizerMath.milliHzToHz(60000), 0.0)
        assertEquals(14000.0, EqualizerMath.milliHzToHz(14000000), 0.0)
    }

    @Test
    fun preampShiftsDownAndClamps() {
        assertEquals(listOf(-300, 0, 700), EqualizerMath.shiftForPreamp(listOf(0, 300, 1000), -3.0, -1500, 1500))
        assertEquals(listOf(-1500, -1500), EqualizerMath.shiftForPreamp(listOf(-1400, -1500), -3.0, -1500, 1500))
        // a positive preamp is treated by magnitude (never boosts)
        assertEquals(listOf(-300), EqualizerMath.shiftForPreamp(listOf(0), 3.0, -1500, 1500))
        assertEquals(listOf(500), EqualizerMath.shiftForPreamp(listOf(500), 0.0, -1500, 1500))
    }

    @Test
    fun gainsAtInterpolatesInLogFrequency() {
        val f = listOf(100.0, 10000.0)
        val g = listOf(0.0, 10.0)
        val out = EqualizerMath.gainsAt(listOf(50.0, 100.0, 1000.0, 10000.0, 20000.0), f, g)
        assertEquals(listOf(0.0, 0.0, 5.0, 10.0, 10.0), out.map { Math.round(it * 1e6) / 1e6 })
    }

    @Test
    fun gainsAtHandlesDegenerateInput() {
        assertEquals(listOf(0.0, 0.0), EqualizerMath.gainsAt(listOf(1.0, 2.0), emptyList(), emptyList()))
        assertEquals(listOf(0.0), EqualizerMath.gainsAt(listOf(1.0), listOf(0.0), listOf(5.0)))
        // unsorted + duplicate frequency
        assertEquals(listOf(4.0), EqualizerMath.gainsAt(listOf(500.0), listOf(1000.0, 1000.0, 100.0), listOf(4.0, 4.0, 4.0)))
        // extra gains ignored
        assertEquals(listOf(2.0), EqualizerMath.gainsAt(listOf(100.0), listOf(100.0), listOf(2.0, 9.0)))
    }

    @Test
    fun legacyLevelsCombineClampAndPreamp() {
        val levels = EqualizerMath.legacyLevels(
            listOf(60.0, 230.0, 910.0),
            listOf(60.0, 230.0, 910.0),
            listOf(12.0, -20.0, 3.0),
            -2.0,
            -1500,
            1500,
        )
        assertEquals(listOf(1000, -1500, 100), levels)
    }

    @Test
    fun inputGainNeverBoosts() {
        assertEquals(-4.5, EqualizerMath.inputGainDb(-4.5), 0.0)
        assertEquals(0.0, EqualizerMath.inputGainDb(3.0), 0.0)
    }

    @Test
    fun sessionValidity() {
        assertFalse(EqualizerMath.isValidSession(0))
        assertFalse(EqualizerMath.isValidSession(-1))
        assertTrue(EqualizerMath.isValidSession(42))
    }

    @Test
    fun availability() {
        assertTrue(EqualizerMath.isAvailable(30, hasLegacyEqualizer = false, creationFailed = false))
        assertFalse(EqualizerMath.isAvailable(30, hasLegacyEqualizer = true, creationFailed = true))
        assertTrue(EqualizerMath.isAvailable(27, hasLegacyEqualizer = true, creationFailed = false))
        assertFalse(EqualizerMath.isAvailable(27, hasLegacyEqualizer = false, creationFailed = false))
    }
}
