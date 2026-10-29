import 'dart:math';

import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_stats/oxwald_stats.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  test('100k events: all periods + track stats + recompute + merge < 1 s', () {
    final rnd = Random(42);
    final now = utc(2026, 10, 29, 12);
    const nTracks = 8000;
    final tracks = [
      for (var i = 0; i < nTracks; i++)
        track(
          i,
          artist: 'Artist ${i % 400}',
          album: 'Album ${i % 1200}',
          path: '/music/f${i % 300}/t$i.mp3',
          kind: i % 50 == 0 ? TrackKind.book : TrackKind.music,
          hidden: i % 97 == 0,
          addedAt: i,
        ),
    ];
    final events = [
      for (var i = 0; i < 100000; i++)
        ev(
          rnd.nextInt(nTracks),
          now - rnd.nextInt(3 * 365) * day - rnd.nextInt(day),
          playedMs: rnd.nextInt(300000),
          reason: EndReason.values[rnd.nextInt(EndReason.values.length)],
          id: 'p$i',
        ),
    ];
    final moods = {for (var i = 0; i < nTracks; i += 3) i: MoodCoordinates(rnd.nextDouble(), rnd.nextDouble())};
    final clock = clockAt(now);

    final sw = Stopwatch()..start();
    final lib = StatsLibrary(tracks: tracks);
    var listens = 0;
    for (final p in StatsPeriod.values) {
      final s = computeUserStats(events: events, library: lib, period: p, clock: clock, zone: berlin2026, moods: moods);
      listens += s.listens;
      expect(s.topTracks, isNotEmpty);
    }
    final ts = computeTrackStats(trackId: 7, events: events, clock: clock, zone: berlin2026);
    final recomputed = recomputeTrackStats(events);
    final merged = mergeEvents(events, events.sublist(50000));
    sw.stop();

    expect(listens, greaterThan(0));
    expect(recomputed[7], ts.summary);
    expect(merged.duplicates, 50000);
    // Also exercise the system zone path (DateTime allocation per event).
    final sys = Stopwatch()..start();
    computeUserStats(events: events, library: lib, period: StatsPeriod.allTime, clock: clock);
    sys.stop();
    printOnFailure('fixture zone: ${sw.elapsedMilliseconds} ms, system zone all-time: ${sys.elapsedMilliseconds} ms');
    expect(sw.elapsedMilliseconds, lessThan(1000));
    expect(sys.elapsedMilliseconds, lessThan(1000));
  });
}
