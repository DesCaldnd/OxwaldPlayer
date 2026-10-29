/// Supported formats (§3.2).
library;

import 'scan_paths.dart';

/// Which decoder plays a format.
enum DecoderEngine {
  /// Media3 ExoPlayer built-in extractors/decoders.
  exoPlayer,

  /// The FFmpeg extension decoder.
  ffmpeg,

  /// Protected content: listed in the library but not playable.
  none,
}

/// What the scanner does with a file, decided by its extension.
enum FileCategory { audio, playlist, other }

/// Extension tables of §3.2.
abstract final class AudioFormats {
  /// Played by ExoPlayer itself.
  static const exoPlayerExtensions = {'mp3', 'aac', 'm4a', 'flac', 'ogg', 'opus', 'wav', 'amr', 'mka', 'm4b'};

  /// Played through the FFmpeg extension. (ALAC lives in `.m4a`; see [engineFor].)
  static const ffmpegExtensions = {
    'ape', 'wv', 'wma', 'ac3', 'eac3', 'dts', 'tta', 'aiff', 'aif', 'dsf', 'dff', 'mpc', //
  };

  /// DRM-protected iTunes files: shown but not playable.
  static const drmExtensions = {'m4p'};

  /// Playlists are not tracks; their paths are collected for later import.
  static const playlistExtensions = {'m3u', 'm3u8'};

  /// Codec names (as reported by a tag reader) that need FFmpeg even inside
  /// an ExoPlayer container.
  static const ffmpegCodecs = {'alac', 'ape', 'wavpack', 'wma', 'ac3', 'eac3', 'dts', 'tta', 'dsd', 'mpc'};

  /// External cover file names (compared case-insensitively), by priority.
  static const coverFileNames = ['cover.jpg', 'folder.jpg', 'front.jpg'];

  static Set<String> get audioExtensions => {...exoPlayerExtensions, ...ffmpegExtensions, ...drmExtensions};

  static FileCategory categorize(String path) {
    final ext = extensionOf(path);
    if (playlistExtensions.contains(ext)) return FileCategory.playlist;
    if (exoPlayerExtensions.contains(ext) || ffmpegExtensions.contains(ext) || drmExtensions.contains(ext)) {
      return FileCategory.audio;
    }
    return FileCategory.other;
  }

  static bool isDrmProtected(String path) => drmExtensions.contains(extensionOf(path));

  /// Decoder for a file; [codec] (from the tag reader) refines containers such
  /// as `.m4a` holding ALAC.
  static DecoderEngine engineFor(String path, {String? codec}) {
    final ext = extensionOf(path);
    if (drmExtensions.contains(ext)) return DecoderEngine.none;
    if (ffmpegExtensions.contains(ext)) return DecoderEngine.ffmpeg;
    if (codec != null && ffmpegCodecs.contains(codec.toLowerCase())) return DecoderEngine.ffmpeg;
    return DecoderEngine.exoPlayer;
  }

  /// Picks the external cover among the [fileNames] of a track's folder,
  /// honouring [coverFileNames] priority. Returns the matching name as found.
  static String? pickCover(Iterable<String> fileNames) {
    final byLower = <String, String>{};
    for (final n in fileNames) {
      byLower.putIfAbsent(n.toLowerCase(), () => n);
    }
    for (final c in coverFileNames) {
      final hit = byLower[c];
      if (hit != null) return hit;
    }
    return null;
  }
}
