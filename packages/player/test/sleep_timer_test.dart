import 'package:fake_async/fake_async.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_player/oxwald_player.dart';
import 'package:test/test.dart';

/// Clock that follows fake_async's elapsed time.
class _AsyncClock extends Clock {
  _AsyncClock(this.async);
  final FakeAsync async;
  final _base = DateTime.utc(2026, 1, 1, 23);
  @override
  DateTime now() => _base.add(async.elapsed);
}

class _Harness {
  _Harness(FakeAsync async, {Duration fade = SleepTimerLimits.defaultFade})
    : timer = SleepTimerController(clock: _AsyncClock(async), fadeDuration: fade) {
    timer.commands.listen(commands.add);
    timer.states.listen(states.add);
  }

  final SleepTimerController timer;
  final commands = <SleepTimerCommand>[];
  final states = <SleepTimerState>[];

  List<double> get volumes => [
    for (final c in commands)
      if (c is SleepSetVolume) c.volume,
  ];
  int get pauses => commands.whereType<SleepPause>().length;
}

const _s = Duration(seconds: 1);

void main() {
  group('limits & validation', () {
    test('presets and limits', () {
      expect(SleepTimerLimits.presetMinutes, [5, 15, 30, 45, 60, 90]);
      expect(SleepTimerLimits.maxDuration, const Duration(minutes: 180));
      expect(SleepTimerLimits.shakeExtension, const Duration(minutes: 10));
    });

    test('rejects out-of-range values', () {
      final t = SleepTimerController();
      expect(() => t.start(const SleepAfterDuration(Duration.zero)), throwsArgumentError);
      expect(() => t.start(const SleepAfterDuration(Duration(minutes: 181))), throwsArgumentError);
      expect(() => t.start(const SleepAfterTracks(0)), throwsRangeError);
      expect(() => t.start(const SleepAfterTracks(21)), throwsRangeError);
      expect(t.active, isFalse);
      t.start(const SleepAfterDuration(Duration(minutes: 180)));
      t.cancel();
      t.start(const SleepAfterTracks(20));
      expect(t.state.tracksRemaining, 20);
      t.dispose();
    });

    test('mode equality and toString', () {
      expect(const SleepAfterDuration(_s), const SleepAfterDuration(_s));
      expect(const SleepAfterDuration(_s).hashCode, const SleepAfterDuration(_s).hashCode);
      expect(const SleepAfterTracks(3), const SleepAfterTracks(3));
      expect(const SleepAfterTracks(3).hashCode, const SleepAfterTracks(3).hashCode);
      expect(const SleepAtEndOfTrack(), const SleepAtEndOfTrack());
      expect(const SleepAtEndOfTrack().hashCode, const SleepAtEndOfTrack().hashCode);
      expect(const SleepPause(), const SleepPause());
      expect(const SleepPause().hashCode, const SleepPause().hashCode);
      expect(const SleepPause().reason, EndReason.timer);
      expect(const SleepSetVolume(0.5), const SleepSetVolume(0.5));
      expect(const SleepSetVolume(0.5).hashCode, const SleepSetVolume(0.5).hashCode);
      expect(const SleepSetVolume(0.5).toString(), contains('0.5'));
      expect(const SleepPause().toString(), 'SleepPause');
      expect(SleepTimerState.idle.toString(), contains('SleepTimerState'));
      expect(SleepTimerState.idle.hashCode, const SleepTimerState().hashCode);
      expect(SleepTimerState.idle.active, isFalse);
      expect(SleepTimerState.idle.fading, isFalse);
    });
  });

  group('after N minutes', () {
    test('counts down, fades over the last 30 s and pauses then restores volume', () {
      fakeAsync((async) {
        final h = _Harness(async);
        h.timer.startMinutes(5);
        expect(h.timer.state.remaining, const Duration(minutes: 5));
        expect(h.timer.state.mode, const SleepAfterDuration(Duration(minutes: 5)));
        expect(h.timer.state.tracksRemaining, isNull);
        async.elapse(const Duration(minutes: 4));
        expect(h.timer.state.remaining, const Duration(minutes: 1));
        expect(h.volumes, isEmpty);
        async.elapse(const Duration(seconds: 45));
        expect(h.timer.volume, 0.5);
        expect(h.timer.state.fading, isTrue);
        async.elapse(const Duration(seconds: 14));
        expect(h.timer.volume, closeTo(1 / 30, 0.001));
        expect(h.pauses, 0);
        async.elapse(_s);
        expect(h.pauses, 1);
        expect(h.commands.last, const SleepSetVolume(1.0));
        expect(h.commands[h.commands.length - 2], const SleepPause());
        expect(h.timer.state, SleepTimerState.idle);
        expect(h.timer.active, isFalse);
        // Volume decreases monotonically during the fade.
        final fade = h.volumes.sublist(0, h.volumes.length - 1);
        for (var i = 1; i < fade.length; i++) {
          expect(fade[i], lessThan(fade[i - 1]));
        }
        async.elapse(const Duration(minutes: 10));
        expect(h.pauses, 1, reason: 'periodic tick is stopped');
      });
    });

    test('remaining is exposed as a stream with whole seconds', () {
      fakeAsync((async) {
        final h = _Harness(async);
        h.timer.start(const SleepAfterDuration(Duration(seconds: 3)));
        async.elapse(const Duration(seconds: 5));
        expect(
          [for (final s in h.states) s.remaining],
          [const Duration(seconds: 3), const Duration(seconds: 2), const Duration(seconds: 1), null],
        );
      });
    });

    test('position updates refine the fade between ticks', () {
      fakeAsync((async) {
        final h = _Harness(async);
        h.timer.start(const SleepAfterDuration(Duration(seconds: 30)));
        async.elapse(const Duration(milliseconds: 15500));
        expect(h.timer.volume, closeTo(15 / 30, 0.001));
        h.timer.updatePosition(const Duration(seconds: 3), const Duration(minutes: 3));
        expect(h.timer.volume, closeTo(14.5 / 30, 0.001));
      });
    });

    test('shake extends the timer and lifts the fade', () {
      fakeAsync((async) {
        final h = _Harness(async);
        h.timer.startMinutes(15);
        async.elapse(const Duration(minutes: 14, seconds: 45));
        expect(h.timer.volume, 0.5);
        expect(h.timer.extend(), isTrue);
        expect(h.timer.volume, 1.0);
        expect(h.timer.state.remaining, const Duration(minutes: 10, seconds: 15));
        async.elapse(const Duration(minutes: 10, seconds: 14));
        expect(h.pauses, 0);
        async.elapse(_s);
        expect(h.pauses, 1);
      });
    });

    test('extend is a no-op when idle or for non-positive values', () {
      final t = SleepTimerController();
      expect(t.extend(), isFalse);
      t.startMinutes(5);
      expect(t.extend(Duration.zero), isFalse);
      t.cancel();
      t.dispose();
    });

    test('cancel restores the volume', () {
      fakeAsync((async) {
        final h = _Harness(async);
        h.timer.start(const SleepAfterDuration(Duration(seconds: 20)));
        expect(h.timer.volume, closeTo(20 / 30, 0.001));
        h.timer.cancel();
        expect(h.timer.volume, 1.0);
        expect(h.commands.last, const SleepSetVolume(1.0));
        expect(h.timer.state, SleepTimerState.idle);
        h.timer.cancel();
        async.elapse(const Duration(minutes: 1));
        expect(h.pauses, 0);
      });
    });

    test('restart replaces the running timer', () {
      fakeAsync((async) {
        final h = _Harness(async);
        h.timer.startMinutes(5);
        async.elapse(const Duration(minutes: 1));
        h.timer.startMinutes(30);
        async.elapse(const Duration(minutes: 10));
        expect(h.pauses, 0);
        expect(h.timer.state.remaining, const Duration(minutes: 20));
      });
    });

    test('fade can be disabled', () {
      fakeAsync((async) {
        final h = _Harness(async, fade: Duration.zero);
        h.timer.start(const SleepAfterDuration(Duration(seconds: 10)));
        async.elapse(const Duration(seconds: 9));
        expect(h.volumes, isEmpty);
        async.elapse(_s);
        expect(h.commands, [const SleepPause(), const SleepSetVolume(1.0)]);
      });
    });

    test('track completions do not affect a duration timer', () {
      fakeAsync((async) {
        final h = _Harness(async);
        h.timer.startMinutes(5);
        h.timer.trackCompleted();
        expect(h.timer.active, isTrue);
        expect(h.timer.state.tracksRemaining, isNull);
      });
    });
  });

  group('after N tracks', () {
    void playTrack(_Harness h, FakeAsync async, {int seconds = 180, bool complete = true}) {
      final d = Duration(seconds: seconds);
      for (var p = 0; p <= seconds; p++) {
        h.timer.updatePosition(Duration(seconds: p), d);
        async.elapse(_s);
      }
      if (complete) h.timer.trackCompleted();
    }

    test("timer '3 tracks' stops after the third with fade", () {
      fakeAsync((async) {
        final h = _Harness(async);
        h.timer.start(const SleepAfterTracks(3));
        expect(h.timer.state.tracksRemaining, 3);
        expect(h.timer.state.remaining, isNull);

        playTrack(h, async);
        expect(h.timer.state.tracksRemaining, 2);
        expect(h.volumes, isEmpty, reason: 'no fade on non-final tracks');

        playTrack(h, async);
        expect(h.timer.state.tracksRemaining, 1);
        expect(h.volumes, isEmpty);
        expect(h.pauses, 0);

        // Third track: fade over its last 30 s.
        final d = const Duration(minutes: 3);
        h.timer.updatePosition(const Duration(minutes: 1), d);
        expect(h.timer.state.remaining, const Duration(minutes: 2));
        expect(h.timer.volume, 1.0);
        h.timer.updatePosition(const Duration(seconds: 165), d);
        expect(h.timer.volume, 0.5);
        h.timer.updatePosition(const Duration(seconds: 180), d);
        expect(h.timer.volume, 0.0);
        expect(h.pauses, 0, reason: 'stop only on completion');
        h.timer.trackCompleted();

        expect(h.pauses, 1);
        expect(h.commands.sublist(h.commands.length - 2), [const SleepPause(), const SleepSetVolume(1.0)]);
        expect(h.volumes.first, lessThan(1.0));
        expect(h.timer.state, SleepTimerState.idle);
        expect(h.states.map((s) => s.tracksRemaining).toSet(), containsAll(<int?>[3, 2, 1, null]));
      });
    });

    test('fade is speed-aware and never longer than the track', () {
      fakeAsync((async) {
        final h = _Harness(async);
        h.timer.start(const SleepAtEndOfTrack());
        expect(h.timer.state.tracksRemaining, 1);
        // 2x speed: 30 s of media left = 15 s real left → half of the 30 s fade.
        h.timer.updatePosition(const Duration(seconds: 150), const Duration(minutes: 3), speed: 2);
        expect(h.timer.state.remaining, const Duration(seconds: 15));
        expect(h.timer.volume, 0.5);
        // Invalid speed falls back to 1.
        h.timer.updatePosition(const Duration(seconds: 150), const Duration(minutes: 3), speed: 0);
        expect(h.timer.volume, 1.0);
        // 10 s track: fade over 10 s, starting at full volume.
        h.timer.updatePosition(Duration.zero, const Duration(seconds: 10));
        expect(h.timer.volume, 1.0);
        h.timer.updatePosition(const Duration(seconds: 5), const Duration(seconds: 10));
        expect(h.timer.volume, 0.5);
        // Unknown duration: no fade.
        h.timer.updatePosition(const Duration(seconds: 5), Duration.zero);
        expect(h.timer.volume, 1.0);
        expect(h.timer.state.remaining, isNull);
        h.timer.trackCompleted();
        expect(h.pauses, 1);
      });
    });

    test('position past the end clamps remaining at zero', () {
      final t = SleepTimerController();
      t.start(const SleepAtEndOfTrack());
      t.updatePosition(const Duration(seconds: 200), const Duration(seconds: 180));
      expect(t.state.remaining, Duration.zero);
      expect(t.volume, 0);
      t.dispose();
    });

    test('zero-length track does not fade', () {
      final t = SleepTimerController();
      t.start(const SleepAtEndOfTrack());
      t.updatePosition(Duration.zero, const Duration(microseconds: 1), speed: 3);
      expect(t.volume, 1.0);
      t.dispose();
    });

    test('shake in a track mode adds time after the last track', () {
      fakeAsync((async) {
        final h = _Harness(async);
        h.timer.start(const SleepAfterTracks(1));
        h.timer.updatePosition(const Duration(seconds: 170), const Duration(minutes: 3));
        expect(h.timer.volume, closeTo(10 / 30, 0.001));
        expect(h.timer.extend(const Duration(minutes: 1)), isTrue);
        expect(h.timer.volume, 1.0);
        expect(h.timer.state.remaining, const Duration(seconds: 70));
        h.timer.trackCompleted();
        expect(h.pauses, 0);
        expect(h.timer.state.mode, const SleepAfterTracks(1));
        expect(h.timer.state.tracksRemaining, isNull);
        expect(h.timer.state.remaining, const Duration(minutes: 1));
        async.elapse(const Duration(seconds: 45));
        expect(h.timer.volume, 0.5);
        async.elapse(const Duration(seconds: 15));
        expect(h.pauses, 1);
        expect(h.timer.volume, 1.0);
      });
    });

    test('manual skips do not consume the count; position resets lift the fade', () {
      fakeAsync((async) {
        final h = _Harness(async);
        h.timer.start(const SleepAtEndOfTrack());
        h.timer.updatePosition(const Duration(seconds: 170), const Duration(minutes: 3));
        expect(h.timer.volume, lessThan(1));
        // User pressed "next": the engine reports the new track's position.
        h.timer.updatePosition(Duration.zero, const Duration(minutes: 4));
        expect(h.timer.volume, 1.0);
        expect(h.timer.state.tracksRemaining, 1);
      });
    });

    test('inputs while idle are ignored', () {
      final h = fakeAsync((async) {
        final h = _Harness(async);
        h.timer.updatePosition(const Duration(seconds: 170), const Duration(minutes: 3));
        h.timer.trackCompleted();
        return h;
      });
      expect(h.commands, isEmpty);
      expect(h.states, isEmpty);
    });
  });
}
