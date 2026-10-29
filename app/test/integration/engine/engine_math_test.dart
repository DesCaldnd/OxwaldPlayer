import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/integration/engine/engine_math.dart';

void main() {
  test('clampCrossfade', () {
    expect(EngineMath.clampCrossfade(const Duration(seconds: -1)), Duration.zero);
    expect(EngineMath.clampCrossfade(const Duration(seconds: 5)), const Duration(seconds: 5));
    expect(EngineMath.clampCrossfade(const Duration(seconds: 13)), EngineMath.maxCrossfade);
  });

  test('gainToLinear', () {
    expect(EngineMath.gainToLinear(0), 1.0);
    expect(EngineMath.gainToLinear(-6), closeTo(0.5012, 1e-4));
    expect(EngineMath.gainToLinear(-20), closeTo(0.1, 1e-9));
    expect(EngineMath.gainToLinear(6), closeTo(1.9953, 1e-4));
  });

  test('outputVolume combines and clamps', () {
    expect(EngineMath.outputVolume(volume: 1), 1.0);
    expect(EngineMath.outputVolume(volume: 0.5, gainDb: -20), closeTo(0.05, 1e-9));
    expect(EngineMath.outputVolume(volume: 0.4, gainDb: 6), closeTo(0.4 * 1.9953, 1e-3));
    expect(EngineMath.outputVolume(volume: 0.8, gainDb: 12), 1.0);
    expect(EngineMath.outputVolume(volume: 1, fade: 0.25), 0.25);
    expect(EngineMath.outputVolume(volume: -1), 0.0);
    expect(EngineMath.outputVolume(volume: 1, fade: 2), 1.0);
  });

  test('equal-power curves', () {
    expect(EngineMath.fadeIn(0), 0.0);
    expect(EngineMath.fadeIn(1), closeTo(1.0, 1e-12));
    expect(EngineMath.fadeOut(0), 1.0);
    expect(EngineMath.fadeOut(1), closeTo(0.0, 1e-12));
    for (final t in [0.1, 0.3, 0.5, 0.9]) {
      final a = EngineMath.fadeIn(t);
      final b = EngineMath.fadeOut(t);
      expect(a * a + b * b, closeTo(1.0, 1e-12));
    }
    expect(EngineMath.fadeIn(2), closeTo(1.0, 1e-12));
    expect(EngineMath.fadeOut(-1), 1.0);
  });

  test('fadeProgress', () {
    expect(EngineMath.fadeProgress(Duration.zero, const Duration(seconds: 2)), 0.0);
    expect(EngineMath.fadeProgress(const Duration(seconds: 1), const Duration(seconds: 2)), 0.5);
    expect(EngineMath.fadeProgress(const Duration(seconds: 3), const Duration(seconds: 2)), 1.0);
    expect(EngineMath.fadeProgress(const Duration(seconds: 1), Duration.zero), 1.0);
  });

  test('effectiveCrossfade is limited by both durations', () {
    const cf = Duration(seconds: 8);
    expect(EngineMath.effectiveCrossfade(cf, currentDurationMs: 200000, nextDurationMs: 200000), cf);
    expect(EngineMath.effectiveCrossfade(cf, currentDurationMs: 10000), const Duration(seconds: 5));
    expect(
      EngineMath.effectiveCrossfade(cf, currentDurationMs: 200000, nextDurationMs: 6000),
      const Duration(seconds: 3),
    );
    expect(EngineMath.effectiveCrossfade(cf, currentDurationMs: 0, nextDurationMs: 0), cf);
    expect(EngineMath.effectiveCrossfade(const Duration(seconds: 20), currentDurationMs: 0), EngineMath.maxCrossfade);
  });

  test('shouldStartCrossfade', () {
    const cf = Duration(seconds: 5);
    expect(EngineMath.shouldStartCrossfade(positionMs: 170000, durationMs: 180000, crossfade: cf), isFalse);
    expect(EngineMath.shouldStartCrossfade(positionMs: 175000, durationMs: 180000, crossfade: cf), isTrue);
    // At 2x speed 10 s of media is 5 s of real time.
    expect(EngineMath.shouldStartCrossfade(positionMs: 170000, durationMs: 180000, crossfade: cf, speed: 2), isTrue);
    expect(EngineMath.shouldStartCrossfade(positionMs: 175000, durationMs: 180000, crossfade: cf, speed: 0), isTrue);
    expect(EngineMath.shouldStartCrossfade(positionMs: 175000, durationMs: 180000, crossfade: Duration.zero), isFalse);
    expect(EngineMath.shouldStartCrossfade(positionMs: 175000, durationMs: 0, crossfade: cf), isFalse);
    expect(EngineMath.shouldStartCrossfade(positionMs: 0, durationMs: 4000, crossfade: cf), isFalse);
  });

  test('pitchFor', () {
    expect(EngineMath.pitchFor(1.5, keepPitch: true), 1.0);
    expect(EngineMath.pitchFor(1.5, keepPitch: false), 1.5);
  });
}
