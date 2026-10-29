package com.oxwald.platform.equalizer

import android.media.audiofx.AudioEffect
import android.media.audiofx.DynamicsProcessing
import android.media.audiofx.Equalizer
import android.os.Build
import android.util.Log

/**
 * Owns the native equalizer effect (§5.4): `DynamicsProcessing` pre-EQ on API 28+, `Equalizer` below. All failures
 * (effect missing, session gone, vendor bugs) turn into "unavailable" instead of exceptions.
 */
class EqualizerController(private val sdkInt: Int = Build.VERSION.SDK_INT) {
    private var dynamics: DynamicsProcessing? = null
    private var legacy: Equalizer? = null
    private var creationFailed = false
    private var enabled = true
    private var lastApply: Curve? = null
    private var legacyCenters: List<Double> = emptyList()

    private class Curve(val freqs: List<Double>, val gains: List<Double>, val preampDb: Double)

    @Synchronized
    fun isAvailable(): Boolean = EqualizerMath.isAvailable(sdkInt, hasLegacyEqualizer(), creationFailed)

    @Synchronized
    fun deviceBandFrequencies(): List<Double> = when {
        dynamics != null -> EqualizerMath.STANDARD_CENTERS
        legacy != null -> legacyCenters
        else -> emptyList()
    }

    /** Binds to [sessionId], releasing the previous effect; 0 / invalid only detaches. */
    @Synchronized
    fun attach(sessionId: Int) {
        release()
        if (!EqualizerMath.isValidSession(sessionId)) return
        try {
            when (EqualizerMath.backendFor(sdkInt)) {
                EqualizerBackend.DYNAMICS_PROCESSING -> dynamics = createDynamics(sessionId)
                EqualizerBackend.LEGACY_EQUALIZER -> createLegacy(sessionId)
            }
            creationFailed = false
            lastApply?.let { applyCurve(it) }
            setEffectEnabled(enabled)
        } catch (e: Exception) {
            Log.w(TAG, "equalizer unavailable for session $sessionId", e)
            release()
            creationFailed = true
        }
    }

    @Synchronized
    fun detach() = release()

    @Synchronized
    fun apply(frequenciesHz: List<Double>, gainsDb: List<Double>, preampDb: Double) {
        val curve = Curve(frequenciesHz, gainsDb, preampDb)
        lastApply = curve
        guarded { applyCurve(curve) }
    }

    @Synchronized
    fun setEnabled(value: Boolean) {
        enabled = value
        guarded { setEffectEnabled(value) }
    }

    private fun createDynamics(sessionId: Int): DynamicsProcessing {
        val bands = EqualizerMath.STANDARD_CENTERS.size
        val config = DynamicsProcessing.Config.Builder(
            DynamicsProcessing.VARIANT_FAVOR_FREQUENCY_RESOLUTION,
            CHANNELS,
            true, bands, // pre-EQ
            false, 0, // MBC
            false, 0, // post-EQ
            false, // limiter off
        ).build()
        val dp = DynamicsProcessing(0, sessionId, config)
        val edges = EqualizerMath.bandEdges(EqualizerMath.STANDARD_CENTERS)
        for (i in 0 until bands) dp.setPreEqBandAllChannelsTo(i, DynamicsProcessing.EqBand(true, edges[i].toFloat(), 0f))
        return dp
    }

    private fun createLegacy(sessionId: Int) {
        val eq = Equalizer(0, sessionId)
        legacy = eq
        legacyCenters = (0 until eq.numberOfBands.toInt()).map { EqualizerMath.milliHzToHz(eq.getCenterFreq(it.toShort())) }
    }

    private fun applyCurve(curve: Curve) {
        dynamics?.let { dp ->
            val edges = EqualizerMath.bandEdges(EqualizerMath.STANDARD_CENTERS)
            val gains = EqualizerMath.gainsAt(EqualizerMath.STANDARD_CENTERS, curve.freqs, curve.gains)
            for (i in gains.indices) {
                dp.setPreEqBandAllChannelsTo(i, DynamicsProcessing.EqBand(true, edges[i].toFloat(), gains[i].toFloat()))
            }
            dp.setInputGainAllChannelsTo(EqualizerMath.inputGainDb(curve.preampDb).toFloat())
        }
        legacy?.let { eq ->
            val range = eq.bandLevelRange
            val levels = EqualizerMath.legacyLevels(
                legacyCenters, curve.freqs, curve.gains, curve.preampDb, range[0].toInt(), range[1].toInt(),
            )
            levels.forEachIndexed { band, mb -> eq.setBandLevel(band.toShort(), mb.toShort()) }
        }
    }

    private fun setEffectEnabled(value: Boolean) {
        dynamics?.enabled = value
        legacy?.enabled = value
    }

    private fun release() {
        try {
            dynamics?.release()
        } catch (_: Exception) {
        }
        try {
            legacy?.release()
        } catch (_: Exception) {
        }
        dynamics = null
        legacy = null
        legacyCenters = emptyList()
    }

    private inline fun guarded(block: () -> Unit) {
        try {
            block()
        } catch (e: Exception) {
            Log.w(TAG, "equalizer call failed", e)
            release()
            creationFailed = true
        }
    }

    private fun hasLegacyEqualizer(): Boolean = try {
        AudioEffect.queryEffects()?.any { it.type == AudioEffect.EFFECT_TYPE_EQUALIZER } == true
    } catch (_: Exception) {
        false
    }

    private companion object {
        const val TAG = "OxwaldEqualizer"
        const val CHANNELS = 2
    }
}
