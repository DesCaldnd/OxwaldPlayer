import 'dart:io';

/// Deletes audio files from storage.
///
/// On Android 11+ the platform implementation will go through
/// `MediaStore.createDeleteRequest` (the user confirms in a system dialog and
/// may refuse); [IoFileDeleter] is the plain `dart:io` fallback.
abstract interface class FileDeleter {
  /// Tries to delete [paths] and returns those that are gone afterwards
  /// (deleted now or already absent). Paths that could not be deleted, or
  /// that the user declined, are not returned. Never throws for a single
  /// file's failure.
  Future<Set<String>> delete(List<String> paths);
}

/// [FileDeleter] using `File.delete`.
class IoFileDeleter implements FileDeleter {
  const IoFileDeleter();

  @override
  Future<Set<String>> delete(List<String> paths) async {
    final gone = <String>{};
    for (final path in paths) {
      try {
        await File(path).delete();
        gone.add(path);
      } on PathNotFoundException {
        gone.add(path);
      } on FileSystemException {
        // Permission denied, read-only storage, a directory…: keep the track.
      }
    }
    return gone;
  }
}
