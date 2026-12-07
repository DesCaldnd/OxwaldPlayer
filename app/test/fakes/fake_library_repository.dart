import 'dart:async';

import 'package:oxwald_app/domain/library_repository.dart';
import 'package:oxwald_core/oxwald_core.dart';

/// Builds a [Track] with sensible defaults for tests.
Track fakeTrack(
  int id, {
  String? title,
  String artist = 'Artist',
  String album = 'Album',
  String? path,
  int durationMs = 200000,
  int addedAt = 0,
  TrackKind kind = TrackKind.music,
  bool hidden = false,
  int? folderId,
  int? year,
  int? trackNo,
  int? discNo,
}) {
  final name = title ?? 'Track $id';
  return Track(
    id: id,
    path: path ?? '/storage/Music/$artist/$album/$name.mp3',
    size: 1000,
    mtime: 0,
    durationMs: durationMs,
    title: name,
    artist: artist,
    album: album,
    kind: kind,
    hidden: hidden,
    folderId: folderId,
    year: year,
    trackNo: trackNo,
    discNo: discNo,
    addedAt: addedAt,
  );
}

/// In-memory [LibraryRepository]: queries are evaluated over [items] and every
/// mutation re-emits all open `watch*` streams.
///
/// Records the last [TrackQuery]s and all write calls so tests can assert on
/// them.
class FakeLibraryRepository implements LibraryRepository {
  FakeLibraryRepository({List<TrackListItem> items = const [], this.countsOverride, this.folders = const {}})
    : _items = List.of(items);

  /// Convenience: wraps plain tracks into [TrackListItem]s.
  factory FakeLibraryRepository.ofTracks(List<Track> tracks, {LibraryCounts? counts}) => FakeLibraryRepository(
    items: [for (final t in tracks) TrackListItem(track: t)],
    countsOverride: counts,
  );

  List<TrackListItem> _items;
  final _changes = StreamController<void>.broadcast();

  /// When set, [watchCounts] emits this instead of computed totals.
  LibraryCounts? countsOverride;

  /// Children of a folder id (null = roots) for [watchFolders].
  Map<int?, List<FolderNode>> folders;

  /// Every query passed to [watchTracks], in order.
  final List<TrackQuery> trackQueries = [];
  final List<(List<int>, bool)> hiddenCalls = [];
  final List<(int, Rating)> ratingCalls = [];
  final List<(List<int>, TrackKind)> kindCalls = [];
  final List<List<int>> deleteCalls = [];

  /// Flat list for [watchMusicFolders].
  List<FolderNode> musicFolders = const [];

  /// Every `sortByCount` passed to [watchMusicFolders].
  final List<bool> musicFolderQueries = [];

  /// Every `(parentId, sortByCount)` passed to [watchFolders].
  final List<(int?, bool)> folderQueries = [];

  /// Every sort passed to [watchArtists].
  final List<ArtistSort> artistSorts = [];

  /// Every `(sort, artist)` passed to [watchAlbums].
  final List<(AlbumSort, String?)> albumQueries = [];

  /// When set, every `watch*` stream fails with this error.
  Object? watchError;

  /// Current contents.
  List<TrackListItem> get items => List.unmodifiable(_items);

  /// Replaces the contents and notifies watchers.
  void setItems(List<TrackListItem> items) {
    _items = List.of(items);
    notify();
  }

  /// Overrides the totals and notifies watchers.
  void setCounts(LibraryCounts? counts) {
    countsOverride = counts;
    notify();
  }

  /// Re-emits all open streams.
  void notify() => _changes.add(null);

  Stream<T> _watch<T>(T Function() compute) async* {
    final error = watchError;
    if (error != null) throw error;
    yield compute();
    await for (final _ in _changes.stream) {
      yield compute();
    }
  }

  static bool _contains(String haystack, String needle) => haystack.toLowerCase().contains(needle);

  /// Pure query evaluation (also usable directly by tests).
  List<TrackListItem> query(TrackQuery q) {
    final search = q.search.trim().toLowerCase();
    final result = _items.where((i) {
      final t = i.track;
      if (t.kind != q.kind) return false;
      if (q.folderId != null && t.folderId != q.folderId) return false;
      if (q.artist != null && t.displayArtist != q.artist) return false;
      if (q.album != null && t.album != q.album) return false;
      final filterOk = switch (q.filter) {
        TrackFilterKind.all => !t.hidden,
        TrackFilterKind.neverPlayed => !t.hidden && i.plays == 0,
        TrackFilterKind.liked => !t.hidden && i.rating == Rating.like,
        TrackFilterKind.hidden => t.hidden,
      };
      if (!filterOk) return false;
      if (search.isEmpty) return true;
      return _contains(t.title, search) ||
          _contains(t.displayArtist, search) ||
          _contains(t.album, search) ||
          _contains(t.path, search);
    }).toList();
    int compare(TrackListItem a, TrackListItem b) => switch (q.sort) {
      TrackSort.title => a.track.title.toLowerCase().compareTo(b.track.title.toLowerCase()),
      TrackSort.artist => a.track.displayArtist.toLowerCase().compareTo(b.track.displayArtist.toLowerCase()),
      TrackSort.dateAdded => a.track.addedAt.compareTo(b.track.addedAt),
      TrackSort.plays => a.plays.compareTo(b.plays),
      TrackSort.duration => a.track.durationMs.compareTo(b.track.durationMs),
      TrackSort.rating => a.rating.value.compareTo(b.rating.value),
    };
    result.sort((a, b) {
      final c = compare(a, b);
      final r = c != 0 ? c : a.track.id.compareTo(b.track.id);
      return q.descending ? -r : r;
    });
    return result;
  }

  @override
  Stream<List<TrackListItem>> watchTracks(TrackQuery query) {
    trackQueries.add(query);
    return _watch(() => this.query(query));
  }

  @override
  Stream<List<FolderNode>> watchFolders(int? parentId, {bool sortByCount = false}) {
    folderQueries.add((parentId, sortByCount));
    return _watchFolders(parentId, sortByCount);
  }

  Stream<List<FolderNode>> _watchFolders(int? parentId, bool sortByCount) => _watch(() {
    final list = List.of(folders[parentId] ?? const <FolderNode>[]);
    if (sortByCount) list.sort((a, b) => b.trackCount.compareTo(a.trackCount));
    return list;
  });

  @override
  Stream<List<FolderNode>> watchMusicFolders({bool sortByCount = false}) {
    musicFolderQueries.add(sortByCount);
    return _watch(() {
      final list = List.of(musicFolders);
      list.sort((a, b) {
        final c = sortByCount ? b.trackCount.compareTo(a.trackCount) : 0;
        return c != 0 ? c : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
      return list;
    });
  }

  @override
  Stream<List<ArtistSummary>> watchArtists({ArtistSort sort = ArtistSort.name}) {
    artistSorts.add(sort);
    return _watchArtists(sort);
  }

  Stream<List<ArtistSummary>> _watchArtists(ArtistSort sort) => _watch(() {
    final byName = <String, List<TrackListItem>>{};
    for (final i in _items.where((i) => i.track.kind == TrackKind.music && !i.track.hidden)) {
      byName.putIfAbsent(i.track.displayArtist, () => []).add(i);
    }
    final list = [
      for (final e in byName.entries)
        ArtistSummary(
          name: e.key,
          albumCount: e.value.map((i) => i.track.album).toSet().length,
          trackCount: e.value.length,
          plays: e.value.fold(0, (s, i) => s + i.plays),
        ),
    ];
    list.sort(
      (a, b) => switch (sort) {
        ArtistSort.name => a.name.compareTo(b.name),
        ArtistSort.trackCount => b.trackCount.compareTo(a.trackCount),
        ArtistSort.plays => b.plays.compareTo(a.plays),
      },
    );
    return list;
  });

  @override
  Stream<List<AlbumSummary>> watchAlbums({AlbumSort sort = AlbumSort.title, String? artist}) {
    albumQueries.add((sort, artist));
    return _watchAlbums(sort, artist);
  }

  Stream<List<AlbumSummary>> _watchAlbums(AlbumSort sort, String? artist) => _watch(() {
    final byKey = <(String, String), List<Track>>{};
    for (final i in _items) {
      final t = i.track;
      if (t.kind != TrackKind.music || t.hidden) continue;
      if (artist != null && t.displayArtist != artist) continue;
      byKey.putIfAbsent((t.album, t.displayArtist), () => []).add(t);
    }
    final list = [
      for (final e in byKey.entries)
        AlbumSummary(
          title: e.key.$1,
          artist: e.key.$2,
          trackCount: e.value.length,
          year: e.value.first.year,
          coverSeedTrackId: e.value.first.id,
        ),
    ];
    list.sort(
      (a, b) => switch (sort) {
        AlbumSort.title => a.title.compareTo(b.title),
        AlbumSort.year => (b.year ?? 0).compareTo(a.year ?? 0),
        AlbumSort.artist => a.artist.compareTo(b.artist),
      },
    );
    return list;
  });

  @override
  Stream<LibraryCounts> watchCounts(TrackKind kind) => _watch(() {
    final override = countsOverride;
    if (override != null) return override;
    final visible = _items.where((i) => i.track.kind == kind && !i.track.hidden).toList();
    return LibraryCounts(
      tracks: visible.length,
      totalMs: visible.fold(0, (s, i) => s + i.track.durationMs),
      analyzed: visible.where((i) => i.analyzed).length,
    );
  });

  /// Result of [lastPlayedTrackId].
  int? lastPlayed;

  @override
  Future<int?> lastPlayedTrackId() async => lastPlayed;

  @override
  Future<List<Track>> tracksByIds(List<int> ids) async {
    final byId = {for (final i in _items) i.track.id: i.track};
    return [for (final id in ids) ?byId[id]];
  }

  TrackListItem _withTrack(TrackListItem i, Track t) =>
      TrackListItem(track: t, plays: i.plays, rating: i.rating, analyzed: i.analyzed);

  @override
  Future<void> setHidden(List<int> ids, bool hidden) async {
    hiddenCalls.add((List.of(ids), hidden));
    final set = ids.toSet();
    _items = [for (final i in _items) set.contains(i.track.id) ? _withTrack(i, i.track.copyWith(hidden: hidden)) : i];
    notify();
  }

  @override
  Future<void> setRating(int trackId, Rating rating) async {
    ratingCalls.add((trackId, rating));
    _items = [
      for (final i in _items)
        i.track.id == trackId ? TrackListItem(track: i.track, plays: i.plays, rating: rating, analyzed: i.analyzed) : i,
    ];
    notify();
  }

  @override
  Future<void> setKind(List<int> ids, TrackKind kind) async {
    kindCalls.add((List.of(ids), kind));
    final set = ids.toSet();
    _items = [
      for (final i in _items)
        set.contains(i.track.id) ? _withTrack(i, i.track.copyWith(kind: kind, kindManual: true)) : i,
    ];
    notify();
  }

  @override
  Future<void> deleteFiles(List<int> ids) async {
    deleteCalls.add(List.of(ids));
    final set = ids.toSet();
    _items = _items.where((i) => !set.contains(i.track.id)).toList();
    notify();
  }
}
