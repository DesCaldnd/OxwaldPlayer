/// Path helpers for the scanner (POSIX-style, Android paths). Pure Dart.
library;

/// Normalizes paths so that the same file found by MediaStore and by a
/// directory walk compares equal (§3.1 dedupe).
///
/// * backslashes become `/`, duplicate slashes collapse, `.`/`..` resolve,
///   trailing slash is dropped;
/// * well-known aliases of the primary storage (`/sdcard`, `/storage/self/primary`,
///   `/mnt/sdcard`) map to `/storage/emulated/0`.
class PathNormalizer {
  const PathNormalizer({this.aliases = defaultAliases});

  /// Alias prefix → canonical prefix. Matched on whole path segments.
  final Map<String, String> aliases;

  static const defaultAliases = {
    '/sdcard': '/storage/emulated/0',
    '/mnt/sdcard': '/storage/emulated/0',
    '/storage/self/primary': '/storage/emulated/0',
  };

  String normalize(String path) {
    final parts = <String>[];
    for (final seg in path.replaceAll(r'\', '/').split('/')) {
      if (seg.isEmpty || seg == '.') continue;
      if (seg == '..') {
        if (parts.isNotEmpty) parts.removeLast();
        continue;
      }
      parts.add(seg);
    }
    var out = '/${parts.join('/')}';
    for (final MapEntry(key: alias, value: canonical) in aliases.entries) {
      if (isSameOrUnder(out, alias)) {
        out = canonical + out.substring(alias.length);
        break;
      }
    }
    return out;
  }
}

/// True when [path] equals [prefix] or lies under it, matching whole segments:
/// `/a/b` covers `/a/b/c.mp3` but not `/a/bc/x.mp3`. Both must be normalized.
bool isSameOrUnder(String path, String prefix) {
  if (prefix == '/') return path.startsWith('/');
  if (!path.startsWith(prefix)) return false;
  return path.length == prefix.length || path.codeUnitAt(prefix.length) == 0x2F;
}

/// Parent directory of a normalized path (`/` for top-level entries).
String parentDir(String path) {
  final i = path.lastIndexOf('/');
  return i <= 0 ? '/' : path.substring(0, i);
}

/// Last path segment.
String baseName(String path) => path.substring(path.lastIndexOf('/') + 1);

/// Lower-case extension without the dot, or '' when there is none.
String extensionOf(String path) {
  final name = baseName(path);
  final i = name.lastIndexOf('.');
  return i <= 0 ? '' : name.substring(i + 1).toLowerCase();
}

/// File name without its extension.
String stem(String path) {
  final name = baseName(path);
  final i = name.lastIndexOf('.');
  return i <= 0 ? name : name.substring(0, i);
}
