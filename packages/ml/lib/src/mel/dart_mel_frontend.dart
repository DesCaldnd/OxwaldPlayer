import 'dart:math' as math;
import 'dart:typed_data';

import 'mel_frontend.dart';

const int _frame = MelFrontend.frameSize;
const int _hop = MelFrontend.hopSize;
const int _bands = MelFrontend.bands;
const int _bins = _frame ~/ 2 + 1;

/// Pure-Dart implementation of [MelFrontend], numerically equivalent to `liboxw_native`
/// (same algorithms, double precision; differences are ~1e-6). Used as the reference in tests and as
/// a fallback when the native library is unavailable (about 10× slower).
final class DartMelFrontend implements MelFrontend {
  const DartMelFrontend();

  @override
  String get backend => 'dart';

  @override
  int frameCount(int samples) {
    if (samples < 0) throw ArgumentError.value(samples, 'samples', 'must be >= 0');
    return (samples + 2 * _hop - 1) ~/ _hop;
  }

  @override
  Float32List logMel(Float32List samples) {
    final n = samples.length;
    final frames = frameCount(n);
    final out = Float32List(frames * _bands);
    final fb = _MelTables.instance;
    final frame = Float32List(_frame); // float32 products, like the reference
    final input = Float64List(_frame);
    final power = Float64List(_bins);
    for (var k = 0; k < frames; k++) {
      final start = k * _hop - _frame ~/ 2;
      for (var i = 0; i < _frame; i++) {
        final s = start + i;
        frame[i] = (s >= 0 && s < n) ? samples[s] * fb.window[i] : 0.0;
      }
      input.setAll(0, frame);
      fb.fft.powerSpectrum(input, power);
      final row = k * _bands;
      for (var b = 0; b < _bands; b++) {
        final w = fb.weights[b];
        final first = fb.firstBin[b];
        var acc = 0.0;
        for (var j = 0; j < w.length; j++) {
          acc += w[j] * power[first + j];
        }
        out[row + b] = math.log(1.0 + 10000.0 * acc) / math.ln10;
      }
    }
    return out;
  }

  @override
  int patchCount(int frames, PatchSpec spec) {
    if (frames < 0) throw ArgumentError.value(frames, 'frames', 'must be >= 0');
    return frames < spec.frames ? 0 : 1 + (frames - spec.frames) ~/ spec.hop;
  }

  @override
  Float32List patches(Float32List mel, PatchSpec spec) {
    final frames = melFrames(mel);
    final count = patchCount(frames, spec);
    final len = spec.frames * _bands;
    final out = Float32List(count * len);
    for (var p = 0; p < count; p++) {
      out.setRange(p * len, (p + 1) * len, mel, p * spec.hop * _bands);
    }
    return out;
  }

  @override
  Float32List toMono16k(Float32List interleaved, {required int sampleRate, int channels = 1}) {
    checkPcmArgs(interleaved, sampleRate, channels);
    final frames = interleaved.length ~/ channels;
    Float32List mono;
    if (channels == 1) {
      mono = interleaved;
    } else {
      mono = Float32List(frames);
      for (var i = 0; i < frames; i++) {
        var s = 0.0;
        for (var c = 0; c < channels; c++) {
          s += interleaved[i * channels + c];
        }
        mono[i] = s / channels;
      }
    }
    final outLen = resampledLength(frames, sampleRate);
    if (sampleRate == MelFrontend.sampleRate) return Float32List.fromList(mono);
    return _SincResampler.instance.resample(mono, sampleRate, outLen);
  }

  @override
  List<AudioFragment> fragments(int durationMs, {int fragmentMs = MelFrontend.fragmentMs}) =>
      fragmentOffsets(durationMs, fragmentMs: fragmentMs);
}

/// Output length of [toMono16k] for [frames] input frames at [sampleRate]: `ceil(frames·16000/rate)`.
int resampledLength(int frames, int sampleRate) {
  if (frames < 0) throw ArgumentError.value(frames, 'frames', 'must be >= 0');
  if (sampleRate <= 0) throw ArgumentError.value(sampleRate, 'sampleRate', 'must be > 0');
  return (frames * MelFrontend.sampleRate + sampleRate - 1) ~/ sampleRate;
}

/// Pure-Dart fragment placement (same rules as `oxw_fragment_offsets`).
List<AudioFragment> fragmentOffsets(int durationMs, {int fragmentMs = MelFrontend.fragmentMs}) {
  if (fragmentMs <= 0) throw ArgumentError.value(fragmentMs, 'fragmentMs', 'must be > 0');
  final d = durationMs, f = fragmentMs;
  int centred(int num, int den) => (d ~/ den * num + (d % den) * num ~/ den - f ~/ 2).clamp(0, d - f);
  if (d <= 0) return const [];
  if (d < f) return [AudioFragment(0, d)];
  if (d < 2 * f) return [AudioFragment(centred(1, 2), f)];
  if (d < 3 * f) return [AudioFragment(centred(1, 4), f), AudioFragment(centred(3, 4), f)];
  return [for (var k = 1; k <= 3; k++) AudioFragment(centred(k, 4), f)];
}

/// Validates the arguments of [MelFrontend.toMono16k].
void checkPcmArgs(Float32List interleaved, int sampleRate, int channels) {
  if (channels <= 0) throw ArgumentError.value(channels, 'channels', 'must be > 0');
  if (sampleRate <= 0) throw ArgumentError.value(sampleRate, 'sampleRate', 'must be > 0');
  if (interleaved.length % channels != 0) {
    throw ArgumentError.value(interleaved.length, 'interleaved.length', 'not a multiple of channels ($channels)');
  }
}

/// Number of frames of a `[frames × 96]` mel buffer (throws if the length is not a multiple of 96).
int melFrames(Float32List mel) {
  if (mel.length % _bands != 0) {
    throw ArgumentError.value(mel.length, 'mel.length', 'not a multiple of $_bands');
  }
  return mel.length ~/ _bands;
}

/// Window, mel filterbank and FFT tables (built once).
final class _MelTables {
  _MelTables._() {
    for (var i = 0; i < _frame; i++) {
      window[i] = 0.5 - 0.5 * math.cos(2 * math.pi * i / (_frame - 1));
    }
    final loMel = _hzToMel(0);
    final hiMel = _hzToMel(MelFrontend.sampleRate / 2);
    const nEdges = _bands + 2;
    final step = (hiMel - loMel) / (nEdges - 1);
    final edges = [for (var i = 0; i < nEdges; i++) _melToHz(i == nEdges - 1 ? hiMel : loMel + i * step)];
    const scale = (MelFrontend.sampleRate / 2) / (_bins - 1);
    for (var b = 0; b < _bands; b++) {
      final lo = edges[b], c = edges[b + 1], hi = edges[b + 2];
      final j0 = (lo / scale).ceil();
      final j1 = math.min(_bins - 1, (hi / scale).floor());
      final norm = (hi - lo) / 2;
      firstBin[b] = j0;
      weights.add(
        Float32List.fromList([
          for (var j = j0; j <= j1; j++)
            (j * scale < c ? (j * scale - lo) / (c - lo) : (hi - j * scale) / (hi - c)) / norm,
        ]),
      );
    }
  }

  static final instance = _MelTables._();

  final window = Float32List(_frame);
  final firstBin = Int32List(_bands);
  final weights = <Float32List>[];
  final fft = RealFft(_frame);

  static final double _logStep = math.log(6.4) / 27.0;

  static double _hzToMel(double hz) => hz < 1000 ? hz * 3 / 200 : 15 + math.log(hz / 1000) / _logStep;

  static double _melToHz(double mel) => mel < 15 ? mel * 200 / 3 : 1000 * math.exp(_logStep * (mel - 15));
}

/// Real FFT of a power-of-two size via one complex FFT of half the size (forward, unscaled).
final class RealFft {
  RealFft(this.size)
    : assert(size >= 4 && size & (size - 1) == 0),
      _m = size ~/ 2,
      _re = Float64List(size ~/ 2),
      _im = Float64List(size ~/ 2),
      _bitrev = Int32List(size ~/ 2),
      _twRe = Float64List(size ~/ 2 + 1),
      _twIm = Float64List(size ~/ 2 + 1) {
    var bits = 0;
    while ((1 << bits) < _m) {
      bits++;
    }
    for (var i = 0; i < _m; i++) {
      var r = 0;
      for (var b = 0; b < bits; b++) {
        r |= ((i >> b) & 1) << (bits - 1 - b);
      }
      _bitrev[i] = r;
    }
    for (var k = 0; k <= _m; k++) {
      final a = -2 * math.pi * k / size;
      _twRe[k] = math.cos(a);
      _twIm[k] = math.sin(a);
    }
  }

  final int size;
  final int _m;
  final Float64List _re, _im, _twRe, _twIm;
  final Int32List _bitrev;

  /// Writes `|X[k]|²`, k = 0..size/2, of the real input [x] (length [size]) into [out].
  void powerSpectrum(Float64List x, Float64List out) {
    final m = _m;
    for (var i = 0; i < m; i++) {
      final r = _bitrev[i];
      _re[r] = x[2 * i];
      _im[r] = x[2 * i + 1];
    }
    // Iterative radix-2 complex FFT of size m; the twiddle exp(-2πik/len) = tw[k·size/len].
    for (var len = 2; len <= m; len <<= 1) {
      final half = len >> 1;
      final step = size ~/ len;
      for (var start = 0; start < m; start += len) {
        for (var k = 0; k < half; k++) {
          final wr = _twRe[k * step], wi = _twIm[k * step];
          final a = start + k, b = a + half;
          final tr = wr * _re[b] - wi * _im[b];
          final ti = wr * _im[b] + wi * _re[b];
          _re[b] = _re[a] - tr;
          _im[b] = _im[a] - ti;
          _re[a] += tr;
          _im[a] += ti;
        }
      }
    }
    // Split: E = (Z[k] + conj Z[m-k]) / 2, O = (Z[k] - conj Z[m-k]) / 2i, X = E + W^k O.
    for (var k = 0; k <= m; k++) {
      final ka = k == m ? 0 : k;
      final kb = (m - k) % m;
      final ar = _re[ka], ai = _im[ka];
      final br = _re[kb], bi = -_im[kb];
      final er = 0.5 * (ar + br), ei = 0.5 * (ai + bi);
      final or = 0.5 * (ai - bi), oi = -0.5 * (ar - br);
      final xr = er + _twRe[k] * or - _twIm[k] * oi;
      final xi = ei + _twRe[k] * oi + _twIm[k] * or;
      out[k] = xr * xr + xi * xi;
    }
  }
}

/// Kaiser-windowed sinc resampler identical to `native/src/resample.cpp`.
final class _SincResampler {
  _SincResampler._() {
    final i0b = _besselI0(_beta);
    for (var i = 0; i < table.length; i++) {
      final u = i / _phases;
      if (u >= _zeroCrossings) break;
      final r = u / _zeroCrossings;
      final win = _besselI0(_beta * math.sqrt(1 - r * r)) / i0b;
      final sinc = i == 0 ? 1.0 : math.sin(math.pi * u) / (math.pi * u);
      table[i] = sinc * win;
    }
  }

  static final instance = _SincResampler._();

  static const _zeroCrossings = 32;
  static const _phases = 512;
  static const _rolloff = 0.92;
  static const _beta = 8.6;
  static const _maxTableSize = 1 << 18;

  final table = Float64List(_zeroCrossings * _phases + 2);

  static double _besselI0(double x) {
    var sum = 1.0, term = 1.0;
    final q = x * x / 4;
    for (var k = 1; k < 200; k++) {
      term *= q / (k * k);
      sum += term;
      if (term < sum * 1e-17) break;
    }
    return sum;
  }

  Float32List resample(Float32List mono, int rate, int outLen) {
    const outRate = MelFrontend.sampleRate;
    final n = mono.length;
    final ratio = outRate / rate;
    final fc = 0.5 * _rolloff * (ratio < 1 ? ratio : 1.0);
    final gain = 2 * fc;
    final halfWidth = _zeroCrossings / (2 * fc);
    final width = (2 * halfWidth).floor() + 2;
    // Same polyphase scheme as native/src/resample.cpp (identical arithmetic).
    final g = _gcd(rate, outRate);
    final phases = outRate ~/ g;
    final precompute = phases * width <= _maxTableSize;
    final coefs = Float64List(precompute ? phases * width : width);
    final kmins = Int64List(precompute ? phases : 1);
    final counts = Int64List(kmins.length);
    void fill(int rem, int offset, int slot) {
      final frac = rem / outRate;
      final kmin = (frac - halfWidth).ceil();
      final count = (frac + halfWidth).floor() - kmin + 1;
      kmins[slot] = kmin;
      counts[slot] = count;
      for (var k = 0; k < count; k++) {
        coefs[offset + k] = _kernel(2 * fc * (frac - (kmin + k)));
      }
    }

    if (precompute) {
      for (var p = 0; p < phases; p++) {
        fill(p * g, p * width, p);
      }
    }
    final out = Float32List(outLen);
    for (var i = 0; i < outLen; i++) {
      final num = i * rate;
      final whole = num ~/ outRate;
      final rem = num % outRate;
      var slot = 0, offset = 0;
      if (precompute) {
        slot = rem ~/ g;
        offset = slot * width;
      } else {
        fill(rem, 0, 0);
      }
      final base = whole + kmins[slot];
      final k0 = base < 0 ? -base : 0;
      final k1 = math.min(counts[slot], n - base);
      var acc = 0.0;
      for (var k = k0; k < k1; k++) {
        acc += mono[base + k] * coefs[offset + k];
      }
      out[i] = acc * gain;
    }
    return out;
  }

  double _kernel(double u) {
    u = u.abs() * _phases;
    final idx = u.toInt();
    if (idx + 1 >= table.length) return 0.0;
    final f = u - idx;
    return table[idx] + f * (table[idx + 1] - table[idx]);
  }

  static int _gcd(int a, int b) {
    while (b != 0) {
      final t = a % b;
      a = b;
      b = t;
    }
    return a;
  }
}
