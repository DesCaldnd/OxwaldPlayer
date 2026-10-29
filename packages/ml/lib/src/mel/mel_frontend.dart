import 'dart:typed_data';

import '../native/native_mel_frontend.dart';
import 'dart_mel_frontend.dart';

/// Patch geometry of a backbone (frames per patch and hop between patches, both in mel frames).
final class PatchSpec {
  const PatchSpec(this.frames, this.hop) : assert(frames > 0 && hop > 0);

  /// Discogs-EffNet: 128 frames, hop 62.
  static const effnet = PatchSpec(128, 62);

  /// MSD-MusiCNN: 187 frames, hop 93.
  static const musicnn = PatchSpec(187, 93);

  final int frames;
  final int hop;

  @override
  bool operator ==(Object other) => other is PatchSpec && other.frames == frames && other.hop == hop;

  @override
  int get hashCode => Object.hash(frames, hop);

  @override
  String toString() => 'PatchSpec($frames, hop $hop)';
}

/// One analysis fragment of a track, in milliseconds from the start.
final class AudioFragment {
  const AudioFragment(this.startMs, this.lengthMs);

  final int startMs;
  final int lengthMs;

  int get endMs => startMs + lengthMs;

  @override
  bool operator ==(Object other) => other is AudioFragment && other.startMs == startMs && other.lengthMs == lengthMs;

  @override
  int get hashCode => Object.hash(startMs, lengthMs);

  @override
  String toString() => 'AudioFragment($startMs ms, +$lengthMs ms)';
}

/// Log-mel front-end of the mood models (Essentia `TensorflowInputMusiCNN`, docs/ml/MODELS.md):
/// 16 kHz mono → frames of 512 / hop 256 (first frame centred on sample 0) → symmetric Hann →
/// |FFT|² → 96 Slaney mel bands (0–8 kHz, unit_tri) → `log10(1 + 10000·x)`.
///
/// Two interchangeable implementations: [NativeMelFrontend] (C++ via dart:ffi, `liboxw_native`) and
/// [DartMelFrontend] (pure Dart, reference/fallback). They agree to ~1e-6.
abstract interface class MelFrontend {
  static const int sampleRate = 16000;
  static const int frameSize = 512;
  static const int hopSize = 256;
  static const int bands = 96;

  /// Length of an analysis fragment (spec §7.1 step 1).
  static const int fragmentMs = 10000;

  /// The native implementation if `liboxw_native` can be loaded (see [NativeMelFrontend.tryLoad]),
  /// otherwise the pure-Dart one.
  static MelFrontend create({String? libraryPath}) =>
      NativeMelFrontend.tryLoad(path: libraryPath) ?? const DartMelFrontend();

  /// `'native'` or `'dart'`.
  String get backend;

  /// Number of mel frames for [samples] samples of 16 kHz audio: `ceil((n + 256) / 256)`.
  int frameCount(int samples);

  /// Log-mel of 16 kHz mono [samples], row-major `[frames × 96]`.
  Float32List logMel(Float32List samples);

  /// Number of full patches of [spec] in [frames] frames (the last partial patch is dropped).
  int patchCount(int frames, PatchSpec spec);

  /// Splits a `[frames × 96]` [mel] into `[patchCount × spec.frames × 96]`.
  Float32List patches(Float32List mel, PatchSpec spec);

  /// Interleaved PCM `[frames × channels]` at [sampleRate] → 16 kHz mono (channel mean,
  /// windowed-sinc low-pass, see `native/include/oxw_native.h`).
  Float32List toMono16k(Float32List interleaved, {required int sampleRate, int channels = 1});

  /// Analysis fragments of a track: 3 × [fragmentMs] centred at 25 / 50 / 75 %; shorter tracks get
  /// 2 (1/4, 3/4), 1 (centre) or one fragment covering the whole track; none for `durationMs <= 0`.
  List<AudioFragment> fragments(int durationMs, {int fragmentMs = MelFrontend.fragmentMs});
}
