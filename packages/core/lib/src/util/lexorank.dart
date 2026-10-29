/// Fractional string indices for ordered lists (§12: `pos` fields).
///
/// Keys use base-36 digits `0-9a-z`; lexicographic order equals list order.
/// [between] returns a key strictly between two keys without renumbering.
abstract final class LexoRank {
  static const _digits = '0123456789abcdefghijklmnopqrstuvwxyz';
  static const _base = 36;

  static int _val(String s, int i) => i < s.length ? _digits.indexOf(s[i]) : 0;

  /// Key strictly between [a] and [b]. Null means open bound.
  static String between(String? a, String? b) {
    final lo = a ?? '';
    if (b != null && lo.compareTo(b) >= 0) {
      throw ArgumentError('a must be < b: "$lo" >= "$b"');
    }
    final buf = StringBuffer();
    var i = 0;
    while (true) {
      final x = _val(lo, i);
      final y = b == null ? _base : (i < b.length ? _val(b, i) : _base);
      if (y - x > 1) {
        buf.write(_digits[(x + y) ~/ 2]);
        return buf.toString();
      }
      // Not enough room at this digit: copy lower digit and go deeper.
      buf.write(_digits[x]);
      if (y - x == 1) {
        // Upper bound no longer constrains deeper digits.
        return buf.toString() + _afterOnly(lo, i + 1);
      }
      i++;
    }
  }

  static String _afterOnly(String lo, int from) {
    final buf = StringBuffer();
    var i = from;
    while (true) {
      final x = _val(lo, i);
      if (_base - x > 1) {
        buf.write(_digits[(x + _base) ~/ 2]);
        return buf.toString();
      }
      buf.write(_digits[x]);
      i++;
    }
  }

  /// [n] evenly spread initial keys.
  static List<String> initial(int n) {
    final out = <String>[];
    String? prev;
    for (var k = 0; k < n; k++) {
      prev = between(prev, null);
      out.add(prev);
    }
    return out;
  }
}
