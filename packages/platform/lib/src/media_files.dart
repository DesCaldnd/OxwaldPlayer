import 'package:flutter/services.dart';

/// Tag fields the batch tag editor (screen 04) writes.
enum TagField {
  title,
  artist,
  albumArtist,
  album,
  year(numeric: true),
  genre,
  trackNo(numeric: true),
  discNo(numeric: true);

  const TagField({this.numeric = false});

  /// Values are `int?` when true, `String?` otherwise.
  final bool numeric;
}

/// What happens to a file's embedded cover.
sealed class CoverEdit {
  const CoverEdit();

  /// Leave the cover as it is.
  static const keep = CoverKeep._();

  /// Delete every embedded picture.
  static const remove = CoverRemove._();

  /// Replace the cover with [bytes] (JPEG/PNG; stored as the front cover).
  const factory CoverEdit.set(Uint8List bytes) = CoverSet._;
}

final class CoverKeep extends CoverEdit {
  const CoverKeep._();
}

final class CoverRemove extends CoverEdit {
  const CoverRemove._();
}

final class CoverSet extends CoverEdit {
  const CoverSet._(this.bytes);

  final Uint8List bytes;
}

/// One file's tag change. [fields] holds only the fields to change: a value sets it, null (or a blank string, or a
/// number ≤ 0) removes it; absent fields are left untouched.
class TagEdit {
  TagEdit(this.path, {Map<TagField, Object?> fields = const {}, this.cover = CoverEdit.keep})
    : fields = Map.unmodifiable(fields) {
    for (final MapEntry(:key, :value) in fields.entries) {
      if (value != null && (key.numeric ? value is! int : value is! String)) {
        throw ArgumentError.value(value, key.name, key.numeric ? 'must be an int or null' : 'must be a String or null');
      }
    }
  }

  final String path;
  final Map<TagField, Object?> fields;
  final CoverEdit cover;

  Map<String, Object?> toMap() => {
    'path': path,
    'fields': {for (final e in fields.entries) e.key.name: e.value},
    if (cover case CoverSet(:final bytes)) 'cover': bytes,
    if (cover is CoverRemove) 'removeCover': true,
  };
}

/// Why one file of a batch failed.
enum FileOpError {
  /// The user declined the system consent dialog (Android 11+).
  declined,

  /// The file does not exist.
  notFound,

  /// The format cannot be tagged (e.g. Opus, APE) or the file does not parse.
  unsupported,

  /// I/O or other failure; see [FileOpResult.message].
  failed;

  static FileOpError fromWire(Object? raw) => switch (raw) {
    'declined' => declined,
    'not_found' => notFound,
    'unsupported' => unsupported,
    _ => failed,
  };
}

/// Per-file outcome of [MediaFilesPlatform.writeTags] / [MediaFilesPlatform.deleteFilesDetailed].
class FileOpResult {
  const FileOpResult.ok(this.path) : error = null, message = null;

  const FileOpResult.failure(this.path, FileOpError this.error, String this.message);

  factory FileOpResult.fromMap(Object? raw, String fallbackPath) {
    if (raw is! Map) return FileOpResult.failure(fallbackPath, FileOpError.failed, 'malformed result');
    final path = raw['path'] is String ? raw['path'] as String : fallbackPath;
    if (raw['ok'] == true) return FileOpResult.ok(path);
    final message = raw['error'];
    return FileOpResult.failure(path, FileOpError.fromWire(raw['code']), message is String ? message : 'unknown error');
  }

  final String path;
  final FileOpError? error;
  final String? message;

  bool get ok => error == null;

  @override
  String toString() => ok ? 'FileOpResult($path: ok)' : 'FileOpResult($path: ${error!.name}, $message)';
}

/// Tag writing (§10.2) and file deletion through the `oxwald/media_files` channel.
///
/// Android 11+: files the app does not own need consent: each call shows ONE system dialog
/// (`MediaStore.createWriteRequest` / `createDeleteRequest`) for the whole batch, so the UI should send a whole
/// selection at once. Android ≤ 10 (or with "All files access") writes in place. Calls throw [PlatformException] only
/// for whole-batch failures: `no_activity`, `busy` (a dialog is already open), `consent_failed`, `bad_args`.
class MediaFilesPlatform {
  MediaFilesPlatform({MethodChannel? channel}) : _channel = channel ?? const MethodChannel(channelName);

  static const channelName = 'oxwald/media_files';

  final MethodChannel _channel;

  /// One result per edit, in order. MediaStore is rescanned for the written files.
  Future<List<FileOpResult>> writeTags(List<TagEdit> edits) async {
    if (edits.isEmpty) return const [];
    final raw = await _channel.invokeListMethod<Object?>('writeTags', {
      'edits': [for (final e in edits) e.toMap()],
    });
    return _results(raw, [for (final e in edits) e.path]);
  }

  /// One result per path, in order; a file that is already gone counts as deleted.
  Future<List<FileOpResult>> deleteFilesDetailed(List<String> paths) async {
    if (paths.isEmpty) return const [];
    final raw = await _channel.invokeListMethod<Object?>('deleteFiles', {'paths': paths});
    return _results(raw, paths);
  }

  /// The paths that are gone afterwards (deleted now or already absent); declined or failed files are left out.
  /// Same contract as the app's `FileDeleter.delete`. Whole-batch failures (no activity…) also yield none.
  Future<Set<String>> delete(List<String> paths) async {
    try {
      return {
        for (final r in await deleteFilesDetailed(paths))
          if (r.ok) r.path,
      };
    } on PlatformException {
      return const {};
    }
  }

  /// MediaStore content URIs (`content://media/external/audio/media/<id>`) of the [paths] it indexes.
  Future<Map<String, String>> resolveUris(List<String> paths) async {
    if (paths.isEmpty) return const {};
    final raw = await _channel.invokeMapMethod<String, String>('resolveUris', {'paths': paths});
    return raw ?? const {};
  }

  /// Commits a downloaded audio file at [sourcePath] into the device Music collection under [relativeDir]
  /// (e.g. `Music/OxwaldPlayer/Artist/Album`) as [fileName].
  ///
  /// Uses MediaStore (`IS_PENDING`) on Android 10+ (API 29+) and direct copy + MediaScanner on API 26–28.
  /// Returns the saved file path (or content URI fallback), or throws [PlatformException] on error.
  Future<String?> saveDownloadedAudio({
    required String sourcePath,
    required String relativeDir,
    required String fileName,
    String? mimeType,
  }) => _channel.invokeMethod<String>('saveDownloadedAudio', {
    'sourcePath': sourcePath,
    'relativeDir': relativeDir,
    'fileName': fileName,
    'mimeType': ?mimeType,
  });

  static List<FileOpResult> _results(List<Object?>? raw, List<String> paths) => [
    for (var i = 0; i < paths.length; i++)
      raw != null && i < raw.length
          ? FileOpResult.fromMap(raw[i], paths[i])
          : FileOpResult.failure(paths[i], FileOpError.failed, 'no result'),
  ];
}
