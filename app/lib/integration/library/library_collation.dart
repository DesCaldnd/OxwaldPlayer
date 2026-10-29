/// Russian-friendly library collation (§3.3, design 00 fast-scroll index):
/// `#` (digits, punctuation, symbols) → А–Я → A–Z → other scripts.
/// Case-insensitive, `ё` = `е`, common Latin diacritics fold to the base
/// letter (`é` = `e`). Leading whitespace is ignored, like `indexLetter`.
///
/// Comparison works on precomputed sort keys (plain strings compared by code
/// unit), so sorting 20 000 titles costs one key build per distinct string.
library;

// Key code units. ASCII non-letters keep their code (< 0x80), so space <
// digits < punctuation, and all of them sort before any letter.
const _symbol = 0x0800; // prefix of non-ASCII, uncased characters (symbols, CJK…)
const _cyrillic = 0x1000; // а..я → 0x1000.., other Cyrillic letters after я
const _latin = 0x2000; // a..z
const _otherLetter = 0x3000; // prefix of cased letters of other scripts

/// Latin-1 / Latin Extended-A letters folded to ASCII base letters.
const Map<int, String> _latinFold = {
  0xE0: 'a', 0xE1: 'a', 0xE2: 'a', 0xE3: 'a', 0xE4: 'a', 0xE5: 'a', 0xE6: 'ae', //
  0xE7: 'c', 0xE8: 'e', 0xE9: 'e', 0xEA: 'e', 0xEB: 'e', 0xEC: 'i', 0xED: 'i', //
  0xEE: 'i', 0xEF: 'i', 0xF0: 'd', 0xF1: 'n', 0xF2: 'o', 0xF3: 'o', 0xF4: 'o', //
  0xF5: 'o', 0xF6: 'o', 0xF8: 'o', 0xF9: 'u', 0xFA: 'u', 0xFB: 'u', 0xFC: 'u', //
  0xFD: 'y', 0xFF: 'y', 0xDF: 'ss', 0x101: 'a', 0x103: 'a', 0x105: 'a', 0x107: 'c', //
  0x10D: 'c', 0x10F: 'd', 0x111: 'd', 0x113: 'e', 0x117: 'e', 0x119: 'e', 0x11B: 'e', //
  0x11F: 'g', 0x12B: 'i', 0x12F: 'i', 0x131: 'i', 0x142: 'l', 0x144: 'n', 0x148: 'n', //
  0x14D: 'o', 0x151: 'o', 0x153: 'oe', 0x159: 'r', 0x15B: 's', 0x15F: 's', 0x161: 's', //
  0x163: 't', 0x165: 't', 0x16B: 'u', 0x16F: 'u', 0x171: 'u', 0x17A: 'z', 0x17C: 'z', //
  0x17E: 'z',
};

/// Sort key of [text]: compare keys with [String.compareTo].
String collationKey(String text) {
  final s = text.trimLeft().toLowerCase();
  final out = <int>[];
  for (final c in s.runes) {
    if (c >= 0x61 && c <= 0x7A) {
      out.add(_latin + c - 0x61);
    } else if (c < 0x80) {
      out.add(c);
    } else if (c >= 0x430 && c <= 0x44F) {
      out.add(_cyrillic + c - 0x430);
    } else if (c == 0x451) {
      out.add(_cyrillic + 0x435 - 0x430); // ё = е
    } else if (c >= 0x400 && c <= 0x52F) {
      out.add(_cyrillic + 0x40 + c - 0x400); // і, ї, є, ґ, ў… after я
    } else if (_latinFold[c] case final base?) {
      for (final b in base.codeUnits) {
        out.add(_latin + b - 0x61);
      }
    } else {
      final ch = String.fromCharCode(c);
      out
        ..add(ch.toUpperCase() != ch.toLowerCase() ? _otherLetter : _symbol)
        ..addAll(ch.codeUnits);
    }
  }
  return String.fromCharCodes(out);
}

/// Compares strings by [collationKey], caching keys. Not thread-safe; one
/// instance per repository. The cache is dropped when it exceeds
/// [maxEntries] (a full library re-fills it in one pass).
class LibraryCollator {
  LibraryCollator({this.maxEntries = 200000});

  final int maxEntries;
  final Map<String, String> _keys = {};

  /// Number of cached keys (for tests).
  int get cacheSize => _keys.length;

  /// Cached [collationKey] of [text].
  String key(String text) {
    final cached = _keys[text];
    if (cached != null) return cached;
    if (_keys.length >= maxEntries) _keys.clear();
    return _keys[text] = collationKey(text);
  }

  int compare(String a, String b) => key(a).compareTo(key(b));
}
