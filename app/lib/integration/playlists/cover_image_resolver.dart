import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import 'db_playlists_repository.dart' show embeddedCoverPrefix;

/// Extracts the embedded picture of an audio file into a cached image file (null when it has none);
/// `TagReaderPlatform.extractCover`.
typedef CoverExtractor = Future<String?> Function(String audioPath);

/// Turns a cover ref into artwork: `embedded:<audio path>` → the extracted (cached) picture, an absolute path → the
/// file, anything else → null.
class CoverImageResolver {
  CoverImageResolver(this._extract);

  final CoverExtractor _extract;
  final Map<String, String?> _done = {};
  final Map<String, Future<String?>> _pending = {};

  /// Usable as `PlaylistCoverResolver`.
  ImageProvider? call(String ref) {
    if (ref.startsWith(embeddedCoverPrefix)) {
      final audio = ref.substring(embeddedCoverPrefix.length);
      if (audio.isEmpty) return null;
      if (_done.containsKey(audio)) {
        final cached = _done[audio];
        return cached == null ? null : FileImage(File(cached));
      }
      return EmbeddedCoverImage(audio, () => extract(audio));
    }
    return ref.startsWith('/') ? FileImage(File(ref)) : null;
  }

  /// Extracted picture path of [audioPath] (cached; failures count as «no cover»).
  Future<String?> extract(String audioPath) {
    if (_done.containsKey(audioPath)) return Future.value(_done[audioPath]);
    return _pending[audioPath] ??= _extract(audioPath).catchError((Object _) => null).then((p) {
      _pending.remove(audioPath);
      return _done[audioPath] = p;
    });
  }
}

/// Image of an embedded picture that is extracted on first use.
@immutable
class EmbeddedCoverImage extends ImageProvider<EmbeddedCoverImage> {
  const EmbeddedCoverImage(this.audioPath, this._extract);

  final String audioPath;
  final Future<String?> Function() _extract;

  @override
  Future<EmbeddedCoverImage> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(EmbeddedCoverImage key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _load(decode), scale: 1);

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    final path = await _extract();
    if (path == null) throw StateError('no embedded cover in $audioPath');
    final bytes = await File(path).readAsBytes();
    return decode(await ui.ImmutableBuffer.fromUint8List(bytes));
  }

  @override
  bool operator ==(Object other) => other is EmbeddedCoverImage && other.audioPath == audioPath;

  @override
  int get hashCode => audioPath.hashCode;
}
