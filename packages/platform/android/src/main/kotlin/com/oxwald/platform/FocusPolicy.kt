package com.oxwald.platform

/**
 * Pure audio-focus decision logic (spec §5.3). No Android dependencies, so it is unit-testable with plain JUnit.
 *
 * The rule set:
 *  - Calls (ringing / in call / VoIP) ALWAYS pause; playback resumes after the call only if we paused for it.
 *  - Headphones unplugged (BECOMING_NOISY) pauses and never auto-resumes.
 *  - LOSS_TRANSIENT_CAN_DUCK always ducks (never stops), regardless of [FocusBehavior].
 *  - LOSS / LOSS_TRANSIENT follow the user's [FocusBehavior]; the default [FocusBehavior.KEEP_PLAYING] means
 *    "continue except calls", which lets music play on while e.g. the camera records video.
 */
enum class FocusBehavior(val wire: String) {
    PAUSE("pause"),
    DUCK("duck"),
    KEEP_PLAYING("keepPlaying");

    companion object {
        fun fromWire(value: String?): FocusBehavior = entries.firstOrNull { it.wire == value } ?: KEEP_PLAYING
    }
}

enum class FocusEvent {
    GAIN,
    LOSS,
    LOSS_TRANSIENT,
    LOSS_TRANSIENT_CAN_DUCK,
    CALL_STARTED,
    CALL_ENDED,
    BECOMING_NOISY,

    /** The user (or the app) started playback. */
    PLAYBACK_STARTED,

    /** The user (or the app) paused/stopped playback. */
    PLAYBACK_STOPPED;

    companion object {
        /** Maps an `AudioManager.AUDIOFOCUS_*` change value; null for values that are not focus changes. */
        fun fromFocusChange(change: Int): FocusEvent? = when (change) {
            AUDIOFOCUS_GAIN, AUDIOFOCUS_GAIN_TRANSIENT, AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK,
            AUDIOFOCUS_GAIN_TRANSIENT_EXCLUSIVE -> GAIN
            AUDIOFOCUS_LOSS -> LOSS
            AUDIOFOCUS_LOSS_TRANSIENT -> LOSS_TRANSIENT
            AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK -> LOSS_TRANSIENT_CAN_DUCK
            else -> null
        }

        // Mirrors android.media.AudioManager constants (kept here to stay Android-free).
        const val AUDIOFOCUS_GAIN = 1
        const val AUDIOFOCUS_GAIN_TRANSIENT = 2
        const val AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK = 3
        const val AUDIOFOCUS_GAIN_TRANSIENT_EXCLUSIVE = 4
        const val AUDIOFOCUS_LOSS = -1
        const val AUDIOFOCUS_LOSS_TRANSIENT = -2
        const val AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK = -3
    }
}

/** Why the policy produced an action; sent to Dart as the `reason` field. */
enum class FocusReason(val wire: String) {
    FOCUS_GAIN("focusGain"),
    FOCUS_LOSS("focusLoss"),
    FOCUS_LOSS_TRANSIENT("focusLossTransient"),
    FOCUS_LOSS_TRANSIENT_CAN_DUCK("focusLossTransientCanDuck"),
    CALL("call"),
    CALL_ENDED("callEnded"),
    BECOMING_NOISY("becomingNoisy"),
}

sealed class FocusAction {
    abstract val reason: FocusReason

    /** Wire `type` for the Dart event channel. */
    abstract val type: String

    data class Pause(override val reason: FocusReason) : FocusAction() {
        override val type get() = "pause"
    }

    data class Resume(override val reason: FocusReason) : FocusAction() {
        override val type get() = "resume"
    }

    data class Duck(val level: Double, override val reason: FocusReason) : FocusAction() {
        override val type get() = "duck"
    }

    data class Unduck(override val reason: FocusReason) : FocusAction() {
        override val type get() = "unduck"
    }

    /** Output became noisy (headphones unplugged): the player must pause. */
    data class Noisy(override val reason: FocusReason = FocusReason.BECOMING_NOISY) : FocusAction() {
        override val type get() = "noisy"
    }
}

/** Wire format of a [FocusAction] for the Dart event channel. */
fun FocusAction.toMap(): Map<String, Any> {
    val map = mutableMapOf<String, Any>("type" to type, "reason" to reason.wire)
    if (this is FocusAction.Duck) map["level"] = level
    return map
}

/** What we paused for, i.e. what may auto-resume playback later. */
enum class PausedFor { FOCUS, CALL }

data class FocusState(
    val isPlaying: Boolean = false,
    val inCall: Boolean = false,
    val ducked: Boolean = false,
    val pausedFor: PausedFor? = null,
)

data class FocusDecision(val actions: List<FocusAction>, val state: FocusState) {
    val action: FocusAction? get() = actions.firstOrNull()
}

/** Audio modes treated as "a call is active" (ringing, cellular call, VoIP, call screening/redirect). */
object CallModes {
    const val MODE_NORMAL = 0
    const val MODE_RINGTONE = 1
    const val MODE_IN_CALL = 2
    const val MODE_IN_COMMUNICATION = 3
    const val MODE_CALL_SCREENING = 4
    const val MODE_CALL_REDIRECT = 5
    const val MODE_COMMUNICATION_REDIRECT = 6

    fun isCall(mode: Int): Boolean = mode in MODE_RINGTONE..MODE_COMMUNICATION_REDIRECT
}

class FocusPolicy(behavior: FocusBehavior = FocusBehavior.KEEP_PLAYING, duckLevel: Double = DEFAULT_DUCK_LEVEL) {
    var behavior: FocusBehavior = behavior
    var duckLevel: Double = clampDuck(duckLevel)
        set(value) {
            field = clampDuck(value)
        }

    /** Pure transition: given an [event] and the current [state], returns the actions and the next state. */
    fun decide(event: FocusEvent, state: FocusState): FocusDecision = when (event) {
        FocusEvent.PLAYBACK_STARTED -> FocusDecision(emptyList(), state.copy(isPlaying = true, pausedFor = null))
        FocusEvent.PLAYBACK_STOPPED -> FocusDecision(emptyList(), state.copy(isPlaying = false))
        FocusEvent.CALL_STARTED -> onCallStarted(state)
        FocusEvent.CALL_ENDED -> onCallEnded(state)
        FocusEvent.BECOMING_NOISY ->
            if (state.isPlaying) {
                FocusDecision(listOf(FocusAction.Noisy()), state.copy(isPlaying = false, pausedFor = null))
            } else {
                // Never auto-resume into the speaker after an unplug, even if a call/focus pause was pending.
                FocusDecision(emptyList(), state.copy(pausedFor = null))
            }
        FocusEvent.GAIN -> onGain(state)
        FocusEvent.LOSS_TRANSIENT_CAN_DUCK -> duck(state, FocusReason.FOCUS_LOSS_TRANSIENT_CAN_DUCK)
        FocusEvent.LOSS -> onLoss(state, FocusReason.FOCUS_LOSS, transient = false)
        FocusEvent.LOSS_TRANSIENT -> onLoss(state, FocusReason.FOCUS_LOSS_TRANSIENT, transient = true)
    }

    /** Convenience overload matching the spec's (event, behavior, inCall, wasPlaying) signature. */
    fun decide(event: FocusEvent, inCall: Boolean, wasPlaying: Boolean): FocusDecision =
        decide(event, FocusState(isPlaying = wasPlaying, inCall = inCall))

    /** We abandoned focus (playback stopped for good): restore volume and forget pending auto-resumes. */
    fun abandon(state: FocusState): FocusDecision = FocusDecision(
        if (state.ducked) listOf(FocusAction.Unduck(FocusReason.FOCUS_GAIN)) else emptyList(),
        state.copy(ducked = false, pausedFor = null),
    )

    private fun onCallStarted(state: FocusState): FocusDecision {
        if (state.inCall) return FocusDecision(emptyList(), state)
        val next = state.copy(inCall = true)
        return if (state.isPlaying) {
            FocusDecision(
                listOf(FocusAction.Pause(FocusReason.CALL)),
                next.copy(isPlaying = false, pausedFor = PausedFor.CALL),
            )
        } else {
            FocusDecision(emptyList(), next)
        }
    }

    private fun onCallEnded(state: FocusState): FocusDecision {
        if (!state.inCall) return FocusDecision(emptyList(), state)
        val next = state.copy(inCall = false)
        return if (state.pausedFor == PausedFor.CALL) {
            FocusDecision(
                listOf(FocusAction.Resume(FocusReason.CALL_ENDED)),
                next.copy(isPlaying = true, pausedFor = null),
            )
        } else {
            FocusDecision(emptyList(), next)
        }
    }

    private fun onGain(state: FocusState): FocusDecision {
        val actions = mutableListOf<FocusAction>()
        var next = state
        if (state.ducked) {
            actions += FocusAction.Unduck(FocusReason.FOCUS_GAIN)
            next = next.copy(ducked = false)
        }
        if (state.pausedFor == PausedFor.FOCUS && !state.inCall) {
            actions += FocusAction.Resume(FocusReason.FOCUS_GAIN)
            next = next.copy(isPlaying = true, pausedFor = null)
        }
        return FocusDecision(actions, next)
    }

    private fun onLoss(state: FocusState, reason: FocusReason, transient: Boolean): FocusDecision {
        // During a call the call logic owns playback; the dialer's focus request must not change anything.
        if (state.inCall) return FocusDecision(emptyList(), state)
        return when (behavior) {
            FocusBehavior.KEEP_PLAYING -> FocusDecision(emptyList(), state)
            FocusBehavior.DUCK -> duck(state, reason)
            FocusBehavior.PAUSE ->
                if (state.isPlaying) {
                    FocusDecision(
                        listOf(FocusAction.Pause(reason)),
                        // A permanent loss never auto-resumes (Android guidelines); a transient one resumes on GAIN.
                        state.copy(isPlaying = false, pausedFor = if (transient) PausedFor.FOCUS else null),
                    )
                } else {
                    FocusDecision(emptyList(), state)
                }
        }
    }

    private fun duck(state: FocusState, reason: FocusReason): FocusDecision {
        if (state.ducked) return FocusDecision(emptyList(), state)
        return FocusDecision(listOf(FocusAction.Duck(duckLevel, reason)), state.copy(ducked = true))
    }

    companion object {
        const val DEFAULT_DUCK_LEVEL = 0.3

        fun clampDuck(level: Double): Double = if (level.isNaN()) DEFAULT_DUCK_LEVEL else level.coerceIn(0.0, 1.0)
    }
}
