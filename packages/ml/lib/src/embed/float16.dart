import 'dart:typed_data';

/// IEEE 754 binary16 ("half") packing for the embedding blobs of the database (`embedding.backbone`,
/// `mood`, `style`): little-endian, 2 bytes per value, round-to-nearest-even, overflow → ±∞, subnormals kept,
/// NaN stays NaN (quiet).
///
/// Precision: 11 significant bits (relative error ≤ 2⁻¹¹ ≈ 4.9e-4 for |x| in [6.1e-5, 65504]).
abstract final class Float16 {
  static final _scratch = ByteData(4);
  static Float32List? _table;

  /// Largest finite half value.
  static const double max = 65504;

  /// Half bit pattern of [value] (rounded to float32 first, then to half with round-to-nearest-even).
  static int toBits(double value) {
    _scratch.setFloat32(0, value);
    final f = _scratch.getUint32(0);
    final sign = (f >> 16) & 0x8000;
    final exp = (f >> 23) & 0xff;
    var mant = f & 0x7fffff;
    if (exp == 0xff) return sign | 0x7c00 | (mant != 0 ? 0x200 | (mant >> 13) : 0);
    final e = exp - 112; // rebias 127 → 15
    if (e >= 0x1f) return sign | 0x7c00;
    if (e <= 0) {
      if (e < -10) return sign; // < 2^-25: rounds to ±0
      mant |= 0x800000;
      final shift = 14 - e;
      var h = mant >> shift;
      final rem = mant & ((1 << shift) - 1), half = 1 << (shift - 1);
      if (rem > half || (rem == half && (h & 1) == 1)) h++;
      return sign | h;
    }
    var h = (e << 10) | (mant >> 13);
    final rem = mant & 0x1fff;
    if (rem > 0x1000 || (rem == 0x1000 && (h & 1) == 1)) h++; // a carry into the exponent is still correct (→ ∞)
    return sign | h;
  }

  /// Value of the half bit pattern [bits] (0…0xFFFF).
  static double fromBits(int bits) => (_table ??= _buildTable())[bits & 0xffff];

  /// Packs [values] into `2·length` bytes, little-endian.
  static Uint8List encode(List<double> values) {
    final out = ByteData(values.length * 2);
    for (var i = 0; i < values.length; i++) {
      out.setUint16(2 * i, toBits(values[i]), Endian.little);
    }
    return out.buffer.asUint8List();
  }

  /// Unpacks a blob written by [encode]; throws [FormatException] for an odd length.
  static Float32List decode(Uint8List bytes) {
    if (bytes.length.isOdd) throw FormatException('float16 blob has odd length ${bytes.length}');
    final table = _table ??= _buildTable();
    final data = ByteData.sublistView(bytes);
    final out = Float32List(bytes.length ~/ 2);
    for (var i = 0; i < out.length; i++) {
      out[i] = table[data.getUint16(2 * i, Endian.little)];
    }
    return out;
  }

  /// `decode(encode(values))`: what a vector looks like after a trip through the database.
  static Float32List roundTrip(List<double> values) => decode(encode(values));

  static Float32List _buildTable() {
    final t = Float32List(65536);
    final bits = Uint32List.view(t.buffer);
    for (var h = 0; h < 65536; h++) {
      final sign = (h & 0x8000) << 16;
      final e = (h >> 10) & 0x1f;
      var m = h & 0x3ff;
      if (e == 0x1f) {
        bits[h] = sign | 0x7f800000 | (m << 13);
      } else if (e != 0) {
        bits[h] = sign | ((e + 112) << 23) | (m << 13);
      } else if (m == 0) {
        bits[h] = sign;
      } else {
        // Subnormal half → normal float: shift the mantissa up until the implicit bit appears.
        var exp = 113;
        while ((m & 0x400) == 0) {
          m <<= 1;
          exp--;
        }
        bits[h] = sign | (exp << 23) | ((m & 0x3ff) << 13);
      }
    }
    return t;
  }
}
