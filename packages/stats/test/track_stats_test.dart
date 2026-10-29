import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_stats/oxwald_stats.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  const z = FixedOffsetTimeZone.utc;
  final clock = clockAt(utc(2026, 10, 29, 12));

  group('computeTrackStats', () {
    final events = [
      ev(1, utc(2025, 1, 12)), // before the 12-month window
      ev(1, utc(2025, 11, 1)), // first month of the window
      skip(1, utc(2026, 3, 3)),
      ev(1, utc(2026, 10, 2), reason: EndReason.next, playedMs: 60000),
      ev(1, utc(2026, 10, 28), reason: EndReason.stopped, playedMs: 10000), // not counted
      ev(2, utc(2026, 10, 28)), // other track
    ];

    test('summary, completion, monthly chart', () {
      final s = computeTrackStats(trackId: 1, events: events, clock: clock, zone: z, mood: const MoodCoordinates(1, 0));
      expect(s.trackId, 1);
      expect(s.listens, 3);
      expect(s.quickSkips, 1);
      expect(s.totalMs, 120000 * 2 + 5000 + 60000 + 10000);
      expect(s.firstListenMs, utc(2025, 1, 12));
      expect(s.lastListenMs, utc(2026, 10, 2));
      expect(s.allPlays, 5);
      expect(s.completedPlays, 2);
      expect(s.completionRate, closeTo(0.4, 1e-9));
      expect(s.mood, const MoodCoordinates(1, 0));
      expect(s.monthly, hasLength(12));
      expect(s.monthly.first.startMs, utc(2025, 11));
      expect(s.monthly.last.endMs, utc(2026, 11));
      expect(s.monthly.first.listens, 1);
      expect(s.monthly[4].listenedMs, 5000);
      expect(s.monthly[4].listens, 0);
      expect(s.monthly.last.listens, 1);
      expect(s.monthly.last.listenedMs, 70000);
      expect(s.summary, recomputeTrackStats(events)[1]);
    });

    test('never played', () {
      final s = computeTrackStats(trackId: 3, events: events, clock: clock, zone: z, months: 0);
      expect(s.listens, 0);
      expect(s.firstListenMs, isNull);
      expect(s.lastListenMs, isNull);
      expect(s.completionRate, isNull);
      expect(s.monthly, isEmpty);
      expect(s.mood, isNull);
    });

    test('similar excludes self and duplicates, keeps order', () {
      final s = computeTrackStats(
        trackId: 1,
        events: const [],
        clock: clock,
        zone: z,
        similar: [track(5), track(1), track(3), track(5)],
      );
      expect(s.similar.map((t) => t.id), [5, 3]);
    });

    test('monthly buckets in local time around DST', () {
      // 1 Nov 2026 00:30 in the midnight-DST zone does not exist; 31 Oct 23:30 (-3) = 1 Nov 02:30 UTC.
      final s = computeTrackStats(
        trackId: 1,
        events: [ev(1, utc(2026, 11, 1, 2, 30)), ev(1, utc(2026, 11, 1, 3))],
        clock: clockAt(utc(2026, 11, 15)),
        zone: midnightDst,
        months: 2,
      );
      expect(s.monthly.map((b) => b.startMs), [utc(2026, 10, 1, 3), utc(2026, 11, 1, 3)]);
      expect(s.monthly.map((b) => b.listens), [1, 1]);
    });
  });

  group('recomputeTrackStats', () {
    test('matches DB semantics', () {
      final r = recomputeTrackStats([
        skip(1, 50),
        ev(1, 300),
        ev(1, 100),
        ev(1, 400, playedMs: 1000), // not counted: does not move lastPlayed
        ev(2, 10, playedMs: 4000, durationMs: 6000), // counted: ≥ 50% of a 6 s track
        skip(3, 10),
      ]);
      expect(r.keys, unorderedEquals([1, 2, 3]));
      expect(r[1], const TrackPlayStats(plays: 2, quickSkips: 1, totalMs: 246000, firstPlayed: 100, lastPlayed: 300));
      expect(r[2], const TrackPlayStats(plays: 1, totalMs: 4000, firstPlayed: 10, lastPlayed: 10));
      expect(r[3], const TrackPlayStats(quickSkips: 1, totalMs: 5000));
      expect(r[3].hashCode, const TrackPlayStats(quickSkips: 1, totalMs: 5000).hashCode);
      expect(r[3].toString(), contains('skips: 1'));
      expect(recomputeTrackStats(const []), isEmpty);
    });

    test('incremental builder equals batch recompute in any order', () {
      final events = [for (var i = 0; i < 50; i++) ev(i % 3, 1000 - i * 7, playedMs: (i * 9973) % 200000)];
      final forward = recomputeTrackStats(events);
      final backward = recomputeTrackStats(events.reversed);
      expect(backward, forward);
    });
  });

  group('mergeEvents', () {
    test('dedupes by id, keeps order, applies filter', () {
      final a = ev(1, 1, id: 'a'), b = ev(1, 2, id: 'b'), c = ev(2, 3, id: 'c'), d = ev(9, 4, id: 'd');
      final aCopy = ev(1, 999, id: 'a');
      final r = mergeEvents([a, b, aCopy], [c, b, c, d, a], accept: (e) => e.trackId != 9);
      expect(r.merged.map((e) => e.id), ['a', 'b', 'c']);
      expect(r.merged.first.startedAt, 1);
      expect(r.added.map((e) => e.id), ['c']);
      expect(r.duplicates, 3);
      expect(r.rejected, 1);
    });

    test('merge then recompute equals stats of the union', () {
      final local = [ev(1, 10, id: 'x'), skip(1, 20, id: 'y')];
      final remote = [ev(1, 10, id: 'x'), ev(1, 5, id: 'z')];
      final r = mergeEvents(local, remote);
      expect(r.added, hasLength(1));
      expect(
        recomputeTrackStats(r.merged)[1],
        const TrackPlayStats(plays: 2, quickSkips: 1, totalMs: 245000, firstPlayed: 5, lastPlayed: 10),
      );
      final empty = mergeEvents(const [], remote);
      expect(empty.merged, hasLength(2));
      expect(empty.duplicates, 0);
    });
  });

  test('ChartBucket value semantics', () {
    const b = ChartBucket(startMs: 0, endMs: 1, listenedMs: 2, listens: 3);
    expect(b, const ChartBucket(startMs: 0, endMs: 1, listenedMs: 2, listens: 3));
    expect(b == const ChartBucket(startMs: 0, endMs: 1), isFalse);
    expect(b.hashCode, const ChartBucket(startMs: 0, endMs: 1, listenedMs: 2, listens: 3).hashCode);
    expect(b.toString(), 'ChartBucket(0, ms: 2, listens: 3)');
  });
}
