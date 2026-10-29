package com.oxwald.platform.equalizer

import kotlin.math.abs
import kotlin.math.ln
import kotlin.math.roundToInt
import kotlin.math.sqrt

/** Which native effect serves the equalizer on a given API level. */
enum class EqualizerBackend { DYNAMICS_PROCESSING, LEGACY_EQUALIZER }

/** Pure helpers of the native equalizer (§5.4): no Android types so they run in plain JUnit. */
object EqualizerMath {
    /** First API level with `DynamicsProcessing`. */
    const val DYNAMICS_MIN_SDK = 28

    /** The 10 standard band centers (Hz) reported on the `DynamicsProcessing` backend. */
    val STANDARD_CENTERS: List<Double> = listOf(31.0, 62.0, 125.0, 250.0, 500.0, 1000.0, 2000.0, 4000.0, 8000.0, 16000.0)

    /** Upper edge of the last band; DynamicsProcessing cutoffs must stay below Nyquist of 44.1 kHz material. */
    const val MAX_CUTOFF_HZ = 20000.0

    fun backendFor(sdkInt: Int): EqualizerBackend =
        if (sdkInt >= DYNAMICS_MIN_SDK) EqualizerBackend.DYNAMICS_PROCESSING else EqualizerBackend.LEGACY_EQUALIZER

    /**
     * Upper cutoff of every band: the geometric mean of neighbouring centers; the last band extends by the same
     * ratio as the one before it, capped at [MAX_CUTOFF_HZ].
     */
    fun bandEdges(centers: List<Double>): List<Double> {
        if (centers.isEmpty()) return emptyList()
        val edges = ArrayList<Double>(centers.size)
        for (i in 0 until centers.size - 1) edges.add(sqrt(centers[i] * centers[i + 1]))
        val last = centers.last()
        val ratio = if (centers.size > 1) last / centers[centers.size - 2] else 2.0
        edges.add(minOf(last * sqrt(ratio), MAX_CUTOFF_HZ))
        return edges
    }

    fun dbToMillibel(db: Double): Int = (db * 100.0).roundToInt()

    fun millibelToDb(millibel: Int): Double = millibel / 100.0

    fun clamp(value: Int, min: Int, max: Int): Int = value.coerceIn(min, max)

    fun milliHzToHz(milliHz: Int): Double = milliHz / 1000.0

    /**
     * Gain (dB) at each of [centers], read from the curve [frequenciesHz] / [gainsDb] by log-frequency interpolation
     * (exact where a frequency matches; flat beyond the ends). Mismatched or empty input yields 0 dB everywhere.
     */
    fun gainsAt(centers: List<Double>, frequenciesHz: List<Double>, gainsDb: List<Double>): List<Double> {
        val n = minOf(frequenciesHz.size, gainsDb.size)
        if (n == 0) return centers.map { 0.0 }
        val points = (0 until n).map { frequenciesHz[it] to gainsDb[it] }.filter { it.first > 0 }.sortedBy { it.first }
        if (points.isEmpty()) return centers.map { 0.0 }
        return centers.map { c ->
            when {
                c <= points.first().first -> points.first().second
                c >= points.last().first -> points.last().second
                else -> {
                    val hi = points.indexOfFirst { it.first >= c }
                    val (f1, g1) = points[hi]
                    val (f0, g0) = points[hi - 1]
                    if (f1 == f0) g1 else g0 + (g1 - g0) * (ln(c) - ln(f0)) / (ln(f1) - ln(f0))
                }
            }
        }
    }

    /** Legacy backend: all band levels (millibels) lowered by |preamp| then clamped to the device range. */
    fun shiftForPreamp(levelsMb: List<Int>, preampDb: Double, minMb: Int, maxMb: Int): List<Int> {
        val shift = abs(dbToMillibel(preampDb))
        return levelsMb.map { clamp(it - shift, minMb, maxMb) }
    }

    /** Legacy backend: dB curve → clamped device band levels with the preamp applied. */
    fun legacyLevels(
        deviceCentersHz: List<Double>,
        frequenciesHz: List<Double>,
        gainsDb: List<Double>,
        preampDb: Double,
        minMb: Int,
        maxMb: Int,
    ): List<Int> {
        val mb = gainsAt(deviceCentersHz, frequenciesHz, gainsDb).map { clamp(dbToMillibel(it), minMb, maxMb) }
        return shiftForPreamp(mb, preampDb, minMb, maxMb)
    }

    /** DynamicsProcessing: input gain (dB) from the preamp; positive values are not allowed (anti-clip only). */
    fun inputGainDb(preampDb: Double): Double = minOf(preampDb, 0.0)

    /** Whether [sessionId] can be bound to an effect (0 is the global mix; negatives are invalid). */
    fun isValidSession(sessionId: Int): Boolean = sessionId > 0

    /** Whether the equalizer is usable: legacy needs the system effect, API 28+ is assumed until creation fails. */
    fun isAvailable(sdkInt: Int, hasLegacyEqualizer: Boolean, creationFailed: Boolean): Boolean =
        !creationFailed && (backendFor(sdkInt) == EqualizerBackend.DYNAMICS_PROCESSING || hasLegacyEqualizer)
}
