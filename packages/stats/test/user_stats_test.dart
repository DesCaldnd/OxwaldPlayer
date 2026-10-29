import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_stats/oxwald_stats.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  const z = FixedOffsetTimeZone.utc;
  // Thursday 29 Oct 2026, 12:00 UTC.
  final now = utc(2026, 10, 29, 12);
  final clock = clockAt(now);

  UserStats stats(
    List<PlayEvent> events,
    StatsLibrary lib, {
    StatsPeriod period = StatsPeriod.month,
    LocalTimeZone zone = z,
    ChartGranularity? granularity,
    int shift = 0,
    Map<int, MoodCoordinates> moods = const {},
    int topN = 10,
    Clock? at,
  }) => computeUserStats(
    events: events,
    library: lib,
    period: period,
    clock: at ?? clock,
    zone: zone,
    granularity: granularity,
    shift: shift,
    moods: moods,
    topN: topN,
  );

  group('totals', () {
    final lib = StatsLibrary(
      tracks: [
        track(1),
        track(2),
        track(3, kind: TrackKind.book),
      ],
    );
    final events = [
      ev(1, utc(2026, 10, 28, 10)), // this week
      ev(1, utc(2026, 10, 26)), // Monday 00:00 → this week
      skip(2, utc(2026, 10, 25, 23, 59)), // Sunday → last week, this month
      ev(2, utc(2026, 10, 1), playedMs: 20000), // not counted (< 30 s, < 50%)
      ev(2, utc(2026, 9, 30, 23, 59)), // September
      ev(3, utc(2026, 10, 27), playedMs: 3 * h), // book
      ev(99, utc(2026, 10, 27)), // unknown track → ignored
    ];

    test('week', () {
      final s = stats(events, lib, period: StatsPeriod.week);
      expect(s.range, PeriodRange(utc(2026, 10, 26), utc(2026, 11, 2)));
      expect(s.listens, 2);
      expect(s.uniqueTracks, 1);
      expect(s.quickSkips, 0);
      expect(s.musicListenedMs, 240000);
      expect(s.totalListenedMs, 240000 + 3 * h);
      expect(s.audiobooks.listenedMs, 3 * h);
      expect(s.audiobooks.hours, 3);
    });

    test('month', () {
      final s = stats(events, lib);
      expect(s.listens, 2);
      expect(s.uniqueTracks, 1);
      expect(s.quickSkips, 1);
      expect(s.musicListenedMs, 240000 + 5000 + 20000);
    });

    test('all time and previous month', () {
      final all = stats(events, lib, period: StatsPeriod.allTime);
      expect(all.listens, 3);
      expect(all.uniqueTracks, 2);
      final sep = stats(events, lib, shift: -1);
      expect(sep.listens, 1);
      expect(sep.totalListenedMs, 120000);
    });

    test('accepts any iterable', () {
      final s = computeUserStats(
        events: events.where((_) => true),
        library: lib,
        period: StatsPeriod.week,
        clock: clock,
        zone: z,
      );
      expect(s.listens, 2);
    });
  });

  group('chart', () {
    final lib = StatsLibrary(tracks: [track(1)]);
    final events = [
      ev(1, utc(2026, 10, 1)),
      ev(1, utc(2026, 10, 1, 23, 59)),
      skip(1, utc(2026, 10, 29, 11)),
      ev(1, utc(2026, 3, 5)),
      ev(1, utc(2025, 11, 30)),
    ];

    test('month by day: 1st through today', () {
      final s = stats(events, lib);
      expect(s.granularity, ChartGranularity.day);
      expect(s.chart, hasLength(29));
      expect(
        s.chart.first,
        ChartBucket(startMs: utc(2026, 10), endMs: utc(2026, 10, 2), listenedMs: 240000, listens: 2),
      );
      expect(s.chart.last.startMs, utc(2026, 10, 29));
      expect(s.chart.last.listenedMs, 5000);
      expect(s.chart.last.listens, 0);
      expect(s.chart.fold<int>(0, (a, b) => a + b.listenedMs), s.totalListenedMs);
    });

    test('year by month; granularity override', () {
      final s = stats(events, lib, period: StatsPeriod.year);
      expect(s.chart.map((b) => b.startMs), [for (var m = 1; m <= 10; m++) utc(2026, m)]);
      expect(s.chart[2].listens, 1);
      expect(s.chart[9].listens, 2);
      final d = stats(events, lib, period: StatsPeriod.year, granularity: ChartGranularity.day);
      expect(d.chart, hasLength(302)); // 1 Jan .. 29 Oct
      final m = stats(events, lib, granularity: ChartGranularity.month);
      expect(m.chart, hasLength(1));
    });

    test('all time starts at the first event month; empty without events', () {
      final s = stats(events, lib, period: StatsPeriod.allTime);
      expect(s.chart.first.startMs, utc(2025, 11));
      expect(s.chart, hasLength(12));
      expect(s.chart.first.listens, 1);
      expect(stats(const [], lib, period: StatsPeriod.allTime).chart, isEmpty);
      // Unknown-track events do not open the chart.
      expect(stats([ev(7, utc(2020))], lib, period: StatsPeriod.allTime).chart, isEmpty);
    });

    test('past period covers it fully; future period is empty', () {
      expect(stats(events, lib, shift: -1).chart, hasLength(30));
      expect(stats(events, lib, period: StatsPeriod.week, shift: -1).chart, hasLength(7));
      expect(stats(events, lib, shift: 1).chart, isEmpty);
    });

    test('events after now inside the period count in totals but not in the chart', () {
      final s = stats([ev(1, utc(2026, 10, 30))], lib);
      expect(s.listens, 1);
      expect(s.chart.every((b) => b.listenedMs == 0), isTrue);
    });

    test('DST: buckets follow local days', () {
      final at = clockAt(utc(2026, 10, 31, 12));
      // 25 Oct 00:30 local CEST = 24 Oct 22:30 UTC; 26 Oct 00:30 CET = 25 Oct 23:30 UTC.
      final s = stats(
        [ev(1, utc(2026, 10, 24, 22, 30)), ev(1, utc(2026, 10, 25, 23, 30)), ev(1, utc(2026, 10, 25, 22, 59))],
        lib,
        period: StatsPeriod.week,
        zone: berlin2026,
        at: at,
      );
      // Week of Mon 26 Oct local starts 25 Oct 23:00 UTC.
      expect(s.range.startMs, utc(2026, 10, 25, 23));
      expect(s.listens, 1);
      final w = stats(
        [ev(1, utc(2026, 10, 24, 22, 30)), ev(1, utc(2026, 10, 25, 22, 59))],
        lib,
        period: StatsPeriod.week,
        zone: berlin2026,
        at: at,
        shift: -1,
      );
      expect(w.chart, hasLength(7));
      expect(w.chart[6].endMs - w.chart[6].startMs, 25 * h); // Sunday 25 Oct
      expect(w.chart[6].listens, 2);
      expect(w.chart[5].listens, 0);
    });
  });

  group('tops', () {
    final lib = StatsLibrary(
      tracks: [
        track(1, artist: 'Solo', album: 'One', path: '/m/a/1.mp3'),
        track(2, artist: 'Guest', albumArtist: 'Solo', album: 'One', path: '/m/a/2.mp3'),
        track(3, artist: 'Band', album: '', path: '/m/b/3.mp3'),
        track(4, artist: '', album: 'Loose', path: '/m/b/4.mp3'),
        track(5, artist: 'Band', album: 'Two', path: '/m/c/5.mp3'),
        track(6, artist: 'Zed', path: '/6.mp3'),
      ],
    );
    final t = utc(2026, 10, 20);
    final events = [
      ev(1, t), ev(1, t + 1), // 2 listens 240 s
      ev(2, t), ev(2, t + 1, playedMs: 150000), // 2 listens 270 s → beats track 1 on time
      ev(3, t), ev(3, t + 1), ev(3, t + 2, playedMs: 10000), // 2 listens, 250 s
      ev(4, t), // 1 listen
      ev(5, t, playedMs: 10000), // no counted listen → not ranked
      ev(6, t), ev(6, t + 1), // ties with track 1 exactly → id order
    ];

    test('tracks: listens, then time, then id', () {
      final s = stats(events, lib);
      expect(s.topTracks.map((e) => e.key.id), [2, 3, 1, 6, 4]);
      expect(s.topTracks.first.listens, 2);
      expect(s.topTracks.first.listenedMs, 270000);
      expect(s.topTracks.first.trackCount, 1);
      expect(stats(events, lib, topN: 2).topTracks, hasLength(2));
    });

    test('artists use album artist, skip empty names', () {
      final s = stats(events, lib);
      expect(s.topArtists.map((e) => e.key), ['Solo', 'Band', 'Zed']);
      expect(s.topArtists.first.listens, 4);
      expect(s.topArtists.first.trackCount, 2);
      expect(s.topArtists[1].listenedMs, 250000); // track 5 has no counted listen
    });

    test('albums skip empty album names, key on artist+album', () {
      final s = stats(events, lib);
      expect(s.topAlbums.map((e) => e.key), [const AlbumKey('Solo', 'One'), const AlbumKey('', 'Loose')]);
      expect(s.topAlbums.first.toString(), contains('Solo — One'));
    });

    test('folders by directory', () {
      final s = stats(events, lib);
      expect(s.topFolders.map((e) => e.key), ['/m/a', '/m/b', '/']);
      expect(s.topFolders[1].listens, 3);
    });

    test('AlbumKey ordering breaks ties on album then artist', () {
      expect(const AlbumKey('b', 'x').compareTo(const AlbumKey('a', 'x')), greaterThan(0));
      expect(const AlbumKey('z', 'a').compareTo(const AlbumKey('a', 'b')), lessThan(0));
      final s = stats(
        [ev(1, t), ev(5, t)],
        StatsLibrary(
          tracks: [
            track(1, artist: 'B', album: 'X'),
            track(5, artist: 'A', album: 'X'),
          ],
        ),
      );
      expect(s.topAlbums.map((e) => e.key.artist), ['A', 'B']);
      expect(s.topArtists.map((e) => e.key), ['A', 'B']);
    });

    test('RankedEntry toString', () {
      expect(const RankedEntry(key: 'k', listens: 1, listenedMs: 2).toString(), 'RankedEntry(k, 1, 2 ms)');
    });
  });

  group('mood map', () {
    test('size = listening time, music only, skips tracks without coordinates', () {
      final lib = StatsLibrary(
        tracks: [
          track(1),
          track(2),
          track(3),
          track(4, kind: TrackKind.book),
        ],
      );
      final t = utc(2026, 10, 20);
      final s = stats(
        [ev(1, t), ev(2, t), ev(2, t), ev(3, t), ev(4, t), skip(1, t), ev(1, utc(2026, 9, 1))],
        lib,
        moods: const {1: MoodCoordinates(0.2, 0.9), 2: MoodCoordinates(-0.5, 0.1), 4: MoodCoordinates(0, 0)},
      );
      expect(s.moodMap.map((p) => p.trackId), [2, 1]);
      expect(s.moodMap[1].listenedMs, 125000);
      expect(s.moodMap[1].valence, 0.2);
      expect(s.moodMap[1].arousal, 0.9);
      expect(s.moodMap[0].mood, const MoodCoordinates(-0.5, 0.1));
      expect(const MoodCoordinates(1, 2).hashCode, const MoodCoordinates(1, 2).hashCode);
    });

    test('ties ordered by track id; zero-time tracks dropped', () {
      final lib = StatsLibrary(tracks: [track(1), track(2), track(3)]);
      final t = utc(2026, 10, 20);
      final s = stats(
        [ev(2, t), ev(1, t), ev(3, t, playedMs: 0)],
        lib,
        moods: const {1: MoodCoordinates(0, 0), 2: MoodCoordinates(0, 0), 3: MoodCoordinates(0, 0)},
      );
      expect(s.moodMap.map((p) => p.trackId), [1, 2]);
    });
  });

  group('heatmap', () {
    test('day of week × local hour, includes books', () {
      final lib = StatsLibrary(
        tracks: [
          track(1),
          track(2, kind: TrackKind.book),
        ],
      );
      // +3: Sunday 25 Oct 22:30 UTC = Monday 01:30 local.
      final s = stats(
        [ev(1, utc(2026, 10, 25, 22, 30)), ev(2, utc(2026, 10, 28, 9), playedMs: 1000), ev(1, utc(2026, 9, 1))],
        lib,
        zone: const FixedOffsetTimeZone(Duration(hours: 3)),
      );
      expect(s.heatmap.cells, hasLength(168));
      expect(s.heatmap.at(0, 1), 120000);
      expect(s.heatmap.at(2, 12), 1000);
      expect(s.heatmap.maxMs, 120000);
      expect(s.heatmap.totalMs, s.totalListenedMs);
      expect(stats(const [], lib).heatmap.maxMs, 0);
    });
  });

  group('library share, never opened, forgotten favorites', () {
    final old = utc(2026, 1, 10);
    final lib = StatsLibrary(
      tracks: [
        track(1, addedAt: 50),
        track(2, addedAt: 10),
        track(3, addedAt: 10),
        track(4, hidden: true),
        track(5, kind: TrackKind.book),
        track(6, addedAt: 5), // only a skip → opened, not listened
        track(7), // 10 counted, old → forgotten
        track(8), // 12 counted, old → forgotten, ranks first
        track(9), // 9 counted → not enough
        track(10), // 10 counted, recent one 80 days ago
        track(11, hidden: true), // hidden favourite → excluded
        track(12), // 10 counted, last listen exactly 90 days ago → not forgotten (needs >)
        track(13), // 10 counted at an even older date → ties with 7 on listens, older first
      ],
    );
    List<PlayEvent> times(int id, int n, int at) => [for (var i = 0; i < n; i++) ev(id, at + i)];
    final events = [
      ev(1, utc(2026, 10, 20)),
      ev(4, utc(2026, 10, 20)),
      skip(6, utc(2026, 10, 20)),
      ...times(7, 10, old),
      ...times(8, 12, old),
      ...times(9, 9, old),
      ...times(10, 9, old),
      ev(10, now - 80 * day),
      ...times(11, 10, old),
      ...times(12, 9, old),
      ev(12, now - 90 * day),
      ...times(13, 10, utc(2025, 5)),
    ];

    test('share counts visible music tracks only', () {
      final s = stats(events, lib);
      // Visible music: 1,2,3,6,7,8,9,10,12,13 = 10; listened this month: 1.
      expect(s.libraryShare.total, 10);
      expect(s.libraryShare.listened, 1);
      expect(s.libraryShare.ratio, closeTo(0.1, 1e-9));
      expect(s.uniqueTracks, 2); // hidden track 4 still counts as history
      expect(const LibraryShare(listened: 0, total: 0).ratio, 0);
    });

    test('never opened: no event at all, oldest added first, ties by id', () {
      final s = stats(events, lib);
      expect(s.neverOpened.map((t) => t.id), [2, 3]);
      expect(s.neverOpenedShare.listened, 2);
      expect(s.neverOpenedShare.ratio, closeTo(0.2, 1e-9));
      // Period-independent.
      expect(stats(events, lib, period: StatsPeriod.week, shift: -10).neverOpened.map((t) => t.id), [2, 3]);
    });

    test('forgotten favorites', () {
      final s = stats(events, lib);
      expect(s.forgottenFavorites.map((f) => f.track.id), [8, 13, 7]);
      expect(s.forgottenFavorites.first.listens, 12);
      expect(s.forgottenFavorites[1].lastListenMs, utc(2025, 5) + 9);
    });

    test('thresholds are configurable', () {
      final s = computeUserStats(
        events: events,
        library: lib,
        period: StatsPeriod.month,
        clock: clock,
        zone: z,
        forgottenMinListens: 9,
        forgottenAfter: const Duration(days: 30),
      );
      expect(s.forgottenFavorites.map((f) => f.track.id), [8, 13, 7, 12, 10, 9]);
      final none = computeUserStats(
        events: events,
        library: lib,
        period: StatsPeriod.month,
        clock: clock,
        zone: z,
        forgottenMinListens: 0,
        forgottenAfter: const Duration(days: 3650),
      );
      expect(none.forgottenFavorites, isEmpty);
    });
  });

  group('audiobooks', () {
    Book book(int id, BookStatus status, int updatedAt) =>
        Book(id: id, title: 'B$id', totalMs: h, status: status, updatedAt: updatedAt);
    final lib = StatsLibrary(
      tracks: [track(1, kind: TrackKind.book)],
      books: [
        book(1, BookStatus.finished, utc(2026, 10, 3)),
        book(2, BookStatus.finished, utc(2026, 10, 20)),
        book(3, BookStatus.finished, utc(2026, 9, 3)),
        book(4, BookStatus.listening, utc(2026, 10, 3)),
        book(5, BookStatus.finished, utc(2026, 10, 20)),
      ],
    );

    test('finished in period, latest first', () {
      final s = stats([ev(1, utc(2026, 10, 2), playedMs: 2 * h)], lib);
      expect(s.audiobooks.finished.map((b) => b.id), [2, 5, 1]);
      expect(s.audiobooks.finishedCount, 3);
      expect(s.audiobooks.listenedMs, 2 * h);
      expect(s.listens, 0);
      expect(s.musicListenedMs, 0);
      expect(s.libraryShare.total, 0);
      expect(s.neverOpened, isEmpty);
      expect(stats(const [], lib, period: StatsPeriod.allTime).audiobooks.finishedCount, 4);
    });
  });
}
