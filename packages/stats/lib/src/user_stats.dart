import 'package:oxwald_core/oxwald_core.dart';

import 'models.dart';
import 'period.dart';
import 'time_zone.dart';

/// Library snapshot indexed for stats; build once and reuse across periods.
class StatsLibrary {
  StatsLibrary({required Iterable<Track> tracks, Iterable<Book> books = const []})
    : tracks = {for (final t in tracks) t.id: t},
      books = List.unmodifiable(books);

  final Map<int, Track> tracks;
  final List<Book> books;
}

/// Artist key for top lists: album artist, else artist (§9.3).
String artistKey(Track t) => t.albumArtist.isNotEmpty ? t.albumArtist : t.artist;

class _Acc {
  int listens = 0;
  int ms = 0;
  int allListens = 0;
  int lastCounted = -1 << 62;
}

class _Group {
  int listens = 0;
  int ms = 0;
  int tracks = 0;
}

/// Aggregates the «Я» screen for [period] (§9.3) in a single pass over [events].
///
/// Rules:
/// * an event belongs to the period / chart bucket / heatmap cell of its
///   `startedAt` (it is not split across midnight or hours);
/// * events of tracks missing from [library] are ignored;
/// * totals, chart and heatmap include audiobooks; listens, unique tracks,
///   tops, mood map and library share cover music only (hidden tracks are
///   still listening history, but are excluded from library share);
/// * tops rank by counted listens, then listening time, then key; entries
///   need ≥ 1 counted listen; empty artist/album names are skipped;
/// * never opened / forgotten favorites are all-time and ignore the period.
UserStats computeUserStats({
  required Iterable<PlayEvent> events,
  required StatsLibrary library,
  required StatsPeriod period,
  required Clock clock,
  LocalTimeZone zone = const SystemTimeZone(),
  ChartGranularity? granularity,
  int shift = 0,
  Map<int, MoodCoordinates> moods = const {},
  int topN = 10,
  int forgottenMinListens = 10,
  Duration forgottenAfter = const Duration(days: 90),
}) {
  zone = CachingTimeZone.wrap(zone);
  final nowMs = clock.nowMs();
  final gran = granularity ?? period.defaultGranularity;
  final range = periodRange(period, nowMs: nowMs, zone: zone, shift: shift);
  final tracks = library.tracks;
  final list = events is List<PlayEvent> ? events : events.toList(growable: false);

  // Chart boundaries.
  var first = range.startMs;
  if (first == null) {
    for (final e in list) {
      if (tracks.containsKey(e.trackId) && (first == null || e.startedAt < first)) first = e.startedAt;
    }
  }
  final endMs = range.endMs;
  final last = endMs != null && endMs <= nowMs ? endMs - 1 : nowMs;
  final bounds = first == null
      ? const <int>[]
      : bucketBoundaries(firstMs: first, lastMs: last, granularity: gran, zone: zone);
  final nBuckets = bounds.isEmpty ? 0 : bounds.length - 1;
  final bucketMs = List<int>.filled(nBuckets, 0), bucketListens = List<int>.filled(nBuckets, 0);

  final cal = LocalCalendar(zone);
  final heat = List<int>.filled(7 * 24, 0);
  final acc = <int, _Acc>{};
  var total = 0, music = 0, books = 0, listens = 0, skips = 0;

  for (final e in list) {
    final t = tracks[e.trackId];
    if (t == null) continue;
    final isBook = t.isBook;
    final counted = e.counted;
    final a = isBook ? null : acc.putIfAbsent(e.trackId, _Acc.new);
    if (a != null && counted) {
      a.allListens++;
      if (e.startedAt > a.lastCounted) a.lastCounted = e.startedAt;
    }
    if (!range.contains(e.startedAt)) continue;
    final ms = e.playedMs;
    total += ms;
    final b = bucketIndex(bounds, e.startedAt);
    if (b >= 0) {
      bucketMs[b] += ms;
      if (counted) bucketListens[b]++;
    }
    final (wd, h) = cal.weekdayHour(e.startedAt);
    heat[wd * 24 + h] += ms;
    if (a == null) {
      books += ms;
      continue;
    }
    music += ms;
    a.ms += ms;
    if (counted) {
      a.listens++;
      listens++;
    }
    if (e.quickSkip) skips++;
  }

  // Per-track → tops, groups, mood, share.
  final topTracks = <RankedEntry<Track>>[];
  final artists = <String, _Group>{}, albums = <AlbumKey, _Group>{}, folders = <String, _Group>{};
  final mood = <MoodPoint>[];
  var unique = 0, visibleListened = 0;
  final forgotten = <ForgottenFavorite>[];
  final forgottenBefore = nowMs - forgottenAfter.inMilliseconds;
  acc.forEach((id, a) {
    final t = tracks[id]!;
    if (a.allListens >= forgottenMinListens && a.allListens > 0 && a.lastCounted < forgottenBefore && !t.hidden) {
      forgotten.add(ForgottenFavorite(track: t, listens: a.allListens, lastListenMs: a.lastCounted));
    }
    if (a.ms > 0) {
      final m = moods[id];
      if (m != null) mood.add(MoodPoint(trackId: id, mood: m, listenedMs: a.ms));
    }
    if (a.listens == 0) return;
    unique++;
    if (!t.hidden) visibleListened++;
    topTracks.add(RankedEntry(key: t, listens: a.listens, listenedMs: a.ms));
    void add<K>(Map<K, _Group> g, K k) {
      final x = g.putIfAbsent(k, _Group.new);
      x.listens += a.listens;
      x.ms += a.ms;
      x.tracks++;
    }

    final artist = artistKey(t);
    if (artist.isNotEmpty) add(artists, artist);
    if (t.album.isNotEmpty) add(albums, AlbumKey(artist, t.album));
    add(folders, t.directory);
  });

  var visible = 0;
  final neverOpened = <Track>[];
  for (final t in tracks.values) {
    if (t.isBook || t.hidden) continue;
    visible++;
    if (!acc.containsKey(t.id)) neverOpened.add(t);
  }
  neverOpened.sort((a, b) {
    final c = a.addedAt.compareTo(b.addedAt);
    return c != 0 ? c : a.id.compareTo(b.id);
  });
  forgotten.sort((a, b) {
    var c = b.listens.compareTo(a.listens);
    if (c != 0) return c;
    c = a.lastListenMs.compareTo(b.lastListenMs);
    return c != 0 ? c : a.track.id.compareTo(b.track.id);
  });
  mood.sort((a, b) {
    final c = b.listenedMs.compareTo(a.listenedMs);
    return c != 0 ? c : a.trackId.compareTo(b.trackId);
  });

  final finished = library.books.where((b) => b.status == BookStatus.finished && range.contains(b.updatedAt)).toList()
    ..sort((a, b) {
      final c = b.updatedAt.compareTo(a.updatedAt);
      return c != 0 ? c : a.id.compareTo(b.id);
    });

  return UserStats(
    period: period,
    range: range,
    granularity: gran,
    totalListenedMs: total,
    musicListenedMs: music,
    listens: listens,
    quickSkips: skips,
    uniqueTracks: unique,
    chart: [
      for (var i = 0; i < nBuckets; i++)
        ChartBucket(startMs: bounds[i], endMs: bounds[i + 1], listenedMs: bucketMs[i], listens: bucketListens[i]),
    ],
    topTracks: _top(topTracks, (a, b) => a.id.compareTo(b.id), topN),
    topArtists: _top(_entries(artists), (a, b) => a.compareTo(b), topN),
    topAlbums: _top(_entries(albums), (a, b) => a.compareTo(b), topN),
    topFolders: _top(_entries(folders), (a, b) => a.compareTo(b), topN),
    moodMap: mood,
    heatmap: ActivityHeatmap(heat),
    libraryShare: LibraryShare(listened: visibleListened, total: visible),
    neverOpened: neverOpened,
    neverOpenedShare: LibraryShare(listened: neverOpened.length, total: visible),
    forgottenFavorites: forgotten,
    audiobooks: AudiobookStats(listenedMs: books, finished: finished),
  );
}

List<RankedEntry<K>> _entries<K>(Map<K, _Group> g) => [
  for (final e in g.entries)
    RankedEntry(key: e.key, listens: e.value.listens, listenedMs: e.value.ms, trackCount: e.value.tracks),
];

/// Sorts by listens desc, listening time desc, then [byKey]; keeps [n].
List<RankedEntry<K>> _top<K>(List<RankedEntry<K>> list, int Function(K, K) byKey, int n) {
  list.sort((a, b) {
    var c = b.listens.compareTo(a.listens);
    if (c != 0) return c;
    c = b.listenedMs.compareTo(a.listenedMs);
    return c != 0 ? c : byKey(a.key, b.key);
  });
  return list.length > n ? list.sublist(0, n) : list;
}
