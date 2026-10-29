import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../domain/providers.dart';
import 'music_providers.dart';

/// No automatic retries (same policy as the all-tracks providers).
Duration? _noRetry(int _, Object _) => null;

/// A page pushed over the music tab (artist / album, §3.3).
sealed class MusicRoute {
  const MusicRoute();
}

/// Artist page.
final class MusicArtistRoute extends MusicRoute {
  const MusicArtistRoute(this.artist);

  final String artist;

  @override
  bool operator ==(Object other) => other is MusicArtistRoute && other.artist == artist;

  @override
  int get hashCode => artist.hashCode;
}

/// Album page (albums are keyed by title + artist).
final class MusicAlbumRoute extends MusicRoute {
  const MusicAlbumRoute(this.album, this.artist);

  final String album;
  final String artist;

  @override
  bool operator ==(Object other) => other is MusicAlbumRoute && other.album == album && other.artist == artist;

  @override
  int get hashCode => Object.hash(album, artist);
}

/// Pages pushed inside the music tab (top = last). Android back pops these
/// before leaving the tab.
final musicPageStackProvider = NotifierProvider<MusicPageStackNotifier, List<MusicRoute>>(MusicPageStackNotifier.new);

class MusicPageStackNotifier extends Notifier<List<MusicRoute>> {
  @override
  List<MusicRoute> build() => const [];

  /// Pushes [route] (no-op if it is already on top). Ends multiselect.
  void push(MusicRoute route) {
    ref.read(musicSelectionProvider.notifier).clear();
    if (state.isNotEmpty && state.last == route) return;
    state = [...state, route];
  }

  void openArtist(String artist) => push(MusicArtistRoute(artist));

  void openAlbum(String album, String artist) => push(MusicAlbumRoute(album, artist));

  /// Pops the top page; false when there was none.
  bool pop() {
    if (state.isEmpty) return false;
    ref.read(musicSelectionProvider.notifier).clear();
    state = state.sublist(0, state.length - 1);
    return true;
  }
}

/// Folder drill-down path of the «Папки» view (empty = storage roots).
final musicFolderPathProvider = NotifierProvider<MusicFolderPathNotifier, List<FolderNode>>(
  MusicFolderPathNotifier.new,
);

class MusicFolderPathNotifier extends Notifier<List<FolderNode>> {
  @override
  List<FolderNode> build() => const [];

  void open(FolderNode folder) {
    ref.read(musicSelectionProvider.notifier).clear();
    state = [...state, folder];
  }

  /// Keeps the first [depth] folders (0 = roots).
  void popTo(int depth) {
    if (depth >= state.length) return;
    ref.read(musicSelectionProvider.notifier).clear();
    state = state.sublist(0, depth < 0 ? 0 : depth);
  }

  /// Goes one level up; false at the roots.
  bool pop() {
    if (state.isEmpty) return false;
    popTo(state.length - 1);
    return true;
  }
}

/// Folder sort (§3.3: name / track count).
enum FolderSort { name, count }

/// Grid or list presentation of artists / albums.
enum MusicLayout { list, grid }

/// Small value holder used for the per-view options below.
class MusicOptionNotifier<T> extends Notifier<T> {
  MusicOptionNotifier(this._initial);

  final T _initial;

  @override
  T build() => _initial;

  void set(T value) => state = value;
}

final musicFolderSortProvider = NotifierProvider<MusicOptionNotifier<FolderSort>, FolderSort>(
  () => MusicOptionNotifier(FolderSort.name),
);

final musicArtistSortProvider = NotifierProvider<MusicOptionNotifier<ArtistSort>, ArtistSort>(
  () => MusicOptionNotifier(ArtistSort.name),
);

/// Albums default to «По году» (design 02).
final musicAlbumSortProvider = NotifierProvider<MusicOptionNotifier<AlbumSort>, AlbumSort>(
  () => MusicOptionNotifier(AlbumSort.year),
);

final musicArtistLayoutProvider = NotifierProvider<MusicOptionNotifier<MusicLayout>, MusicLayout>(
  () => MusicOptionNotifier(MusicLayout.list),
);

final musicAlbumLayoutProvider = NotifierProvider<MusicOptionNotifier<MusicLayout>, MusicLayout>(
  () => MusicOptionNotifier(MusicLayout.grid),
);

/// «Деревом»: the folder tree instead of the flat list of folders with music (the default).
final musicFolderTreeProvider = NotifierProvider<MusicOptionNotifier<bool>, bool>(() => MusicOptionNotifier(false));

/// Flat list of the folders that directly contain music, in the current [musicFolderSortProvider].
final musicFlatFoldersProvider = StreamProvider.autoDispose<List<FolderNode>>((ref) {
  final byCount = ref.watch(musicFolderSortProvider) == FolderSort.count;
  return ref.watch(libraryRepositoryProvider).watchMusicFolders(sortByCount: byCount);
}, retry: _noRetry);

/// Children of a folder (null = roots) in the current [musicFolderSortProvider].
final musicFoldersProvider = StreamProvider.autoDispose.family<List<FolderNode>, int?>((ref, parentId) {
  final byCount = ref.watch(musicFolderSortProvider) == FolderSort.count;
  return ref.watch(libraryRepositoryProvider).watchFolders(parentId, sortByCount: byCount);
}, retry: _noRetry);

/// Tracks directly in a folder.
final musicFolderTracksProvider = StreamProvider.autoDispose.family<MusicTrackList, int>(
  (ref, folderId) => ref
      .watch(libraryRepositoryProvider)
      .watchTracks(TrackQuery(folderId: folderId))
      .map((items) => MusicTrackList(items, indexBy: null)),
  retry: _noRetry,
);

final musicArtistsProvider = StreamProvider.autoDispose<List<ArtistSummary>>(
  (ref) => ref.watch(libraryRepositoryProvider).watchArtists(sort: ref.watch(musicArtistSortProvider)),
  retry: _noRetry,
);

final musicAlbumsProvider = StreamProvider.autoDispose<List<AlbumSummary>>(
  (ref) => ref.watch(libraryRepositoryProvider).watchAlbums(sort: ref.watch(musicAlbumSortProvider)),
  retry: _noRetry,
);

/// Albums of one artist (by year, newest first).
final musicArtistAlbumsProvider = StreamProvider.autoDispose.family<List<AlbumSummary>, String>(
  (ref, artist) => ref.watch(libraryRepositoryProvider).watchAlbums(sort: AlbumSort.year, artist: artist),
  retry: _noRetry,
);

/// All tracks of one artist (by title).
final musicArtistTracksProvider = StreamProvider.autoDispose.family<MusicTrackList, String>(
  (ref, artist) => ref
      .watch(libraryRepositoryProvider)
      .watchTracks(TrackQuery(artist: artist))
      .map((items) => MusicTrackList(items, indexBy: null)),
  retry: _noRetry,
);

/// Tracks of one album, ordered by disc / track number (then title).
final musicAlbumTracksProvider = StreamProvider.autoDispose.family<MusicTrackList, (String, String)>(
  (ref, key) => ref
      .watch(libraryRepositoryProvider)
      .watchTracks(TrackQuery(album: key.$1, artist: key.$2))
      .map((items) => MusicTrackList(sortByDiscAndTrack(items), indexBy: null)),
  retry: _noRetry,
);

/// Album order: disc no, track no (untagged last), title, id.
List<TrackListItem> sortByDiscAndTrack(List<TrackListItem> items) {
  const missing = 1 << 30;
  final sorted = List.of(items);
  sorted.sort((a, b) {
    final x = a.track, y = b.track;
    var c = (x.discNo ?? 1).compareTo(y.discNo ?? 1);
    if (c == 0) c = (x.trackNo ?? missing).compareTo(y.trackNo ?? missing);
    if (c == 0) c = x.title.toLowerCase().compareTo(y.title.toLowerCase());
    if (c == 0) c = x.id.compareTo(y.id);
    return c;
  });
  return sorted;
}

/// Playback commands of the grouping views.
final musicGroupingActionsProvider = Provider<MusicGroupingActions>(MusicGroupingActions.new);

class MusicGroupingActions {
  MusicGroupingActions(this._ref);

  final Ref _ref;

  /// Plays [ids] from [index] with a grouping [source] (folder/artist/album).
  Future<void> play(List<int> ids, int index, PlaySource source, {String? label}) async {
    if (ids.isEmpty) return;
    await _ref.read(playbackProvider).playTracks(ids, startIndex: index, source: source, label: label);
  }

  /// Every track of [folderId] and its subfolders (depth-first: the
  /// folder's own tracks, then each subfolder by name). Duplicates are
  /// dropped, so a repository whose folder query is already recursive works
  /// too.
  Future<List<int>> folderTrackIds(int folderId) async {
    final repo = _ref.read(libraryRepositoryProvider);
    final seen = <int>{};
    final result = <int>[];
    final visited = <int>{};
    Future<void> walk(int id) async {
      if (!visited.add(id)) return;
      for (final item in await repo.watchTracks(TrackQuery(folderId: id)).first) {
        if (seen.add(item.track.id)) result.add(item.track.id);
      }
      for (final child in await repo.watchFolders(id).first) {
        await walk(child.id);
      }
    }

    await walk(folderId);
    return result;
  }

  /// Switches between the flat list and the tree; always returns to the top level.
  void setFolderTree(bool tree) {
    _ref.read(musicFolderPathProvider.notifier).popTo(0);
    _ref.read(musicFolderTreeProvider.notifier).set(tree);
  }

  /// «Играть папку»: all tracks recursively, in order.
  Future<void> playFolder(FolderNode folder) async =>
      play(await folderTrackIds(folder.id), 0, PlaySource.folder, label: folder.name);

  /// «Вперемешку»: all tracks recursively, shuffled.
  Future<void> shuffleFolder(FolderNode folder) async =>
      _ref.read(musicActionsProvider).shuffleAll(await folderTrackIds(folder.id));
}
