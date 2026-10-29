import 'dart:math' as math;
import 'dart:typed_data';

import 'package:oxwald_ml/oxwald_ml.dart';
import 'package:test/test.dart';

void main() {
  test('known values', () {
    final cases = <double, int>{
      0.0: 0x0000,
      1.0: 0x3c00,
      -2.0: 0xc000,
      0.5: 0x3800,
      65504: 0x7bff,
      65519: 0x7bff, // just below the rounding midpoint to ∞
      65520: 0x7c00, // midpoint rounds to even → ∞
      1e6: 0x7c00,
      double.infinity: 0x7c00,
      double.negativeInfinity: 0xfc00,
      6.103515625e-05: 0x0400, // smallest normal
      5.960464477539063e-08: 0x0001, // 2^-24, smallest subnormal
      2.9802322387695312e-08: 0x0000, // 2^-25: tie → even (0)
      4.470348358154297e-08: 0x0001, // 1.5·2^-25 rounds up
      8.940696716308594e-08: 0x0002, // 1.5·2^-24: tie → even (2)
      1e-10: 0x0000,
      1.0009765625: 0x3c01,
      1.00048828125: 0x3c00, // tie → even
      1.00146484375: 0x3c02, // tie → even (up)
      0.333333333: 0x3555,
    };
    cases.forEach((v, bits) => expect(Float16.toBits(v), bits, reason: '$v'));
    expect(Float16.toBits(-0.0), 0x8000);
    expect(Float16.toBits(-1e-10), 0x8000);
    expect(Float16.toBits(double.nan) & 0x7c00, 0x7c00);
    expect(Float16.toBits(double.nan) & 0x3ff, isNonZero);
    expect(Float16.fromBits(0x7e00).isNaN, isTrue);
    expect(Float16.fromBits(0xfc00), double.negativeInfinity);
    expect(Float16.fromBits(0x0001), math.pow(2, -24));
    expect(Float16.fromBits(0x03ff), 1023 * math.pow(2, -24));
    expect(Float16.fromBits(0x8000).isNegative, isTrue);
  });

  test('every half value round-trips through decode/encode', () {
    final all = ByteData(65536 * 2);
    for (var h = 0; h < 65536; h++) {
      all.setUint16(2 * h, h, Endian.little);
    }
    final values = Float16.decode(all.buffer.asUint8List());
    for (var h = 0; h < 65536; h++) {
      final v = values[h];
      final isNan = (h & 0x7c00) == 0x7c00 && (h & 0x3ff) != 0;
      expect(v.isNaN, isNan);
      if (!isNan) expect(Float16.toBits(v), h, reason: 'bits 0x${h.toRadixString(16)}');
    }
  });

  test('random floats round to the nearest half', () {
    final rnd = math.Random(7);
    final sorted = [for (var h = 0; h < 0x7c00; h++) Float16.fromBits(h)]; // non-negative finite halves, increasing
    for (var k = 0; k < 20000; k++) {
      final mag = math.pow(10, rnd.nextDouble() * 12 - 8).toDouble() * (k.isEven ? 1 : 40);
      final x = (Float32List(1)..[0] = mag)[0];
      final r = Float16.fromBits(Float16.toBits(x));
      if (x >= 65520) {
        expect(r, double.infinity);
        continue;
      }
      // nearest neighbour by binary search
      var lo = 0, hi = sorted.length - 1;
      while (hi - lo > 1) {
        final mid = (lo + hi) >> 1;
        if (sorted[mid] <= x) {
          lo = mid;
        } else {
          hi = mid;
        }
      }
      final best = math.min((sorted[lo] - x).abs(), (sorted[hi] - x).abs());
      expect((r - x).abs(), lessThanOrEqualTo(best), reason: '$x → $r');
      expect(Float16.fromBits(Float16.toBits(-x)), -r);
    }
  });

  test('encode/decode lists, little-endian, odd length rejected', () {
    final b = Float16.encode([1.0, -2.0, 0.1]);
    expect(b, [0x00, 0x3c, 0x00, 0xc0, 0x66, 0x2e]);
    expect(Float16.decode(b), [1.0, -2.0, closeTo(0.1, 5e-5)]);
    expect(Float16.roundTrip([0.25, 3.0]), [0.25, 3.0]);
    expect(Float16.decode(Uint8List(0)), isEmpty);
    expect(() => Float16.decode(Uint8List(3)), throwsFormatException);
    final rnd = math.Random(1);
    final v = [for (var i = 0; i < 1280; i++) rnd.nextDouble() * 4 - 2];
    final rt = Float16.roundTrip(v);
    for (var i = 0; i < v.length; i++) {
      expect(rt[i], closeTo(v[i], v[i].abs() * 4.9e-4 + 1e-7));
    }
  });
}
