import 'dart:async';

import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_player/oxwald_player.dart';
import 'package:test/test.dart';

class _ListSink implements PlayEventSink {
  final events = <PlayEvent>[];
  Completer<void>? gate;
  Object? error;

  @override
  FutureOr<void> add(PlayEvent event) {
    events.add(event);
    final g = gate;
    if (g != null) return g.future;
    if (error != null) return Future<void>.error(error!);
  }
}

const _ctx = ListeningContext(
  dayPart: DayPart.evening,
  hour: 20,
  dayType: DayType.workday,
  season: Season.autumn,
  dayOfYear: 300,
);

void main() {
  late FakeClock clock;
  late _ListSink sink;
  late PlayTracker t;
  var n = 0;

  setUp(() {
    clock = FakeClock(DateTime.utc(2026, 10, 29, 20));
    sink = _ListSink();
    n = 0;
    t = PlayTracker(sink: sink, clock: clock, idGenerator: () => 'id${n++}');
  });

  /// Plays [seconds] of wall time with 1 s position ticks.
  void play(int seconds, {double speed = 1.0}) {
    for (var i = 0; i < seconds; i++) {
      clock.advance(const Duration(seconds: 1));
      final p = t.currentPositionMs + (1000 * speed).round();
      t.position(p);
    }
  }

  void start({int trackId = 1, int durationMs = 200000, double speed = 1.0}) =>
      t.trackStarted(trackId: trackId, durationMs: durationMs, source: PlaySource.album, speed: speed, context: _ctx);

  test('skip at 10 s does not increase play count', () {
    start();
    play(10);
    final e = t.ended(EndReason.next)!;
    expect(e.playedMs, 10000);
    expect(e.counted, isFalse);
    expect(e.quickSkip, isTrue);
    expect(e.exitPositionMs, 10000);
    expect(sink.events, [e]);
  });

  test('completed play is counted and carries metadata', () {
    final startedAt = clock.nowMs();
    start(durationMs: 60000);
    play(60);
    final e = t.ended(EndReason.completed)!;
    expect(e.id, 'id0');
    expect(e.trackId, 1);
    expect(e.startedAt, startedAt);
    expect(e.endedAt, startedAt + 60000);
    expect(e.playedMs, 60000);
    expect(e.durationMs, 60000);
    expect(e.source, PlaySource.album);
    expect(e.context, _ctx);
    expect(e.speed, 1.0);
    expect(e.exitPositionMs, isNull);
    expect(e.counted, isTrue);
    expect(e.quickSkip, isFalse);
    expect(t.isTracking, isFalse);
  });

  test('pauses are excluded', () {
    start();
    play(20);
    t.paused(positionMs: 20000);
    clock.advance(const Duration(minutes: 10));
    t.position(20000);
    t.resumed();
    play(15);
    final e = t.ended(EndReason.next)!;
    expect(e.playedMs, 35000);
    expect(e.counted, isTrue);
    expect(e.quickSkip, isFalse);
  });

  test('resume at an explicit position does not count the gap', () {
    start();
    play(5);
    t.paused();
    clock.advance(const Duration(seconds: 3));
    t.resumed(positionMs: 90000);
    play(5);
    expect(t.ended(EndReason.prev)!.playedMs, 10000);
  });

  test('seeks are excluded (reported and unreported)', () {
    start();
    play(5);
    t.seek(100000, fromMs: 5000);
    play(5);
    clock.advance(const Duration(seconds: 1));
    // Unreported jump forward: larger than wall time × speed + tolerance.
    t.position(150000);
    play(5);
    // Backwards jump without a seek event.
    clock.advance(const Duration(seconds: 1));
    t.position(1000);
    play(5);
    t.seek(50000);
    play(5);
    expect(t.ended(EndReason.selectedOther)!.playedMs, 25000);
  });

  test('playedMs counts media time at speed (documented choice)', () {
    start(speed: 2.0);
    play(15, speed: 2.0);
    final e = t.ended(EndReason.next)!;
    expect(e.playedMs, 30000);
    expect(e.speed, 2.0);
    expect(e.counted, isTrue);
    expect(e.quickSkip, isFalse);
  });

  test('speed change mid-track updates the jump allowance and event speed', () {
    start();
    play(5);
    t.speedChanged(3.0);
    t.speedChanged(0); // ignored
    play(5, speed: 3.0);
    final e = t.ended(EndReason.next)!;
    expect(e.playedMs, 20000);
    expect(e.speed, 3.0);
  });

  test('50% rule for short tracks', () {
    start(durationMs: 40000);
    play(20);
    expect(t.ended(EndReason.next)!.counted, isTrue);
    start(durationMs: 40000);
    play(19);
    expect(t.ended(EndReason.next)!.counted, isFalse);
  });

  test('repeat-one restart counts as a new play', () {
    start(durationMs: 60000);
    play(60);
    t.ended(EndReason.completed, positionMs: 60000);
    start(durationMs: 60000);
    play(60);
    t.ended(EndReason.completed);
    expect(sink.events, hasLength(2));
    expect(sink.events.map((e) => e.id).toSet(), hasLength(2));
    expect(sink.events.every((e) => e.counted && e.trackId == 1), isTrue);
  });

  test('starting a track while one is tracked closes it as selectedOther', () {
    start(trackId: 1);
    play(3);
    start(trackId: 2);
    expect(sink.events.single.endReason, EndReason.selectedOther);
    expect(sink.events.single.trackId, 1);
    expect(t.isTracking, isTrue);
  });

  test('paused start does not count until resumed', () {
    t.trackStarted(trackId: 5, durationMs: 100000, source: PlaySource.book, positionMs: 4000, playing: false);
    clock.advance(const Duration(seconds: 2));
    t.position(6000);
    expect(t.currentPlayedMs, 0);
    t.resumed();
    play(2);
    expect(t.currentPlayedMs, 2000);
  });

  test('flushOnShutdown ends with stopped and waits for the sink', () async {
    sink.gate = Completer<void>();
    start();
    play(40);
    var done = false;
    final f = t.flushOnShutdown(positionMs: 40500).then((e) {
      done = true;
      return e;
    });
    await Future<void>.delayed(Duration.zero);
    expect(done, isFalse);
    sink.gate!.complete();
    final e = await f;
    expect(e!.endReason, EndReason.stopped);
    expect(e.exitPositionMs, 40500);
    expect(e.playedMs, 40500);
    expect(e.counted, isTrue);
  });

  test('flushOnShutdown when idle returns null', () async {
    expect(await t.flushOnShutdown(), isNull);
    expect(sink.events, isEmpty);
  });

  test('sink errors surface through flushOnShutdown', () async {
    sink.error = StateError('db');
    start();
    t.ended(EndReason.next);
    await expectLater(t.flushOnShutdown(), throwsStateError);
  });

  test('inputs while idle are ignored', () {
    t
      ..position(1000)
      ..paused(positionMs: 1)
      ..resumed(positionMs: 1)
      ..seek(5)
      ..speedChanged(2);
    expect(t.ended(EndReason.next), isNull);
    expect(t.currentPlayedMs, 0);
    expect(sink.events, isEmpty);
  });

  test('default id generator produces uuids', () {
    final tracker = PlayTracker(sink: sink);
    tracker.trackStarted(trackId: 1, durationMs: 1000, source: PlaySource.library);
    final e = tracker.ended(EndReason.next)!;
    expect(e.id, matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
  });
}
