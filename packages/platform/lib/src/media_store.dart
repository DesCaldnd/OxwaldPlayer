import 'package:flutter/services.dart';
import 'package:oxwald_library/oxwald_library.dart';

/// One MediaStore audio row: the scanner's [entry] plus MediaStore's own classification flags.
class MediaStoreRow {
  const MediaStoreRow({
    required this.id,
    required this.entry,
    this.isMusic = false,
    this.isAudiobook = false,
    this.isPodcast = false,
  });

  /// Parses the native wire map; null when it has no usable path.
  static MediaStoreRow? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final path = raw['path'];
    if (path is! String || path.isEmpty) return null;
    return MediaStoreRow(
      id: _int(raw['id']),
      entry: MediaStoreEntry(
        path: path,
        size: _int(raw['size']),
        mtimeMs: _int(raw['mtimeMs']),
        durationMs: _int(raw['durationMs']),
        title: _str(raw['title']),
        artist: _str(raw['artist']),
        album: _str(raw['album']),
        mimeType: _str(raw['mimeType']),
      ),
      isMusic: raw['isMusic'] == true,
      isAudiobook: raw['isAudiobook'] == true,
      isPodcast: raw['isPodcast'] == true,
    );
  }

  /// MediaStore `_ID`.
  final int id;
  final MediaStoreEntry entry;
  final bool isMusic;

  /// `IS_AUDIOBOOK` (API 29+; always false below).
  final bool isAudiobook;
  final bool isPodcast;
}

/// One page of [MediaStorePlatform.queryPage].
class MediaStorePage {
  const MediaStorePage({required this.rows, required this.lastId, required this.hasMore});

  factory MediaStorePage.fromMap(Object? raw, {int afterId = 0}) {
    if (raw is! Map) return MediaStorePage(rows: const [], lastId: afterId, hasMore: false);
    final rows = raw['rows'];
    return MediaStorePage(
      rows: rows is List ? rows.map(MediaStoreRow.fromMap).whereType<MediaStoreRow>().toList() : const [],
      lastId: raw['lastId'] is int ? raw['lastId'] as int : afterId,
      hasMore: raw['hasMore'] == true,
    );
  }

  final List<MediaStoreRow> rows;

  /// Pass as `afterId` to get the next page.
  final int lastId;
  final bool hasMore;
}

/// [MediaStorePort] backed by the `oxwald/media_store` channels: every audio row of MediaStore (music, audiobooks,
/// podcasts, ringtones… — the scanner filters by duration), fetched in `_id` pages of [pageSize] rows to stay well
/// under the binder transaction limit.
///
/// Throws [PlatformException] with code `permission` when audio read access is not granted.
class MediaStorePlatform implements MediaStorePort {
  MediaStorePlatform({MethodChannel? methods, EventChannel? changeChannel, this.pageSize = 2000})
    : assert(pageSize > 0),
      _methods = methods ?? const MethodChannel(methodChannelName),
      _changeChannel = changeChannel ?? const EventChannel(changesChannelName);

  static const methodChannelName = 'oxwald/media_store';
  static const changesChannelName = 'oxwald/media_store/changes';

  /// Rows per native call (the plugin clamps to 1..5000).
  final int pageSize;
  final MethodChannel _methods;
  final EventChannel _changeChannel;
  Stream<void>? _changes;

  /// Rows with `_ID > afterId`, ascending.
  Future<MediaStorePage> queryPage({int afterId = 0, int? pageSize}) async {
    final raw = await _methods.invokeMethod<Object?>('queryAudio', {
      'afterId': afterId,
      'pageSize': pageSize ?? this.pageSize,
    });
    return MediaStorePage.fromMap(raw, afterId: afterId);
  }

  /// All rows, page by page.
  Future<List<MediaStoreRow>> listRows() async {
    final out = <MediaStoreRow>[];
    var afterId = 0;
    while (true) {
      final page = await queryPage(afterId: afterId);
      out.addAll(page.rows);
      // A page that does not advance would loop forever; treat it as the end.
      if (!page.hasMore || page.lastId <= afterId) return out;
      afterId = page.lastId;
    }
  }

  @override
  Future<List<MediaStoreEntry>> listAudio() async => [for (final r in await listRows()) r.entry];

  /// One event per ContentObserver notification (bursty; the scanner debounces). The observer is registered while
  /// the stream has listeners.
  @override
  Stream<void> get changes => _changes ??= _changeChannel.receiveBroadcastStream().map((_) {});
}

int _int(Object? v) => v is int ? v : (v is num ? v.toInt() : 0);

String? _str(Object? v) => v is String && v.isNotEmpty ? v : null;
