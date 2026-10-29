import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Platform pickers used by the playlists screens (the integration binds them to the system picker / SAF).
abstract interface class PlaylistFilePicker {
  /// Picks an `.m3u` / `.m3u8` file; null when cancelled.
  Future<String?> pickPlaylistFile();

  /// Picks a directory to export into; null when cancelled.
  Future<String?> pickExportDirectory();

  /// Picks an image for a playlist cover; null when cancelled.
  Future<String?> pickCoverImage();
}

/// Default: nothing can be picked (every action is a no-op until the app overrides it).
class NoPlaylistFilePicker implements PlaylistFilePicker {
  const NoPlaylistFilePicker();

  @override
  Future<String?> pickPlaylistFile() async => null;

  @override
  Future<String?> pickExportDirectory() async => null;

  @override
  Future<String?> pickCoverImage() async => null;
}

final playlistFilePickerProvider = Provider<PlaylistFilePicker>((ref) => const NoPlaylistFilePicker());

/// Turns a cover ref (or a custom cover path) into artwork; null → a gradient placeholder.
typedef PlaylistCoverResolver = ImageProvider? Function(String ref);

final playlistCoverResolverProvider = Provider<PlaylistCoverResolver>(
  (ref) =>
      (_) => null,
);
