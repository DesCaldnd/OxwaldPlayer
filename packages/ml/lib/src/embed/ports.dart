import 'dart:typed_data';

import '../mel/mel_frontend.dart';
import 'model_manifest.dart';

/// A dense float32 tensor, row-major.
final class Tensor {
  Tensor(this.data, List<int> shape) : shape = List.unmodifiable(shape) {
    var n = 1;
    for (final d in shape) {
      if (d < 0) throw ArgumentError.value(shape, 'shape', 'negative dimension');
      n *= d;
    }
    if (n != data.length) throw ArgumentError('shape $shape needs $n values, got ${data.length}');
  }

  final Float32List data;
  final List<int> shape;

  /// Size of the first (batch) dimension.
  int get rows => shape.first;

  /// Values per row (product of the trailing dimensions).
  int get rowLength => rows == 0 ? 0 : data.length ~/ rows;

  /// Row [i] as a view.
  Float32List row(int i) => Float32List.sublistView(data, i * rowLength, (i + 1) * rowLength);

  @override
  String toString() => 'Tensor$shape';
}

/// Runs the ONNX models of `app/assets/models/manifest.json`. Implemented on Android with
/// `flutter_onnxruntime` (CPU EP); tests use fakes.
abstract interface class InferencePort {
  /// Prepares [model] (creates its session from `model.file`). Called once per model before [run];
  /// loading an already loaded model must be a no-op.
  Future<void> load(ModelSpec model);

  /// Runs model [modelId] (a manifest id such as `effnet`, `mood_sad`) on [inputs] (by tensor name) and returns
  /// the requested [outputs] (all outputs when null) by tensor name.
  Future<Map<String, Tensor>> run(String modelId, Map<String, Tensor> inputs, {List<String>? outputs});

  /// Releases all sessions.
  Future<void> close();
}

/// Decoded PCM of a piece of a track.
final class DecodedPcm {
  DecodedPcm(this.samples, {required this.sampleRate, required this.channels, this.encoding, this.nonFinite = 0});

  /// Interleaved float samples in [-1, 1], `[frames × channels]`.
  final Float32List samples;
  final int sampleRate;
  final int channels;

  /// Encoding the decoder delivered (`PCM_16BIT`, `PCM_24BIT_PACKED`, `PCM_FLOAT`…) when known, for the log.
  final String? encoding;

  /// Samples the native side had to replace by 0 because they were NaN / Inf.
  final int nonFinite;

  /// «96000 Hz, 2 ch, PCM_24BIT_PACKED» (the decoded format, for the analysis log).
  String get format =>
      '$sampleRate Hz, $channels ch, ${encoding ?? 'encoding ?'}'
      '${nonFinite > 0 ? ', $nonFinite non-finite samples' : ''}';

  int get frames => channels <= 0 ? 0 : samples.length ~/ channels;
}

/// Decodes a time range of an audio file to PCM. Implemented on Android with MediaExtractor + MediaCodec.
/// Decodes several fragments of one file at once (results in [fragments] order). See `MoodEmbedder.decodeWindows`.
typedef DecodeWindows = Future<List<DecodedPcm>> Function(String path, List<AudioFragment> fragments);

abstract interface class PcmDecoderPort {
  /// Decodes [durationMs] of [path] starting at [startMs] (may return less near the end of the file). Throws on
  /// failure (unsupported codec, I/O error, DRM…).
  Future<DecodedPcm> decode(String path, {required int startMs, required int durationMs});
}
