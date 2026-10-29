/// Natural ("human") string comparison: "Глава 2" < "Глава 10" (§4.1).
int naturalCompare(String a, String b) {
  final ra = _chunks(a.toLowerCase());
  final rb = _chunks(b.toLowerCase());
  for (var i = 0; i < ra.length && i < rb.length; i++) {
    final x = ra[i], y = rb[i];
    final nx = int.tryParse(x), ny = int.tryParse(y);
    int c;
    if (nx != null && ny != null) {
      c = nx.compareTo(ny);
      if (c == 0) c = x.length.compareTo(y.length);
    } else {
      c = x.compareTo(y);
    }
    if (c != 0) return c;
  }
  return ra.length.compareTo(rb.length);
}

final _re = RegExp(r'\d+|\D+');
List<String> _chunks(String s) => _re.allMatches(s).map((m) => m.group(0)!).toList();
