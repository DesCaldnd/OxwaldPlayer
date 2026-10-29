package com.oxwald.platform.location

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class LocationPolicyTest {
    private fun fix(lat: Double = 55.0, lon: Double = 37.0, t: Long = 1_000, acc: Double? = 50.0, speed: Double? = null) =
        Fix(lat, lon, acc, t, speed)

    @Test
    fun idleByDefaultAndWhenNotPlayingOrSlow() {
        assertEquals(UpdatePlan(15 * 60_000L, 500f), LocationPolicy.plan(false, null))
        assertEquals(LocationPolicy.IDLE, LocationPolicy.plan(false, 20.0))
        assertEquals(LocationPolicy.IDLE, LocationPolicy.plan(true, null))
        assertEquals(LocationPolicy.IDLE, LocationPolicy.plan(true, 1.0))
    }

    @Test
    fun roadModeOnlyWhilePlayingAndMoving() {
        assertEquals(LocationPolicy.ROAD, LocationPolicy.plan(true, 4.0))
        assertEquals(LocationPolicy.ROAD, LocationPolicy.plan(true, 25.0))
        assertTrue(LocationPolicy.ROAD.minTimeMs in 60_000L..120_000L)
    }

    @Test
    fun speedFromFixThenDerived() {
        assertEquals(7.0, LocationPolicy.speedOf(null, fix(speed = 7.0))!!, 1e-9)
        assertEquals(0.0, LocationPolicy.speedOf(null, fix(speed = 0.0))!!, 1e-9)
        assertNull(LocationPolicy.speedOf(null, fix()))
        val a = fix(lat = 55.0, t = 0)
        val b = fix(lat = 55.009, t = 100_000) // about 1 km in 100 s
        assertEquals(10.0, LocationPolicy.speedOf(a, b)!!, 0.2)
        assertNull(LocationPolicy.speedOf(a, fix(lat = 55.009, t = 0)))
        assertNull(LocationPolicy.speedOf(a, fix(lat = 55.009, t = 11 * 60_000L)))
        // A negative reported speed is ignored in favour of the derived one.
        assertEquals(10.0, LocationPolicy.speedOf(a, b.copy(speedMps = -1.0))!!, 0.2)
    }

    @Test
    fun betterFix() {
        assertTrue(LocationPolicy.isBetter(fix(), null))
        assertTrue(LocationPolicy.isBetter(fix(t = 2), fix(t = 1, acc = 1.0)))
        assertFalse(LocationPolicy.isBetter(fix(t = 1), fix(t = 2)))
        assertTrue(LocationPolicy.isBetter(fix(t = 1, acc = 10.0), fix(t = 1, acc = 20.0)))
        assertFalse(LocationPolicy.isBetter(fix(t = 1, acc = 30.0), fix(t = 1, acc = 20.0)))
        assertTrue(LocationPolicy.isBetter(fix(t = 1, acc = 30.0), fix(t = 1, acc = null)))
        assertFalse(LocationPolicy.isBetter(fix(t = 1, acc = null), fix(t = 1, acc = null)))
    }

    @Test
    fun freshness() {
        assertTrue(LocationPolicy.isFresh(fix(t = 1_000_000), 1_000_000))
        assertTrue(LocationPolicy.isFresh(fix(t = 1_000_000), 1_000_000 + LocationPolicy.MAX_FIX_AGE_MS))
        assertFalse(LocationPolicy.isFresh(fix(t = 1_000_000), 1_000_001 + LocationPolicy.MAX_FIX_AGE_MS))
        assertFalse(LocationPolicy.isFresh(fix(t = 1_000_000), 1_000_000 - 120_000))
    }

    @Test
    fun wireAndToStringDoNotLeakCoordinates() {
        val f = fix(lat = 55.123456, lon = 37.654321, t = 5, acc = null, speed = 1.5)
        assertEquals(
            mapOf("lat" to 55.123456, "lon" to 37.654321, "accuracy" to null, "timeMs" to 5L, "speed" to 1.5),
            f.toWire(),
        )
        assertEquals("Fix(t=5)", f.toString())
    }

    @Test
    fun countryFallbackChain() {
        assertEquals("RU", CountryResolver.resolve("ru", "de", "us"))
        assertEquals("DE", CountryResolver.resolve("", "de", "us"))
        assertEquals("DE", CountryResolver.resolve(null, " De ", "us"))
        assertEquals("US", CountryResolver.resolve("rus", "d1", "us"))
        assertNull(CountryResolver.resolve(null, "", "x"))
        assertNull(CountryResolver.resolve(null, null, null))
        assertNull(CountryResolver.normalize("é1"))
    }
}
