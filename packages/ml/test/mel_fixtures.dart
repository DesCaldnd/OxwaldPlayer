// Loads test/fixtures/mel (written by tool/gen_mel_fixtures.py) and regenerates the input signals
// from their recipes exactly like the Python generator does.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

const _dir = 'test/fixtures/mel';
const _sr = 16000;

final class MelFixture {
  MelFixture(this.name, this.signal, this.reference, this.frames, this.inputSum, this.inputSumSq, this.essentiaDiff);

  final String name;
  final Float32List signal;
  final Float32List reference; // NumPy log-mel [frames × 96]
  final int frames;
  final double inputSum, inputSumSq, essentiaDiff;
}

List<MelFixture> loadMelFixtures() {
  final manifest = jsonDecode(File('$_dir/fixtures.json').readAsStringSync()) as Map<String, dynamic>;
  return [
    for (final e in (manifest['signals'] as List<dynamic>).cast<Map<String, dynamic>>())
      MelFixture(
        e['name'] as String,
        generateSignal(e['n'] as int, (e['components'] as List<dynamic>).cast<List<dynamic>>(), e['clip'] as num?),
        _readF32('$_dir/${e['file']}'),
        e['frames'] as int,
        (e['input_sum'] as num).toDouble(),
        (e['input_sumsq'] as num).toDouble(),
        (e['essentia_max_abs_diff'] as num).toDouble(),
      ),
  ];
}

Float32List _readF32(String path) {
  final bytes = File(path).readAsBytesSync();
  final data = ByteData.sublistView(bytes);
  return Float32List.fromList([for (var i = 0; i < bytes.length ~/ 4; i++) data.getFloat32(4 * i, Endian.little)]);
}

/// Same xorshift32 as the Python generator.
final class XorShift32 {
  XorShift32(int seed) : _s = (seed & 0xFFFFFFFF) == 0 ? 0x9E3779B9 : seed & 0xFFFFFFFF;

  int _s;

  double next() {
    var s = _s;
    s ^= (s << 13) & 0xFFFFFFFF;
    s ^= s >> 17;
    s ^= (s << 5) & 0xFFFFFFFF;
    _s = s;
    return (s >> 8) / 16777216.0;
  }
}

Float32List generateSignal(int n, List<List<dynamic>> components, num? clip) {
  final x = Float64List(n);
  for (final c in components) {
    double d(int i) => (c[i] as num).toDouble();
    final kind = c[0] as String;
    final dur = n / _sr;
    XorShift32? rng;
    if (kind == 'uniform' || kind == 'gauss') rng = XorShift32(c[2] as int);
    for (var i = 0; i < n; i++) {
      final t = i / _sr;
      final double v;
      switch (kind) {
        case 'sine':
          v = d(2) * math.sin(2 * math.pi * d(1) * t);
        case 'chirp_lin':
          v = d(3) * math.sin(2 * math.pi * (d(1) * t + (d(2) - d(1)) * t * t / (2 * dur)));
        case 'chirp_log':
          final k = math.log(d(2) / d(1));
          v = d(3) * math.sin(2 * math.pi * d(1) * dur / k * (math.exp(t * k / dur) - 1.0));
        case 'am':
          v = d(4) * math.sin(2 * math.pi * d(1) * t) * (1.0 + d(3) * math.sin(2 * math.pi * d(2) * t)) / (1.0 + d(3));
        case 'uniform':
          v = d(1) * (2.0 * rng!.next() - 1.0);
        case 'gauss':
          v = d(1) * (rng!.next() + rng.next() + rng.next() + rng.next() - 2.0);
        case 'square':
          final p = c[1] as int;
          v = i % p < p ~/ 2 ? d(2) : -d(2);
        case 'impulses':
          v = i % (c[1] as int) == c[2] as int ? d(3) : 0.0;
        case 'dc':
          v = d(1);
        default:
          throw ArgumentError(kind);
      }
      x[i] = x[i] + v;
    }
  }
  if (clip != null) {
    for (var i = 0; i < n; i++) {
      x[i] = x[i].clamp(-clip.toDouble(), clip.toDouble());
    }
  }
  return Float32List.fromList(x);
}

double maxAbsDiff(Float32List a, Float32List b) {
  if (a.length != b.length) throw ArgumentError('length ${a.length} != ${b.length}');
  var m = 0.0;
  for (var i = 0; i < a.length; i++) {
    m = math.max(m, (a[i] - b[i]).abs());
  }
  return m;
}
