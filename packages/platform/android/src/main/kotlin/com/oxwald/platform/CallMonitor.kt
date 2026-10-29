package com.oxwald.platform

import android.Manifest
import android.annotation.TargetApi
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.telephony.PhoneStateListener
import android.telephony.TelephonyCallback
import android.telephony.TelephonyManager
import java.util.concurrent.Executor

/**
 * Detects phone/VoIP calls without requiring any permission:
 *  - API 31+: `AudioManager.addOnModeChangedListener` (no permission) + `TelephonyCallback` only if the host app
 *    holds READ_PHONE_STATE.
 *  - API 26-30: `PhoneStateListener(LISTEN_CALL_STATE)` (no permission needed before API 31) + 1 s polling of
 *    `AudioManager.mode` while active (catches VoIP calls, which only change the audio mode).
 *
 * [onCallChanged] is invoked on the main thread whenever the combined "in call" state flips.
 */
class CallMonitor(
    private val context: Context,
    private val audioManager: AudioManager,
    private val handler: Handler,
    private val onCallChanged: (Boolean) -> Unit,
) {
    private val executor = Executor { handler.post(it) }
    private var started = false
    private var modeInCall = false
    private var telephonyInCall = false
    private var reported = false

    private var modeListener: Any? = null
    private var telephonyCallback: Any? = null

    @Suppress("DEPRECATION")
    private var phoneStateListener: PhoneStateListener? = null

    private val poll = object : Runnable {
        override fun run() {
            refresh()
            handler.postDelayed(this, POLL_INTERVAL_MS)
        }
    }

    private val telephony: TelephonyManager? get() = context.getSystemService(TelephonyManager::class.java)

    val inCall: Boolean get() = reported

    fun start() {
        if (started) return
        started = true
        modeInCall = CallModes.isCall(audioManager.mode)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) startApi31() else startLegacy()
        publish()
    }

    fun stop() {
        if (!started) return
        started = false
        handler.removeCallbacks(poll)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) stopApi31() else stopLegacy()
        modeListener = null
        telephonyCallback = null
        phoneStateListener = null
    }

    /** Re-reads the audio mode synchronously (call before acting on a focus change). */
    fun refresh() {
        if (!started) return
        modeInCall = CallModes.isCall(audioManager.mode)
        publish()
    }

    private fun publish() {
        val now = modeInCall || telephonyInCall
        if (now != reported) {
            reported = now
            onCallChanged(now)
        }
    }

    @TargetApi(Build.VERSION_CODES.S)
    private fun startApi31() {
        val listener = AudioManager.OnModeChangedListener { mode ->
            handler.post {
                modeInCall = CallModes.isCall(mode)
                publish()
            }
        }
        audioManager.addOnModeChangedListener(executor, listener)
        modeListener = listener

        val granted = context.checkSelfPermission(Manifest.permission.READ_PHONE_STATE) ==
            PackageManager.PERMISSION_GRANTED
        val tm = telephony
        if (granted && tm != null) {
            val callback = object : TelephonyCallback(), TelephonyCallback.CallStateListener {
                override fun onCallStateChanged(state: Int) {
                    handler.post {
                        telephonyInCall = state != TelephonyManager.CALL_STATE_IDLE
                        publish()
                    }
                }
            }
            try {
                tm.registerTelephonyCallback(executor, callback)
                telephonyCallback = callback
            } catch (_: SecurityException) {
                // Permission revoked between check and registration: mode listener alone is enough.
            }
        }
    }

    @TargetApi(Build.VERSION_CODES.S)
    private fun stopApi31() {
        (modeListener as? AudioManager.OnModeChangedListener)?.let { audioManager.removeOnModeChangedListener(it) }
        (telephonyCallback as? TelephonyCallback)?.let { telephony?.unregisterTelephonyCallback(it) }
    }

    @Suppress("DEPRECATION")
    private fun startLegacy() {
        val listener = object : PhoneStateListener() {
            @Deprecated("Deprecated in Java")
            override fun onCallStateChanged(state: Int, phoneNumber: String?) {
                telephonyInCall = state != TelephonyManager.CALL_STATE_IDLE
                publish()
            }
        }
        try {
            telephony?.listen(listener, PhoneStateListener.LISTEN_CALL_STATE)
            phoneStateListener = listener
        } catch (_: SecurityException) {
            // Some OEM builds guard call state; polling below still catches calls via the audio mode.
        }
        handler.postDelayed(poll, POLL_INTERVAL_MS)
    }

    @Suppress("DEPRECATION")
    private fun stopLegacy() {
        phoneStateListener?.let { telephony?.listen(it, PhoneStateListener.LISTEN_NONE) }
    }

    companion object {
        const val POLL_INTERVAL_MS = 1000L
    }
}
