import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:oxwald_ml/oxwald_ml.dart';
import 'package:oxwald_ml/src/mel/dart_mel_frontend.dart' show RealFft;
import 'package:test/test.dart';

import 'mel_fixtures.dart';

/// Build it with `tool/build_native.sh --host` (or `cmake -S native -B native/build-host && cmake --build ...`).
final NativeMelFrontend? native = NativeMelFrontend.tryLoad();
final String? skipNative = native == null ? 'liboxw_native not built (run tool/build_native.sh --host)' : null;

Float32List sine(int rate, double hz, double seconds, {double amp = 1, int channels = 1}) {
  final n = (rate * seconds).round();
  final x = Float32List(n * channels);
  for (var i = 0; i < n; i++) {
    for (var c = 0; c < channels; c++) {
      x[i * channels + c] = amp * math.sin(2 * math.pi * hz * i / rate);
    }
  }
  return x;
}

/// Max error of a 16 kHz signal vs the ideal sine, skipping 400 samples at both ends.
double sineError(Float32List y, double hz, double amp) {
  var err = 0.0;
  for (var i = 400; i + 400 < y.length; i++) {
    err = math.max(err, (y[i] - amp * math.sin(2 * math.pi * hz * i / 16000)).abs());
  }
  return err;
}

void main() {
  final fixtures = loadMelFixtures();

  group('fixtures', () {
    test('20 signals regenerate like the Python generator', () {
      expect(fixtures, hasLength(20));
      for (final f in fixtures) {
        var s = 0.0, s2 = 0.0;
        for (final v in f.signal) {
          s += v;
          s2 += v * v;
        }
        expect(s, closeTo(f.inputSum, 1e-6 * (1 + f.inputSumSq)), reason: f.name);
        expect(s2, closeTo(f.inputSumSq, 1e-6 * (1 + f.inputSumSq)), reason: f.name);
        expect(f.reference.length, f.frames * 96, reason: f.name);
        // Recorded by the generator: the NumPy reference itself is within 1e-3 of Essentia.
        expect(f.essentiaDiff, lessThan(1e-3), reason: f.name);
      }
    });

    test('Dart front-end matches the NumPy reference (< 1e-3)', () {
      const dart = DartMelFrontend();
      var worst = 0.0;
      for (final f in fixtures) {
        final d = maxAbsDiff(dart.logMel(f.signal), f.reference);
        expect(d, lessThan(1e-3), reason: f.name);
        worst = math.max(worst, d);
      }
      printOnFailure('dart worst $worst');
      expect(worst, lessThan(1e-5));
    });

    test('native front-end matches the NumPy reference (< 1e-3) and the Dart one', () {
      const dart = DartMelFrontend();
      var worst = 0.0, worstDart = 0.0;
      for (final f in fixtures) {
        final mel = native!.logMel(f.signal);
        final d = maxAbsDiff(mel, f.reference);
        expect(d, lessThan(1e-3), reason: f.name);
        worst = math.max(worst, d);
        worstDart = math.max(worstDart, maxAbsDiff(mel, dart.logMel(f.signal)));
      }
      printOnFailure('native worst $worst, vs dart $worstDart');
      expect(worst, lessThan(1e-5));
      expect(worstDart, lessThan(1e-5));
    }, skip: skipNative);
  });

  final backends = <String, MelFrontend? Function()>{'dart': () => const DartMelFrontend(), 'native': () => native};
  for (final entry in backends.entries) {
    group('${entry.key} backend', () {
      late MelFrontend fe;
      setUp(() => fe = entry.value()!);
      final skip = entry.key == 'native' ? skipNative : null;

      test('backend name', () => expect(fe.backend, entry.key), skip: skip);

      test('frameCount', () {
        expect(fe.frameCount(0), 1);
        expect(fe.frameCount(1), 2);
        expect(fe.frameCount(256), 2);
        expect(fe.frameCount(257), 3);
        expect(fe.frameCount(160000), 626);
        expect(() => fe.frameCount(-1), throwsArgumentError);
      }, skip: skip);

      test('logMel shape, silence and empty input', () {
        expect(fe.logMel(Float32List(160000)).length, 626 * 96);
        expect(fe.logMel(Float32List(1000)).every((v) => v == 0), isTrue);
        expect(fe.logMel(Float32List(0)), Float32List(96));
      }, skip: skip);

      test('patches: counts and contents', () {
        expect(fe.patchCount(626, PatchSpec.effnet), 9);
        expect(fe.patchCount(626, PatchSpec.musicnn), 5);
        expect(fe.patchCount(127, PatchSpec.effnet), 0);
        expect(fe.patchCount(190, PatchSpec.effnet), 2);
        expect(() => fe.patchCount(-1, PatchSpec.effnet), throwsArgumentError);
        final mel = Float32List.fromList([for (var i = 0; i < 300 * 96; i++) i.toDouble()]);
        final p = fe.patches(mel, PatchSpec.effnet);
        expect(p.length, 3 * 128 * 96);
        for (var k = 0; k < 3; k++) {
          expect(p[(k * 128 + 5) * 96 + 7], mel[(k * 62 + 5) * 96 + 7]);
          expect(p[(k * 128 + 127) * 96 + 95], mel[(k * 62 + 127) * 96 + 95]);
        }
        expect(fe.patches(Float32List(100 * 96), PatchSpec.effnet), isEmpty);
        expect(() => fe.patches(Float32List(97), PatchSpec.effnet), throwsArgumentError);
      }, skip: skip);

      test('toMono16k: passthrough and downmix', () {
        final y = fe.toMono16k(Float32List.fromList([1, 0, 0.5, 0.5, -1, 0.25]), sampleRate: 16000, channels: 2);
        expect(y, [0.5, 0.5, -0.375]);
        expect(fe.toMono16k(Float32List.fromList([0.1, 0.2]), sampleRate: 16000), Float32List.fromList([0.1, 0.2]));
        expect(fe.toMono16k(Float32List(0), sampleRate: 44100), isEmpty);
      }, skip: skip);

      test('toMono16k: band-limited resampling', () {
        final a = fe.toMono16k(sine(44100, 1000, 0.5, amp: 0.8, channels: 2), sampleRate: 44100, channels: 2);
        expect(a.length, 8000);
        expect(sineError(a, 1000, 0.8), lessThan(1e-3));
        final b = fe.toMono16k(sine(8000, 1000, 0.25, amp: 0.9), sampleRate: 8000);
        expect(b.length, 4000);
        expect(sineError(b, 1000, 0.9), lessThan(1e-3));
        // A 12 kHz tone is above the 8 kHz output Nyquist and must vanish.
        final c = fe.toMono16k(sine(48000, 12000, 0.25), sampleRate: 48000);
        expect(sineError(c, 0, 0), lessThan(1e-3));
      }, skip: skip);

      test('toMono16k: invalid arguments', () {
        expect(() => fe.toMono16k(Float32List(4), sampleRate: 0), throwsArgumentError);
        expect(() => fe.toMono16k(Float32List(4), sampleRate: 44100, channels: 0), throwsArgumentError);
        expect(() => fe.toMono16k(Float32List(5), sampleRate: 44100, channels: 2), throwsArgumentError);
      }, skip: skip);

      test('fragments', () {
        expect(fe.fragments(200000), const [
          AudioFragment(45000, 10000),
          AudioFragment(95000, 10000),
          AudioFragment(145000, 10000),
        ]);
        expect(fe.fragments(30000).map((f) => f.startMs), [2500, 10000, 17500]);
        expect(fe.fragments(25000), const [AudioFragment(1250, 10000), AudioFragment(13750, 10000)]);
        expect(fe.fragments(15000), const [AudioFragment(2500, 10000)]);
        expect(fe.fragments(4000), const [AudioFragment(0, 4000)]);
        expect(fe.fragments(0), isEmpty);
        expect(fe.fragments(60000, fragmentMs: 5000).first, const AudioFragment(12500, 5000));
        expect(() => fe.fragments(1000, fragmentMs: 0), throwsArgumentError);
        for (var d = 1; d < 100000; d += 997) {
          for (final f in fe.fragments(d)) {
            expect(f.startMs, greaterThanOrEqualTo(0));
            expect(f.endMs, lessThanOrEqualTo(d));
          }
        }
      }, skip: skip);
    });
  }

  group('native vs dart', () {
    test('resampler outputs agree', () {
      const dart = DartMelFrontend();
      for (final rate in [8000, 22050, 44100, 48000, 44056]) {
        final x = fixtures[19].signal.sublist(0, 6000);
        final a = native!.toMono16k(x, sampleRate: rate, channels: 2);
        final b = dart.toMono16k(x, sampleRate: rate, channels: 2);
        expect(maxAbsDiff(a, b), lessThan(1e-6), reason: '$rate');
      }
    }, skip: skipNative);

    test('native-only error paths', () {
      expect(() => native!.frameCount(0x7fffffffffffffff), throwsArgumentError);
      expect(native!.bindings.abiVersion(), OxwNativeBindings.expectedAbiVersion);
    }, skip: skipNative);
  });

  group('dart helpers', () {
    test('RealFft matches a direct DFT', () {
      final rng = math.Random(1);
      final fft = RealFft(64);
      final x = Float64List.fromList([for (var i = 0; i < 64; i++) rng.nextDouble() - 0.5]);
      final out = Float64List(33);
      fft.powerSpectrum(x, out);
      for (var k = 0; k <= 32; k++) {
        var re = 0.0, im = 0.0;
        for (var i = 0; i < 64; i++) {
          re += x[i] * math.cos(2 * math.pi * k * i / 64);
          im -= x[i] * math.sin(2 * math.pi * k * i / 64);
        }
        expect(out[k], closeTo(re * re + im * im, 1e-9));
      }
    });

    test('resampledLength / fragmentOffsets validation', () {
      expect(resampledLength(44100, 44100), 16000);
      expect(resampledLength(3, 48000), 1);
      expect(() => resampledLength(-1, 44100), throwsArgumentError);
      expect(() => resampledLength(1, 0), throwsArgumentError);
      expect(fragmentOffsets(-1), isEmpty);
      expect(() => fragmentOffsets(1, fragmentMs: -1), throwsArgumentError);
      expect(() => const DartMelFrontend().frameCount(-5), throwsArgumentError);
    });

    test('value types', () {
      expect(PatchSpec.effnet, const PatchSpec(128, 62));
      expect(PatchSpec.effnet.hashCode, const PatchSpec(128, 62).hashCode);
      expect(PatchSpec.musicnn.toString(), 'PatchSpec(187, hop 93)');
      expect(const AudioFragment(1, 2).hashCode, const AudioFragment(1, 2).hashCode);
      expect(const AudioFragment(1, 2).toString(), 'AudioFragment(1 ms, +2 ms)');
      expect(const AudioFragment(1, 2) == const AudioFragment(1, 3), isFalse);
    });
  });

  group('library loading', () {
    test('explicit path and Android use a single candidate', () {
      expect(nativeLibraryCandidates(path: '/x/lib.so'), ['/x/lib.so']);
      expect(nativeLibraryCandidates(isAndroid: true), [oxwNativeLibName]);
    });

    test('host: env var first, then native/build-host in the directory chain', () {
      final tmp = Directory.systemTemp.createTempSync('oxw_ml');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final lib = File('${tmp.path}/native/build-host/$oxwNativeLibName')..createSync(recursive: true);
      final sub = Directory('${tmp.path}/packages/ml')..createSync(recursive: true);
      final c = nativeLibraryCandidates(
        isAndroid: false,
        environment: {oxwNativeLibEnv: '/env/lib.so'},
        startDir: sub.path,
      );
      expect(c.first, '/env/lib.so');
      expect(c, contains(lib.absolute.path));
      expect(nativeLibraryCandidates(isAndroid: false, environment: {oxwNativeLibEnv: ''}, startDir: sub.path), [
        lib.absolute.path,
      ]);
      // A file that is not a shared library cannot be opened.
      expect(tryOpenNativeLibrary([lib.path, '/nonexistent/$oxwNativeLibName']), isNull);
    });

    test('MelFrontend.create falls back to Dart', () {
      expect(MelFrontend.create(libraryPath: '/nonexistent/$oxwNativeLibName').backend, 'dart');
      expect(NativeMelFrontend.tryLoad(path: '/nonexistent.so'), isNull);
    });

    test('MelFrontend.create prefers native', () {
      expect(MelFrontend.create().backend, 'native');
    }, skip: skipNative);
  });
}
