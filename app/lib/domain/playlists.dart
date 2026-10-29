import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_library/oxwald_library.dart' show AutoPlaylistKind, DuplicateCheck;

export 'package:oxwald_library/oxwald_library.dart' show AutoPlaylistKind, DuplicateCheck;

/// A playlist row with the numbers the list and the header need.
class PlaylistSummary {
  const PlaylistSummary({
    required this.id,
    required this.name,
    this.isAuto = false,
    this.autoKind,
    this.trackCount = 0,
    this.totalMs = 0,
    this.coverRefs = const [],
    this.customCover,
  });

  final int id;
  final String name;

  /// Autoplaylist (rule evaluated on demand): read-only, cannot be renamed/deleted/reordered.
  final bool isAuto;

  /// Kind of an autoplaylist; null for a manual one (or an unknown rule).
  final AutoPlaylistKind? autoKind;
  final int trackCount;
  final int totalMs;

  /// Up to four distinct track cover refs for the 2×2 collage.
  final List<String> coverRefs;

  /// User-chosen cover image path (wins over [coverRefs]).
  final String? customCover;
}

/// One playlist entry; [itemId] is the `playlist_item` id of a manual playlist (null for an autoplaylist).
class PlaylistTrack {
  const PlaylistTrack({required this.track, this.itemId});

  final Track track;
  final int? itemId;
}

/// What [PlaylistsRepository.addTracks] does with tracks already in the playlist.
enum PlaylistDuplicatePolicy {
  /// Add nothing when something is a duplicate and report it ([PlaylistAddOutcome.needsConfirmation]).
  ask,

  /// Add only the new tracks («Добавить остальные»).
  skipDuplicates,

  /// Add everything requested («Добавить все»).
  addAll,
}

/// Result of an add.
class PlaylistAddOutcome {
  const PlaylistAddOutcome({required this.check, this.addedTrackIds = const []});

  /// Split of the requested tracks into already-in / new.
  final DuplicateCheck check;

  /// Track ids actually added.
  final List<int> addedTrackIds;

  /// Duplicates found, nothing added: ask «Уже есть 3 из 12, добавить остальные?».
  bool get needsConfirmation => addedTrackIds.isEmpty && check.hasDuplicates;
}

/// Result of an M3U import.
class PlaylistImportResult {
  const PlaylistImportResult({required this.playlistId, required this.name, this.added = 0, this.unresolved = 0});

  final int playlistId;
  final String name;

  /// Entries matched to library tracks.
  final int added;

  /// Entries that matched nothing.
  final int unresolved;
}

/// Playlists for UI (implemented in app/lib/integration over `PlaylistService` / `PlaylistsDao`).
abstract interface class PlaylistsRepository {
  /// Auto and manual playlists (auto ones ensured), re-emits on every change.
  Stream<List<PlaylistSummary>> watchPlaylists();

  /// Tracks in order: manual items with [PlaylistTrack.itemId], or the evaluated rule of an autoplaylist.
  Stream<List<PlaylistTrack>> watchTracks(int playlistId);

  /// Creates a manual playlist holding [trackIds]; returns its id.
  Future<int> create(String name, {List<int> trackIds = const []});
  Future<void> rename(int playlistId, String name);
  Future<void> delete(int playlistId);

  /// Sets (or with null clears) the custom cover image path.
  Future<void> setCover(int playlistId, String? path);

  /// Appends [trackIds] to a manual playlist following [policy].
  Future<PlaylistAddOutcome> addTracks(
    int playlistId,
    List<int> trackIds, {
    PlaylistDuplicatePolicy policy = PlaylistDuplicatePolicy.ask,
  });

  /// Moves item [itemId] between the neighbouring items (null = list start / end).
  Future<void> move(int playlistId, int itemId, {int? afterItemId, int? beforeItemId});

  /// Removes items by `playlist_item` id.
  Future<void> removeItems(int playlistId, List<int> itemIds);

  /// Imports the playlist file at [path] as a new playlist.
  Future<PlaylistImportResult> importM3u(String path);

  /// Writes `<name>.m3u8` into directory [dir]; returns the file path.
  Future<String> exportM3u(int playlistId, String dir);
}
