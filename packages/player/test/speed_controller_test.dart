import 'package:oxwald_player/oxwald_player.dart';
import 'package:test/test.dart';

class _MemStore implements SpeedStore {
  double? music;
  final books = <int, double>{};
  bool? pitch;
  int reads = 0;

  @override
  Future<double?> musicSpeed() async {
    reads++;
    return music;
  }

  @override
  Future<void> setMusicSpeed(double speed) async => music = speed;

  @override
  Future<double?> bookSpeed(int bookId) async {
    reads++;
    return books[bookId];
  }

  @override
  Future<void> setBookSpeed(int bookId, double speed) async => books[bookId] = speed;

  @override
  Future<bool?> keepPitch() async {
    reads++;
    return pitch;
  }

  @override
  Future<void> setKeepPitch(bool value) async => pitch = value;
}

void main() {
  group('PlaybackSpeed', () {
    test('constants', () {
      expect(PlaybackSpeed.min, 0.25);
      expect(PlaybackSpeed.max, 3.0);
      expect(PlaybackSpeed.step, 0.05);
      expect(PlaybackSpeed.presets, [0.75, 1.0, 1.25, 1.5, 1.75, 2.0]);
    });

    test('normalize clamps and rounds to the step', () {
      expect(PlaybackSpeed.normalize(0.1), 0.25);
      expect(PlaybackSpeed.normalize(5), 3.0);
      expect(PlaybackSpeed.normalize(1.1234), 1.1);
      expect(PlaybackSpeed.normalize(1.13), 1.15);
      expect(PlaybackSpeed.normalize(double.nan), 1.0);
      expect(PlaybackSpeed.normalize(double.infinity), 1.0);
      for (final p in PlaybackSpeed.presets) {
        expect(PlaybackSpeed.normalize(p), p);
      }
    });

    test('repeated +/− does not drift', () {
      var s = 1.0;
      for (var i = 0; i < 3; i++) {
        s = PlaybackSpeed.increment(s);
      }
      expect(s, 1.15);
      expect(s.toString(), '1.15');
      s = PlaybackSpeed.min;
      final seen = <double>[];
      while (PlaybackSpeed.canIncrement(s)) {
        s = PlaybackSpeed.increment(s);
        seen.add(s);
      }
      expect(seen.length, 55);
      expect(s, 3.0);
      for (final v in seen) {
        expect(v.toString().length, lessThanOrEqualTo(4), reason: '$v');
      }
      expect(PlaybackSpeed.increment(3.0), 3.0);
      expect(PlaybackSpeed.canIncrement(3.0), isFalse);
      while (PlaybackSpeed.canDecrement(s)) {
        s = PlaybackSpeed.decrement(s);
      }
      expect(s, 0.25);
      expect(PlaybackSpeed.decrement(0.25), 0.25);
      expect(PlaybackSpeed.canDecrement(0.3), isTrue);
    });
  });

  group('SpeedTarget', () {
    test('equality', () {
      expect(const SpeedTarget.music(), const SpeedTarget.music());
      expect(const SpeedTarget.book(1), const SpeedTarget.book(1));
      expect(const SpeedTarget.book(1), isNot(const SpeedTarget.book(2)));
      expect(const SpeedTarget.book(1).hashCode, const SpeedTarget.book(1).hashCode);
      expect(const SpeedTarget.music().isBook, isFalse);
      expect(const SpeedTarget.book(7).isBook, isTrue);
      expect(const SpeedTarget.music().toString(), 'SpeedTarget.music()');
      expect(const SpeedTarget.book(7).toString(), 'SpeedTarget.book(7)');
    });
  });

  group('SpeedController', () {
    late _MemStore store;
    late SpeedController c;
    setUp(() {
      store = _MemStore();
      c = SpeedController(store);
    });
    tearDown(() => c.dispose());

    test('defaults: music 1.0, book 1.0, keepPitch true', () async {
      expect(await c.effectiveSpeedFor(const SpeedTarget.music()), 1.0);
      expect(await c.effectiveSpeedFor(const SpeedTarget.book(1)), 1.0);
      expect(await c.keepPitch(), isTrue);
    });

    test('music speed is global; books are per book and do not inherit it', () async {
      final changes = <SpeedChange>[];
      c.changes.listen(changes.add);
      expect(await c.setSpeed(const SpeedTarget.music(), 1.5), 1.5);
      expect(await c.setSpeed(const SpeedTarget.book(1), 1.234), 1.25);
      expect(await c.effectiveSpeedFor(const SpeedTarget.music()), 1.5);
      expect(await c.effectiveSpeedFor(const SpeedTarget.book(1)), 1.25);
      expect(await c.effectiveSpeedFor(const SpeedTarget.book(2)), 1.0);
      expect(store.music, 1.5);
      expect(store.books, {1: 1.25});
      expect(changes.map((e) => (e.target, e.speed)), [
        (const SpeedTarget.music(), 1.5),
        (const SpeedTarget.book(1), 1.25),
      ]);
    });

    test('reads stored values, normalizes them and caches', () async {
      store
        ..music = 9
        ..books[3] = 1.77
        ..pitch = false;
      expect(await c.effectiveSpeedFor(const SpeedTarget.music()), 3.0);
      expect(await c.effectiveSpeedFor(const SpeedTarget.book(3)), 1.75);
      expect(await c.keepPitch(), isFalse);
      final reads = store.reads;
      await c.effectiveSpeedFor(const SpeedTarget.music());
      await c.effectiveSpeedFor(const SpeedTarget.book(3));
      await c.keepPitch();
      expect(store.reads, reads);
      store.music = 2;
      c.invalidate();
      expect(await c.effectiveSpeedFor(const SpeedTarget.music()), 2.0);
    });

    test('+/− buttons', () async {
      expect(await c.increment(const SpeedTarget.book(4)), 1.05);
      expect(await c.increment(const SpeedTarget.book(4)), 1.1);
      expect(await c.decrement(const SpeedTarget.music()), 0.95);
      expect(store.books[4], 1.1);
      expect(store.music, 0.95);
    });

    test('keepPitch toggle', () async {
      final events = <bool>[];
      c.keepPitchChanges.listen(events.add);
      await c.setKeepPitch(false);
      expect(await c.keepPitch(), isFalse);
      expect(store.pitch, isFalse);
      expect(events, [false]);
    });
  });
}
