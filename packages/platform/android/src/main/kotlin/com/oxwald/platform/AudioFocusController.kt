package com.oxwald.platform

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper

/**
 * Owns audio focus for the app (the player runs with handleAudioFocus=false). Translates Android focus changes,
 * call state and BECOMING_NOISY into [FocusEvent]s, runs them through [FocusPolicy] and forwards resulting
 * [FocusAction]s to [emit]. All callbacks are delivered on the main thread.
 */
class AudioFocusController(
    private val context: Context,
    private val emit: (FocusAction) -> Unit,
) {
    private val handler = Handler(Looper.getMainLooper())
    private val audioManager = context.getSystemService(AudioManager::class.java)
    private val policy = FocusPolicy()
    private val callMonitor = CallMonitor(context, audioManager, handler) { inCall ->
        dispatch(if (inCall) FocusEvent.CALL_STARTED else FocusEvent.CALL_ENDED)
    }

    private var focusRequest: AudioFocusRequest? = null
    private var noisyRegistered = false

    var state = FocusState()
        private set

    private val focusListener = AudioManager.OnAudioFocusChangeListener { change ->
        // The dialer usually grabs focus right as the mode flips: settle call state first.
        callMonitor.refresh()
        FocusEvent.fromFocusChange(change)?.let(::dispatch)
    }

    private val noisyReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (intent.action == AudioManager.ACTION_AUDIO_BECOMING_NOISY) dispatch(FocusEvent.BECOMING_NOISY)
        }
    }

    fun start() {
        callMonitor.start()
        registerNoisy()
    }

    fun dispose() {
        abandon()
        callMonitor.stop()
        unregisterNoisy()
    }

    fun configure(behavior: FocusBehavior, duckLevel: Double) {
        policy.behavior = behavior
        policy.duckLevel = duckLevel
    }

    /** Requests AUDIOFOCUS_GAIN; returns "granted", "delayed" or "failed". */
    fun request(): String {
        val request = focusRequest ?: AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build(),
            )
            .setWillPauseWhenDucked(false)
            .setAcceptsDelayedFocusGain(true)
            .setOnAudioFocusChangeListener(focusListener, handler)
            .build()
            .also { focusRequest = it }
        callMonitor.refresh()
        return when (audioManager.requestAudioFocus(request)) {
            AudioManager.AUDIOFOCUS_REQUEST_GRANTED -> {
                // A fresh grant means we are no longer ducked.
                if (state.ducked) dispatch(FocusEvent.GAIN)
                "granted"
            }
            AudioManager.AUDIOFOCUS_REQUEST_DELAYED -> {
                // Focus will arrive later via GAIN (e.g. after a call); the policy then resumes playback.
                state = state.copy(isPlaying = false, pausedFor = PausedFor.FOCUS)
                "delayed"
            }
            else -> "failed"
        }
    }

    fun abandon() {
        focusRequest?.let { audioManager.abandonAudioFocusRequest(it) }
        focusRequest = null
        apply(policy.abandon(state))
    }

    fun setPlaying(playing: Boolean) {
        dispatch(if (playing) FocusEvent.PLAYBACK_STARTED else FocusEvent.PLAYBACK_STOPPED)
    }

    private fun dispatch(event: FocusEvent) = apply(policy.decide(event, state))

    private fun apply(decision: FocusDecision) {
        state = decision.state
        decision.actions.forEach(emit)
    }

    private fun registerNoisy() {
        if (noisyRegistered) return
        val filter = IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            context.registerReceiver(noisyReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            context.registerReceiver(noisyReceiver, filter)
        }
        noisyRegistered = true
    }

    private fun unregisterNoisy() {
        if (!noisyRegistered) return
        try {
            context.unregisterReceiver(noisyReceiver)
        } catch (_: IllegalArgumentException) {
            // Already unregistered.
        }
        noisyRegistered = false
    }
}
