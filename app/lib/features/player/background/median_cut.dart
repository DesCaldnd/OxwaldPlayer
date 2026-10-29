import 'dart:typed_data';
import 'dart:ui';

/// Median-cut palette of an RGBA8888 image (pure; feed it a downscaled image, ~48 px wide is plenty).
///
/// Pixels with alpha below [alphaMin] are ignored. Returns up to [count] colours ordered by population (largest
/// first); fewer when the image has fewer distinct regions; empty for an empty/transparent image.
List<Color> medianCutPalette(
  Uint8List rgba, {
  required int width,
  required int height,
  int count = 5,
  int alphaMin = 128,
}) {
  assert(rgba.length >= width * height * 4, 'buffer too small');
  final px = <int>[];
  for (var i = 0; i < width * height; i++) {
    final o = i * 4;
    if (rgba[o + 3] < alphaMin) continue;
    px.add((rgba[o] << 16) | (rgba[o + 1] << 8) | rgba[o + 2]);
  }
  if (px.isEmpty || count <= 0) return const [];
  var boxes = <List<int>>[px];
  while (boxes.length < count) {
    var bestI = -1;
    var bestScore = 0;
    for (var i = 0; i < boxes.length; i++) {
      final score = _range(boxes[i]).$2 * boxes[i].length;
      if (score > bestScore) {
        bestScore = score;
        bestI = i;
      }
    }
    if (bestI < 0) break;
    final box = boxes[bestI];
    final shift = _range(box).$1;
    box.sort((a, b) => ((a >> shift) & 0xFF).compareTo((b >> shift) & 0xFF));
    final mid = _splitIndex(box, shift);
    boxes = [...boxes]
      ..[bestI] = box.sublist(0, mid)
      ..add(box.sublist(mid));
  }
  boxes.sort((a, b) => b.length.compareTo(a.length));
  return [for (final b in boxes) _average(b)];
}

/// Index nearest to the median where the sorted channel value changes, so that flat colours are not cut in half.
int _splitIndex(List<int> sorted, int shift) {
  int v(int i) => (sorted[i] >> shift) & 0xFF;
  final mid = sorted.length ~/ 2;
  for (var d = 0; d < sorted.length; d++) {
    if (mid + d < sorted.length && mid + d > 0 && v(mid + d) != v(mid + d - 1)) return mid + d;
    if (mid - d > 0 && mid - d < sorted.length && v(mid - d) != v(mid - d - 1)) return mid - d;
  }
  return mid;
}

/// (bit shift of the channel with the widest spread, that spread).
(int, int) _range(List<int> box) {
  var rMin = 255, rMax = 0, gMin = 255, gMax = 0, bMin = 255, bMax = 0;
  for (final p in box) {
    final r = p >> 16, g = (p >> 8) & 0xFF, b = p & 0xFF;
    if (r < rMin) rMin = r;
    if (r > rMax) rMax = r;
    if (g < gMin) gMin = g;
    if (g > gMax) gMax = g;
    if (b < bMin) bMin = b;
    if (b > bMax) bMax = b;
  }
  final rr = rMax - rMin, gr = gMax - gMin, br = bMax - bMin;
  if (rr >= gr && rr >= br) return (16, rr);
  return gr >= br ? (8, gr) : (0, br);
}

Color _average(List<int> box) {
  var r = 0, g = 0, b = 0;
  for (final p in box) {
    r += p >> 16;
    g += (p >> 8) & 0xFF;
    b += p & 0xFF;
  }
  final n = box.length;
  return Color.fromARGB(255, (r / n).round(), (g / n).round(), (b / n).round());
}

/// Decodes encoded cover bytes (jpeg/png/webp) at a tiny size and returns its [medianCutPalette]; empty on decode
/// failure.
Future<List<Color>> coverColorsFromBytes(Uint8List encoded, {int count = 5, int sampleWidth = 48}) async {
  try {
    final codec = await instantiateImageCodec(encoded, targetWidth: sampleWidth);
    final frame = await codec.getNextFrame();
    final data = await frame.image.toByteData();
    final w = frame.image.width, h = frame.image.height;
    frame.image.dispose();
    codec.dispose();
    if (data == null) return const [];
    return medianCutPalette(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      width: w,
      height: h,
      count: count,
    );
  } on Exception {
    return const [];
  }
}
