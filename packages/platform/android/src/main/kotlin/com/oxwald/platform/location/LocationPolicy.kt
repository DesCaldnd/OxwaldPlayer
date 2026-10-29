package com.oxwald.platform.location

import kotlin.math.asin
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.sqrt

/** One location fix as sent over the wire. Held in memory only; never logged (see [toString]). */
data class Fix(
    val lat: Double,
    val lon: Double,
    val accuracyM: Double?,
    val timeMs: Long,
    val speedMps: Double?,
) {
    fun toWire(): Map<String, Any?> =
        mapOf("lat" to lat, "lon" to lon, "accuracy" to accuracyM, "timeMs" to timeMs, "speed" to speedMps)

    /** Never prints coordinates. */
    override fun toString() = "Fix(t=$timeMs)"
}

/** How often the platform listeners ask for updates. */
data class UpdatePlan(val minTimeMs: Long, val minDistanceM: Float, val gps: Boolean = false)

/** Pure policy for the location listeners (unit-tested). */
object LocationPolicy {
    /** Default low-power mode: one fix per 15 minutes or 500 m. */
    val IDLE = UpdatePlan(15 * 60_000L, 500f)

    /** Road mode: only while playing and moving, 90 s or 100 m. */
    val ROAD = UpdatePlan(90_000L, 100f)

    /** Road mode with precise permission: GPS provider, only while playing and moving (or car audio). */
    val ROAD_PRECISE = UpdatePlan(3_000L, 10f, gps = true)

    /** Number of latest speeds considered, so a short stop at a traffic light does not end road mode. */
    const val RECENT_SPEEDS = 3

    /** Speed from which the user is considered to travel (about 14 km/h). */
    const val MOVING_SPEED_MPS = 4.0

    /** Longest gap over which a speed is derived from two fixes. */
    const val MAX_SPEED_GAP_MS = 10 * 60_000L

    /** A cached fix older than this is not returned as "last known". */
    const val MAX_FIX_AGE_MS = 6 * 60 * 60_000L

    /**
     * Update plan. Road mode needs [playing] and a speed from [MOVING_SPEED_MPS]. With the [precise] permission car
     * audio ([car]) alone also enables it and the GPS provider is used; coarse-only keeps the network-based road plan.
     */
    fun plan(playing: Boolean, speedMps: Double?, car: Boolean = false, precise: Boolean = false): UpdatePlan {
        val moving = speedMps != null && speedMps >= MOVING_SPEED_MPS
        if (!playing || !(moving || (precise && car))) return IDLE
        return if (precise) ROAD_PRECISE else ROAD
    }

    /** Highest of the last [RECENT_SPEEDS] known speeds (newest last), or null when none is known. */
    fun recentSpeed(speeds: List<Double?>): Double? = speeds.takeLast(RECENT_SPEEDS).filterNotNull().maxOrNull()

    /** Providers to listen to for [plan], in registration order. */
    fun providers(plan: UpdatePlan, precise: Boolean): List<String> =
        if (precise && plan.gps) listOf(GPS, NETWORK, PASSIVE) else listOf(PASSIVE, NETWORK)

    const val GPS = "gps"
    const val NETWORK = "network"
    const val PASSIVE = "passive"

    /** Speed reported by the fix, else derived from [previous]; null when unknown. */
    fun speedOf(previous: Fix?, current: Fix): Double? {
        current.speedMps?.let { if (it >= 0) return it }
        if (previous == null) return null
        val dt = current.timeMs - previous.timeMs
        if (dt <= 0 || dt > MAX_SPEED_GAP_MS) return null
        return distanceM(previous.lat, previous.lon, current.lat, current.lon) / (dt / 1000.0)
    }

    /** True when [candidate] should replace [current] as the best known fix (newer wins; equal age → more accurate). */
    fun isBetter(candidate: Fix, current: Fix?): Boolean {
        if (current == null) return true
        if (candidate.timeMs != current.timeMs) return candidate.timeMs > current.timeMs
        return (candidate.accuracyM ?: Double.MAX_VALUE) < (current.accuracyM ?: Double.MAX_VALUE)
    }

    fun isFresh(fix: Fix, nowMs: Long) = nowMs - fix.timeMs in -60_000L..MAX_FIX_AGE_MS

    fun distanceM(lat1: Double, lon1: Double, lat2: Double, lon2: Double): Double {
        fun rad(d: Double) = Math.toRadians(d)
        val dLat = rad(lat2 - lat1)
        val dLon = rad(lon2 - lon1)
        val h = sin(dLat / 2).pow(2) + cos(rad(lat1)) * cos(rad(lat2)) * sin(dLon / 2).pow(2)
        return 2 * 6371008.8 * asin(min(1.0, sqrt(h)))
    }
}

/** Country code fallback chain: network → SIM → locale (pure). */
object CountryResolver {
    /** Upper-case ISO 3166-1 alpha-2 code, or null when [raw] is not two ASCII letters. */
    fun normalize(raw: String?): String? {
        val s = raw?.trim().orEmpty()
        return if (s.length == 2 && s.all { it in 'a'..'z' || it in 'A'..'Z' }) s.uppercase() else null
    }

    fun resolve(network: String?, sim: String?, locale: String?): String? =
        normalize(network) ?: normalize(sim) ?: normalize(locale)
}
