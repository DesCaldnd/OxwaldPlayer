package com.oxwald.platform

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class FocusPolicyTest {
    private val playing = FocusState(isPlaying = true)
    private val stopped = FocusState(isPlaying = false)

    private fun policy(behavior: FocusBehavior = FocusBehavior.KEEP_PLAYING, duck: Double = 0.3) =
        FocusPolicy(behavior, duck)

    /** Runs a sequence of events from [start], returning every action and the final state. */
    private fun FocusPolicy.run(start: FocusState, vararg events: FocusEvent): Pair<List<FocusAction>, FocusState> {
        var state = start
        val actions = mutableListOf<FocusAction>()
        for (e in events) {
            val d = decide(e, state)
            actions += d.actions
            state = d.state
        }
        return actions to state
    }

    // --- defaults & config -------------------------------------------------------------------------------------

    @Test
    fun defaultsAreKeepPlayingAnd30Percent() {
        val p = FocusPolicy()
        assertEquals(FocusBehavior.KEEP_PLAYING, p.behavior)
        assertEquals(0.3, p.duckLevel, 0.0)
    }

    @Test
    fun duckLevelIsClamped() {
        assertEquals(1.0, policy(duck = 3.0).duckLevel, 0.0)
        assertEquals(0.0, policy(duck = -1.0).duckLevel, 0.0)
        assertEquals(0.3, policy(duck = Double.NaN).duckLevel, 0.0)
        val p = policy()
        p.duckLevel = 0.5
        assertEquals(0.5, p.duckLevel, 0.0)
    }

    @Test
    fun behaviorFromWire() {
        assertEquals(FocusBehavior.PAUSE, FocusBehavior.fromWire("pause"))
        assertEquals(FocusBehavior.DUCK, FocusBehavior.fromWire("duck"))
        assertEquals(FocusBehavior.KEEP_PLAYING, FocusBehavior.fromWire("keepPlaying"))
        assertEquals(FocusBehavior.KEEP_PLAYING, FocusBehavior.fromWire("bogus"))
        assertEquals(FocusBehavior.KEEP_PLAYING, FocusBehavior.fromWire(null))
    }

    @Test
    fun focusChangeMapping() {
        assertEquals(FocusEvent.GAIN, FocusEvent.fromFocusChange(1))
        assertEquals(FocusEvent.GAIN, FocusEvent.fromFocusChange(2))
        assertEquals(FocusEvent.GAIN, FocusEvent.fromFocusChange(3))
        assertEquals(FocusEvent.GAIN, FocusEvent.fromFocusChange(4))
        assertEquals(FocusEvent.LOSS, FocusEvent.fromFocusChange(-1))
        assertEquals(FocusEvent.LOSS_TRANSIENT, FocusEvent.fromFocusChange(-2))
        assertEquals(FocusEvent.LOSS_TRANSIENT_CAN_DUCK, FocusEvent.fromFocusChange(-3))
        assertNull(FocusEvent.fromFocusChange(0))
    }

    @Test
    fun callModes() {
        assertFalse(CallModes.isCall(CallModes.MODE_NORMAL))
        assertTrue(CallModes.isCall(CallModes.MODE_RINGTONE))
        assertTrue(CallModes.isCall(CallModes.MODE_IN_CALL))
        assertTrue(CallModes.isCall(CallModes.MODE_IN_COMMUNICATION))
        assertTrue(CallModes.isCall(CallModes.MODE_CALL_SCREENING))
        assertTrue(CallModes.isCall(CallModes.MODE_CALL_REDIRECT))
        assertTrue(CallModes.isCall(CallModes.MODE_COMMUNICATION_REDIRECT))
        assertFalse(CallModes.isCall(-2))
        assertFalse(CallModes.isCall(7))
    }

    @Test
    fun actionWireFormat() {
        assertEquals(mapOf("type" to "pause", "reason" to "call"), FocusAction.Pause(FocusReason.CALL).toMap())
        assertEquals(
            mapOf("type" to "resume", "reason" to "callEnded"),
            FocusAction.Resume(FocusReason.CALL_ENDED).toMap(),
        )
        assertEquals(
            mapOf("type" to "duck", "reason" to "focusLossTransientCanDuck", "level" to 0.3),
            FocusAction.Duck(0.3, FocusReason.FOCUS_LOSS_TRANSIENT_CAN_DUCK).toMap(),
        )
        assertEquals(
            mapOf("type" to "unduck", "reason" to "focusGain"),
            FocusAction.Unduck(FocusReason.FOCUS_GAIN).toMap(),
        )
        assertEquals(mapOf("type" to "noisy", "reason" to "becomingNoisy"), FocusAction.Noisy().toMap())
        assertEquals(
            listOf("focusGain", "focusLoss", "focusLossTransient", "focusLossTransientCanDuck", "call", "callEnded",
                "becomingNoisy"),
            FocusReason.entries.map { it.wire },
        )
    }

    // --- keepPlaying (default): camera recording etc. must not stop music ---------------------------------------

    @Test
    fun keepPlayingIgnoresLossAndTransientLoss() {
        val p = policy(FocusBehavior.KEEP_PLAYING)
        for (e in listOf(FocusEvent.LOSS, FocusEvent.LOSS_TRANSIENT)) {
            val d = p.decide(e, playing)
            assertTrue(d.actions.isEmpty())
            assertEquals(playing, d.state)
        }
    }

    @Test
    fun keepPlayingStillDucksOnCanDuck() {
        val d = policy(FocusBehavior.KEEP_PLAYING, 0.25).decide(FocusEvent.LOSS_TRANSIENT_CAN_DUCK, playing)
        assertEquals(FocusAction.Duck(0.25, FocusReason.FOCUS_LOSS_TRANSIENT_CAN_DUCK), d.action)
        assertTrue(d.state.ducked)
        assertTrue(d.state.isPlaying)
    }

    // --- pause behavior ---------------------------------------------------------------------------------------

    @Test
    fun pauseOnTransientLossResumesOnGain() {
        val (actions, state) = policy(FocusBehavior.PAUSE).run(playing, FocusEvent.LOSS_TRANSIENT, FocusEvent.GAIN)
        assertEquals(
            listOf(
                FocusAction.Pause(FocusReason.FOCUS_LOSS_TRANSIENT),
                FocusAction.Resume(FocusReason.FOCUS_GAIN),
            ),
            actions,
        )
        assertEquals(FocusState(isPlaying = true), state)
    }

    @Test
    fun pauseOnPermanentLossDoesNotAutoResume() {
        val (actions, state) = policy(FocusBehavior.PAUSE).run(playing, FocusEvent.LOSS, FocusEvent.GAIN)
        assertEquals(listOf(FocusAction.Pause(FocusReason.FOCUS_LOSS)), actions)
        assertFalse(state.isPlaying)
        assertNull(state.pausedFor)
    }

    @Test
    fun pauseWhenNotPlayingDoesNothing() {
        val d = policy(FocusBehavior.PAUSE).decide(FocusEvent.LOSS_TRANSIENT, stopped)
        assertTrue(d.actions.isEmpty())
        assertEquals(stopped, d.state)
    }

    @Test
    fun pauseBehaviorStillDucksOnCanDuckNeverStops() {
        val (actions, state) = policy(FocusBehavior.PAUSE)
            .run(playing, FocusEvent.LOSS_TRANSIENT_CAN_DUCK, FocusEvent.GAIN)
        assertEquals(
            listOf(
                FocusAction.Duck(0.3, FocusReason.FOCUS_LOSS_TRANSIENT_CAN_DUCK),
                FocusAction.Unduck(FocusReason.FOCUS_GAIN),
            ),
            actions,
        )
        assertEquals(FocusState(isPlaying = true), state)
    }

    // --- duck behavior ----------------------------------------------------------------------------------------

    @Test
    fun duckBehaviorDucksOnLossAndTransientLoss() {
        val p = policy(FocusBehavior.DUCK, 0.4)
        assertEquals(FocusAction.Duck(0.4, FocusReason.FOCUS_LOSS), p.decide(FocusEvent.LOSS, playing).action)
        assertEquals(
            FocusAction.Duck(0.4, FocusReason.FOCUS_LOSS_TRANSIENT),
            p.decide(FocusEvent.LOSS_TRANSIENT, playing).action,
        )
    }

    @Test
    fun duckIsNotRepeatedWhileDucked() {
        val (actions, _) = policy(FocusBehavior.DUCK)
            .run(playing, FocusEvent.LOSS_TRANSIENT_CAN_DUCK, FocusEvent.LOSS_TRANSIENT)
        assertEquals(1, actions.size)
    }

    @Test
    fun gainWithoutPendingStateDoesNothing() {
        val d = policy().decide(FocusEvent.GAIN, playing)
        assertTrue(d.actions.isEmpty())
        assertEquals(playing, d.state)
    }

    // --- calls always pause -----------------------------------------------------------------------------------

    @Test
    fun callPausesInEveryBehaviorAndResumesAfter() {
        for (b in FocusBehavior.entries) {
            val (actions, state) = policy(b).run(playing, FocusEvent.CALL_STARTED, FocusEvent.CALL_ENDED)
            assertEquals(
                "behavior $b",
                listOf(FocusAction.Pause(FocusReason.CALL), FocusAction.Resume(FocusReason.CALL_ENDED)),
                actions,
            )
            assertEquals(FocusState(isPlaying = true), state)
        }
    }

    @Test
    fun callWhenNotPlayingDoesNotResumeAfter() {
        val (actions, state) = policy().run(stopped, FocusEvent.CALL_STARTED, FocusEvent.CALL_ENDED)
        assertTrue(actions.isEmpty())
        assertEquals(stopped, state)
    }

    @Test
    fun duplicateCallEventsAreIgnored() {
        val p = policy()
        val inCall = p.decide(FocusEvent.CALL_STARTED, playing).state
        val again = p.decide(FocusEvent.CALL_STARTED, inCall)
        assertTrue(again.actions.isEmpty())
        assertEquals(inCall, again.state)
        val ended = p.decide(FocusEvent.CALL_ENDED, stopped)
        assertTrue(ended.actions.isEmpty())
        assertEquals(stopped, ended.state)
    }

    @Test
    fun dialerFocusLossDuringCallIsIgnored() {
        val p = policy(FocusBehavior.PAUSE)
        val (actions, state) = p.run(playing, FocusEvent.CALL_STARTED, FocusEvent.LOSS_TRANSIENT)
        assertEquals(listOf(FocusAction.Pause(FocusReason.CALL)), actions)
        assertEquals(PausedFor.CALL, state.pausedFor)
    }

    @Test
    fun gainDuringCallDoesNotResume() {
        val p = policy(FocusBehavior.PAUSE)
        val (actions, state) = p.run(
            playing,
            FocusEvent.LOSS_TRANSIENT,
            FocusEvent.CALL_STARTED,
            FocusEvent.GAIN,
        )
        assertEquals(listOf(FocusAction.Pause(FocusReason.FOCUS_LOSS_TRANSIENT)), actions)
        assertTrue(state.inCall)
        assertEquals(PausedFor.FOCUS, state.pausedFor)
        // After the call, the call itself did not pause us, so no resume from CALL_ENDED...
        val after = p.decide(FocusEvent.CALL_ENDED, state)
        assertTrue(after.actions.isEmpty())
        // ...but the next GAIN resumes.
        assertEquals(FocusAction.Resume(FocusReason.FOCUS_GAIN), p.decide(FocusEvent.GAIN, after.state).action)
    }

    @Test
    fun userPlayingDuringCallCancelsAutoResume() {
        val (actions, state) = policy().run(
            playing,
            FocusEvent.CALL_STARTED,
            FocusEvent.PLAYBACK_STARTED,
            FocusEvent.PLAYBACK_STOPPED,
            FocusEvent.CALL_ENDED,
        )
        assertEquals(listOf(FocusAction.Pause(FocusReason.CALL)), actions)
        assertFalse(state.isPlaying)
        assertNull(state.pausedFor)
    }

    @Test
    fun playerReportingPausedKeepsCallResume() {
        val (actions, _) = policy().run(
            playing,
            FocusEvent.CALL_STARTED,
            FocusEvent.PLAYBACK_STOPPED, // the player confirms our pause
            FocusEvent.CALL_ENDED,
        )
        assertEquals(FocusAction.Resume(FocusReason.CALL_ENDED), actions.last())
    }

    // --- noisy ------------------------------------------------------------------------------------------------

    @Test
    fun noisyPausesWhenPlaying() {
        val d = policy().decide(FocusEvent.BECOMING_NOISY, playing)
        assertEquals(FocusAction.Noisy(), d.action)
        assertFalse(d.state.isPlaying)
    }

    @Test
    fun noisyWhenStoppedCancelsPendingResume() {
        val (actions, state) = policy().run(
            playing,
            FocusEvent.CALL_STARTED,
            FocusEvent.BECOMING_NOISY,
            FocusEvent.CALL_ENDED,
        )
        assertEquals(listOf(FocusAction.Pause(FocusReason.CALL)), actions)
        assertNull(state.pausedFor)
    }

    // --- abandon / spec convenience ---------------------------------------------------------------------------

    @Test
    fun abandonUnducksAndClearsPending() {
        val p = policy()
        val d = p.abandon(FocusState(isPlaying = false, ducked = true, pausedFor = PausedFor.FOCUS))
        assertEquals(listOf(FocusAction.Unduck(FocusReason.FOCUS_GAIN)), d.actions)
        assertEquals(FocusState(), d.state)
        assertTrue(p.abandon(FocusState()).actions.isEmpty())
    }

    @Test
    fun convenienceOverload() {
        val p = policy(FocusBehavior.PAUSE)
        assertEquals(
            FocusAction.Pause(FocusReason.FOCUS_LOSS_TRANSIENT),
            p.decide(FocusEvent.LOSS_TRANSIENT, inCall = false, wasPlaying = true).action,
        )
        assertNull(p.decide(FocusEvent.LOSS_TRANSIENT, inCall = true, wasPlaying = true).action)
        assertNull(p.decide(FocusEvent.LOSS_TRANSIENT, inCall = false, wasPlaying = false).action)
    }
}
