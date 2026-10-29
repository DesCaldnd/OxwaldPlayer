import 'tag_values.dart';
import '../../../domain/tag_editor.dart';

/// Placeholders of a file-name pattern (`%artist% - %title%`).
const Map<String, TagKey> patternTokens = {
  'artist': TagKey.artist,
  'title': TagKey.title,
  'album': TagKey.album,
  'track': TagKey.trackNo,
  'year': TagKey.year,
  'disc': TagKey.discNo,
};

/// «Из имени файла» pattern: placeholders `%artist% %title% %album% %track% %year% %disc%` (any case), literal text
/// elsewhere (runs of whitespace match any whitespace), `%%` is a literal percent sign. The extension is ignored.
class FileNamePattern {
  FileNamePattern._(this.source, this._regex, this.keys);

  final String source;
  final RegExp _regex;

  /// The tag of each capture group, in order.
  final List<TagKey> keys;

  /// Null when [source] has no placeholder at all (nothing to extract).
  static FileNamePattern? tryParse(String source) {
    final regex = StringBuffer('^');
    final keys = <TagKey>[];
    final literal = StringBuffer();
    void flush() {
      if (literal.isEmpty) return;
      final parts = literal.toString().split(RegExp(r'\s+'));
      regex.write(parts.map(RegExp.escape).join(r'\s+'));
      literal.clear();
    }

    var i = 0;
    while (i < source.length) {
      final c = source[i];
      if (c == '%') {
        if (i + 1 < source.length && source[i + 1] == '%') {
          literal.write('%');
          i += 2;
          continue;
        }
        final end = source.indexOf('%', i + 1);
        final key = end < 0 ? null : patternTokens[source.substring(i + 1, end).toLowerCase()];
        if (key != null) {
          flush();
          keys.add(key);
          regex.write(switch (key) {
            TagKey.trackNo => r'(\d{1,3})',
            TagKey.year => r'(\d{4})',
            TagKey.discNo => r'(\d{1,2})',
            _ => '(.+?)',
          });
          i = end + 1;
          continue;
        }
      }
      literal.write(c);
      i++;
    }
    flush();
    if (keys.isEmpty) return null;
    regex.write(r'$');
    return FileNamePattern._(source, RegExp(regex.toString(), caseSensitive: false), keys);
  }

  /// Values extracted from [path]'s file name (String for text tags, int for numbers); null when the name does not
  /// match. Values are trimmed; a placeholder that repeats keeps its last value.
  Map<TagKey, Object?>? match(String path) {
    final m = _regex.firstMatch(baseNameOf(path));
    if (m == null) return null;
    final out = <TagKey, Object?>{};
    for (var g = 0; g < keys.length; g++) {
      final raw = m.group(g + 1)!.trim();
      final key = keys[g];
      out[key] = key.numeric ? int.parse(raw) : raw;
    }
    return out;
  }
}
