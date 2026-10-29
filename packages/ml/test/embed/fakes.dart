import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:oxwald_ml/oxwald_ml.dart';

const fixtureDir = 'test/fixtures/embed';

Map<String, dynamic> manifestJson() =>
    jsonDecode(File('$fixtureDir/manifest.json').readAsStringSync()) as Map<String, dynamic>;

ModelManifest loadManifest() => ModelManifest.fromJson(manifestJson());

typedef DecodeFn = Future<DecodedPcm> Function(String path, int startMs, int durationMs);

final class FakeDecoder implements PcmDecoderPort {
  FakeDecoder(this.fn);

  final DecodeFn fn;
  final calls = <(String, int, int)>[];

  @override
  Future<DecodedPcm> decode(String path, {required int startMs, required int durationMs}) {
    calls.add((path, startMs, durationMs));
    return fn(path, startMs, durationMs);
  }
}

/// 16 kHz mono PCM of [ms] milliseconds: a sine whose frequency depends on [seed].
DecodedPcm sinePcm(int ms, {double seed = 0}) {
  final n = ms * 16;
  final x = Float32List(n);
  for (var i = 0; i < n; i++) {
    x[i] = 0.3 * math.sin(2 * math.pi * (220 + 100 * seed) * i / 16000);
  }
  return DecodedPcm(x, sampleRate: 16000, channels: 1);
}

typedef RunFn = Map<String, Tensor> Function(String model, Map<String, Tensor> inputs, List<String>? outputs);

/// Records calls; outputs come from [fn] (default [syntheticOutputs]).
final class FakeInference implements InferencePort {
  FakeInference(this.manifest, {RunFn? fn}) : fn = fn ?? ((m, i, o) => syntheticOutputs(manifest, m, i));

  final ModelManifest manifest;
  final RunFn fn;
  final loaded = <String>[];
  final runs = <(String, Map<String, Tensor>)>[];
  var closed = false;

  @override
  Future<void> load(ModelSpec model) async => loaded.add(model.id);

  @override
  Future<Map<String, Tensor>> run(String modelId, Map<String, Tensor> inputs, {List<String>? outputs}) async {
    runs.add((modelId, inputs));
    return fn(modelId, inputs, outputs);
  }

  @override
  Future<void> close() async => closed = true;

  List<Tensor> inputsOf(String model) => [
    for (final r in runs)
      if (r.$1 == model) r.$2.values.single,
  ];
}

/// Deterministic outputs that depend on the input: backbone row r → `[mean(patch r) + 0.001·i]`; binary heads →
/// `[0.8, 0.2]` (+ 0.1·row on the first class, renormalized); theme → 0.01·(1 + i % 7); AV → [3 + row, 7 − row].
Map<String, Tensor> syntheticOutputs(ModelManifest manifest, String model, Map<String, Tensor> inputs) {
  final spec = manifest[model];
  final x = inputs[spec.input.name]!;
  final rows = x.rows;
  if (spec.kind == OutputKind.backbone) {
    final out = spec.embeddingOutput!;
    final dim = spec.outputs.firstWhere((t) => t.name == out).rowLength;
    final data = Float32List(rows * dim);
    for (var r = 0; r < rows; r++) {
      final row = x.row(r);
      var m = 0.0;
      for (final v in row) {
        m += v;
      }
      m /= row.length;
      for (var i = 0; i < dim; i++) {
        data[r * dim + i] = m + 0.001 * i;
      }
    }
    return {
      out: Tensor(data, [rows, dim]),
    };
  }
  final c = spec.classes.length;
  final data = Float32List(rows * c);
  for (var r = 0; r < rows; r++) {
    for (var i = 0; i < c; i++) {
      data[r * c + i] = switch (spec.kind) {
        OutputKind.softmax => i == 0 ? 0.8 : 0.2,
        OutputKind.multilabelSigmoid => 0.01 * (1 + i % 7),
        _ => i == 0 ? 3.0 + r : 7.0 - r,
      };
    }
  }
  return {
    spec.output: Tensor(data, [rows, c]),
  };
}
