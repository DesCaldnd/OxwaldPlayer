/// Size and time estimate of an export (§11.2.1).
class SizeEstimate {
  const SizeEstimate({required this.metadataBytes, required this.audioBytes, required this.bytesPerSecond});

  /// Catalog, events, playlists, embeddings… (approximate, compressed).
  final int metadataBytes;

  /// Sum of the audio files that would be included (exact).
  final int audioBytes;

  /// Assumed link throughput.
  final int bytesPerSecond;

  int get totalBytes => metadataBytes + audioBytes;

  Duration get duration => Duration(milliseconds: (totalBytes * 1000 / bytesPerSecond).round());

  /// «38,2 ГБ, ~25 мин по Wi-Fi».
  String describe({String link = 'Wi-Fi'}) => '${formatBytesRu(totalBytes)}, ~${formatDurationRu(duration)} по $link';

  /// Rough per-record sizes measured on synthetic libraries.
  static SizeEstimate of({
    required int tracks,
    required int events,
    required int embeddings,
    required int audioBytes,
    int bytesPerSecond = defaultBytesPerSecond,
    int embeddingBytes = 2900,
  }) => SizeEstimate(
    metadataBytes: 4096 + tracks * 120 + events * 14 + embeddings * embeddingBytes,
    audioBytes: audioBytes,
    bytesPerSecond: bytesPerSecond,
  );
}

/// ~200 Mbit/s: a good local Wi-Fi link.
const defaultBytesPerSecond = 25 * 1000 * 1000;

/// «38,2 ГБ», «512 МБ», «12 КБ», «700 Б» (decimal units, as Android shows them).
String formatBytesRu(int bytes) {
  String one(double v, String unit) {
    final s = v >= 100 ? v.round().toString() : v.toStringAsFixed(1).replaceAll('.', ',');
    return '${s.endsWith(',0') ? s.substring(0, s.length - 2) : s} $unit';
  }

  if (bytes >= 1000 * 1000 * 1000) return one(bytes / 1e9, 'ГБ');
  if (bytes >= 1000 * 1000) return one(bytes / 1e6, 'МБ');
  if (bytes >= 1000) return one(bytes / 1e3, 'КБ');
  return '$bytes Б';
}

/// «45 с», «25 мин», «2 ч 5 мин».
String formatDurationRu(Duration d) {
  final s = d.inSeconds;
  if (s < 60) return '$s с';
  final m = (s / 60).round();
  if (m < 90) return '$m мин';
  final h = m ~/ 60, r = m % 60;
  return r == 0 ? '$h ч' : '$h ч $r мин';
}

/// 4812 → «4 812» (U+00A0 separator).
String groupThousands(int n) {
  final s = n.abs().toString();
  final b = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(' ');
    b.write(s[i]);
  }
  return b.toString();
}
