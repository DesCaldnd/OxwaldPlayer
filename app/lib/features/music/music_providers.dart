import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../domain/providers.dart';
import 'alphabet.dart';

/// Grouping chips of the music tab (§3.3).
enum MusicGrouping { recommended, all, folders, artists, albums }

/// No automatic retries: a failing repository (e.g. not wired yet) shows an
/// error state instead of polling.
Duration? _noRetry(int _, Object _) => null;

/// Selected grouping chip; survives tab switches.
final musicGroupingProvider = NotifierProvider<MusicGroupingNotifier, MusicGrouping>(MusicGroupingNotifier.new);

class MusicGroupingNotifier extends Notifier<MusicGrouping> {
  @override
  MusicGrouping build() => MusicGrouping.recommended;

  void select(MusicGrouping grouping) => state = grouping;
}

/// Search debounce (§3.3).
const musicSearchDebounce = Duration(milliseconds: 150);

/// Query of the "All tracks" list: sort, direction, filter and search text.
final musicQueryProvider = NotifierProvider<MusicQueryNotifier, TrackQuery>(MusicQueryNotifier.new);

class MusicQueryNotifier extends Notifier<TrackQuery> {
  Timer? _debounce;

  @override
  TrackQuery build() {
    ref.onDispose(() => _debounce?.cancel());
    return const TrackQuery();
  }

  void setSort(TrackSort sort) => state = state.copyWith(sort: sort);

  void setDescending(bool descending) => state = state.copyWith(descending: descending);

  void setFilter(TrackFilterKind filter) => state = state.copyWith(filter: filter);

  /// Applies [text] after [musicSearchDebounce] of inactivity.
  void setSearchDebounced(String text) {
    _debounce?.cancel();
    _debounce = Timer(musicSearchDebounce, () => setSearch(text));
  }

  /// Applies [text] immediately (cancels a pending debounce).
  void setSearch(String text) {
    _debounce?.cancel();
    final trimmed = text.trim();
    if (trimmed != state.search) state = state.copyWith(search: trimmed);
  }
}

/// A loaded track list plus a precomputed letter index for the fast scroller.
class MusicTrackList {
  MusicTrackList(this.items, {required this.indexBy}) {
    if (indexBy == null) return;
    for (var i = 0; i < items.length; i++) {
      final t = items[i].track;
      final letter = indexLetter(indexBy == TrackSort.artist ? t.displayArtist : t.title);
      if (!_firstIndex.containsKey(letter)) {
        _firstIndex[letter] = i;
        letters.add(letter);
      }
    }
  }

  final List<TrackListItem> items;

  /// Sort whose key the letters come from (title/artist); null = no index.
  final TrackSort? indexBy;

  /// Letters present, in list order.
  final List<String> letters = [];
  final Map<String, int> _firstIndex = {};

  late final List<int> ids = [for (final i in items) i.track.id];

  /// Index of the first item starting with [letter], or null.
  int? firstIndexOf(String letter) => _firstIndex[letter];

  /// Letter of the section containing item [index].
  String? letterAt(int index) {
    if (letters.isEmpty || index < 0) return null;
    // Sections are contiguous runs: binary search over first indexes.
    var lo = 0, hi = letters.length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (_firstIndex[letters[mid]]! <= index) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return letters[lo];
  }
}

/// Tracks for the current [musicQueryProvider].
final musicTracksProvider = StreamProvider<MusicTrackList>((ref) {
  final query = ref.watch(musicQueryProvider);
  final repo = ref.watch(libraryRepositoryProvider);
  final indexBy = switch (query.sort) {
    TrackSort.title || TrackSort.artist => query.sort,
    _ => null,
  };
  return repo.watchTracks(query).distinct(sameRows).map((items) => MusicTrackList(items, indexBy: indexBy));
}, retry: _noRetry);

/// Whether two listings look the same: rows show the track, play count, like and never-played state, but not the
/// analysis flag. Analysis of the library re-emits the list per analysed file; those emissions must not re-index and
/// rebuild 5 000 rows.
bool sameRows(List<TrackListItem> a, List<TrackListItem> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    final x = a[i], y = b[i];
    if (identical(x, y)) continue;
    if (x.plays != y.plays || x.rating != y.rating || x.track != y.track) return false;
  }
  return true;
}

/// Totals for the summary row and the analysis card.
final musicCountsProvider = StreamProvider<LibraryCounts>(
  (ref) => ref.watch(libraryRepositoryProvider).watchCounts(TrackKind.music),
  retry: _noRetry,
);

/// What the compact header shows below the chips: nothing until the counts are known, the summary line, plus the thin
/// analysis strip while files are still waiting for analysis. Deduped, so analysis progress does not rebuild the screen.
enum MusicHeaderStatus { unknown, counted, analyzing }

final musicHeaderStatusProvider = Provider<MusicHeaderStatus>(
  (ref) => ref.watch(
    musicCountsProvider.select((counts) {
      final c = counts.value;
      if (c == null) return MusicHeaderStatus.unknown;
      return c.tracks > 0 && c.analyzed < c.tracks ? MusicHeaderStatus.analyzing : MusicHeaderStatus.counted;
    }),
  ),
);

/// Current playback state (seeded with the facade's current snapshot).
final musicPlaybackSnapshotProvider = StreamProvider<PlaybackSnapshot>((ref) async* {
  final facade = ref.watch(playbackProvider);
  yield facade.snapshot;
  yield* facade.snapshots;
}, retry: _noRetry);

/// Id of the current track, or null.
final musicCurrentTrackIdProvider = Provider<int?>(
  (ref) => ref.watch(musicPlaybackSnapshotProvider).value?.current?.id,
);

/// Random source for "Перемешать" (overridden in tests).
final musicRandomProvider = Provider<Random>((ref) => Random());

/// Multiselect state: track ids; empty = not selecting.
final musicSelectionProvider = NotifierProvider<MusicSelectionNotifier, Set<int>>(MusicSelectionNotifier.new);

class MusicSelectionNotifier extends Notifier<Set<int>> {
  @override
  Set<int> build() => const {};

  bool get active => state.isNotEmpty;

  /// Toggles [id]; removing the last id ends selection mode.
  void toggle(int id) {
    final next = Set.of(state);
    if (!next.remove(id)) next.add(id);
    state = next;
  }

  void selectAll(Iterable<int> ids) => state = {...state, ...ids};

  void clear() => state = const {};
}

/// Commands of the music screen, forwarded to the repository and playback.
final musicActionsProvider = Provider<MusicActions>(MusicActions.new);

class MusicActions {
  MusicActions(this._ref);

  final Ref _ref;

  PlaybackFacade get _playback => _ref.read(playbackProvider);
  LibraryRepository get _repo => _ref.read(libraryRepositoryProvider);

  PlaySource get _source => _ref.read(musicQueryProvider).search.isEmpty ? PlaySource.library : PlaySource.search;

  /// Plays [ids] starting at [index], in list order.
  /// Keeps the current order/source modes.
  Future<void> playFrom(List<int> ids, int index) => _playback.playTracks(ids, startIndex: index, source: _source);

  /// Shuffles [ids] (random start track) — «Перемешать».
  Future<void> shuffleAll(List<int> ids) async {
    if (ids.isEmpty) return;
    final playback = _playback;
    await playback.setOrder(QueueOrder.shuffle);
    if (playback.snapshot.source != QueueSourceMode.normal) await playback.setSourceMode(QueueSourceMode.normal);
    final start = _ref.read(musicRandomProvider).nextInt(ids.length);
    await playback.playTracks(ids, startIndex: start, source: PlaySource.shuffle);
  }

  /// «Волна» from the music header: the seed is the current music track (it keeps playing), else the most recently
  /// played one (counted plays), else a random track of [ids]; the seed plays now, then only the wave follows.
  Future<void> wave(List<int> ids) async {
    final playback = _playback;
    final current = playback.snapshot.current;
    if (current != null && current.kind == TrackKind.music) {
      await playback.setSourceMode(QueueSourceMode.recommendations);
      if (!playback.snapshot.playing) await playback.playPause();
      return;
    }
    final seed =
        await _repo.lastPlayedTrackId() ??
        (ids.isEmpty ? null : ids[_ref.read(musicRandomProvider).nextInt(ids.length)]);
    await playback.setSourceMode(QueueSourceMode.recommendations);
    if (seed == null) {
      if (!playback.snapshot.playing) await playback.playPause();
      return;
    }
    await playback.playTracks([seed], source: PlaySource.recommendations);
  }

  /// Starts playing [trackId] and activates the wave so the recommender continues playback.
  Future<void> playWithWave(int trackId, {String? label}) async {
    final playback = _playback;
    await playback.setSourceMode(QueueSourceMode.recommendations);
    await playback.playTracks([trackId], source: PlaySource.recommendations, label: label);
  }

  /// Plays a curated recommendation list / mix starting at [startIndex].
  Future<void> playMix(List<int> ids, {int startIndex = 0, String? label}) async {
    if (ids.isEmpty) return;
    await _playback.playTracks(ids, startIndex: startIndex, source: PlaySource.recommendations, label: label);
  }

  Future<void> playNext(List<int> ids) => _playback.playNext(ids);

  Future<void> addToEnd(List<int> ids) => _playback.addToEnd(ids);

  Future<void> setRating(List<int> ids, Rating rating) async {
    final repo = _repo;
    for (final id in ids) {
      await repo.setRating(id, rating);
    }
  }

  Future<void> setHidden(List<int> ids, bool hidden) => _repo.setHidden(ids, hidden);

  Future<void> deleteFiles(List<int> ids) => _repo.deleteFiles(ids);
}
