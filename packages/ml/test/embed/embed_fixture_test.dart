// Real-model verification: test/fixtures/embed was produced by tool/gen_embed_fixtures.py, which runs the real ONNX
// models with onnxruntime following the MoodEmbedder pipeline. Here the recorded model outputs are replayed through a
// fake InferencePort (after checking that the Dart pipeline feeds the models the same inputs) and the final vectors
// must equal the Python ones.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:oxwald_ml/oxwald_ml.dart';
import 'package:test/test.dart';

import '../mel_fixtures.dart' show generateSignal;
import 'fakes.dart';

void main() {
  final manifest = loadManifest();
  final fixtures = jsonDecode(File('$fixtureDir/fixtures.json').readAsStringSync()) as Map<String, dynamic>;
  final tracks = (fixtures['tracks'] as List<dynamic>).cast<Map<String, dynamic>>();
  final frontends = <MelFrontend>[const DartMelFrontend(), ?NativeMelFrontend.tryLoad()];

  for (final fe in frontends) {
    for (final t in tracks) {
      test('${t['name']} (${fe.backend} mel) reproduces the Python pipeline', () async {
        final signals = [
          for (final s in (t['signals'] as List<dynamic>).cast<Map<String, dynamic>>())
            generateSignal(s['n'] as int, (s['components'] as List<dynamic>).cast<List<dynamic>>(), s['clip'] as num?),
        ];
        final frags = [for (final f in t['fragments'] as List<dynamic>) (f as List<dynamic>).cast<int>()];
        final dec = FakeDecoder((path, start, dur) async {
          final i = frags.indexWhere((f) => f[0] == start && f[1] == dur);
          if (i < 0) throw StateError('unexpected fragment $start+$dur');
          return DecodedPcm(signals[i], sampleRate: 16000, channels: 1);
        });
        final port = _ReplayPort(manifest, t);
        final e = MoodEmbedder(decoder: dec, inference: port, manifest: manifest, mel: fe);
        final r = await e.embed('/t/${t['name']}', t['duration_ms'] as int);
        expect(r, isA<EmbedSuccess>(), reason: '$r');
        expect(dec.calls, hasLength(frags.length));
        final got = (r as EmbedSuccess).embedding;
        final exp = t['expected'] as Map<String, dynamic>;
        _close(got.headProbs, _list(exp['head_probs']), 1e-5, 'head probs');
        _close(got.mood, _list(exp['mood']), 1e-5, 'mood');
        _close(got.backbone, port.expectedBackbone, 1e-5, 'backbone');
        expect(got.valence, closeTo((exp['valence'] as num).toDouble(), 1e-5));
        expect(got.arousal, closeTo((exp['arousal'] as num).toDouble(), 1e-5));
        expect(got.voiceScore, closeTo((exp['voice_score'] as num).toDouble(), 1e-5));
        expect(got.musicality, closeTo((exp['musicality'] as num).toDouble(), 1e-5));
        expect(port.calls, {...e.modelIds});
      });
    }
  }
}

List<double> _list(Object? v) => [for (final x in v as List<dynamic>) (x as num).toDouble()];

void _close(List<double> got, List<double> exp, double tol, String what) {
  expect(got.length, exp.length, reason: what);
  var worst = 0.0;
  for (var i = 0; i < got.length; i++) {
    worst = math.max(worst, (got[i] - exp[i]).abs());
  }
  expect(worst, lessThanOrEqualTo(tol), reason: '$what max |Δ|');
}

/// Checks the inputs against the fixture's checksums and returns the recorded outputs.
final class _ReplayPort implements InferencePort {
  _ReplayPort(this.manifest, this.track) {
    final bytes = File('$fixtureDir/${track['file']}').readAsBytesSync();
    final all = Float32List.fromList(
      ByteData.sublistView(bytes).buffer.asFloat32List(bytes.offsetInBytes, bytes.length ~/ 4),
    );
    final ne = (track['effnet_rows'] as int) * 1280, nm = (track['musicnn_rows'] as int) * 200;
    effnet = Float32List.sublistView(all, 0, ne);
    musicnn = Float32List.sublistView(all, ne, ne + nm);
    expectedBackbone = Float32List.sublistView(all, ne + nm, ne + nm + 1280);
  }

  final ModelManifest manifest;
  final Map<String, dynamic> track;
  late final Float32List effnet, musicnn, expectedBackbone;
  final calls = <String>{};

  @override
  Future<void> load(ModelSpec model) async {}

  @override
  Future<void> close() async {}

  @override
  Future<Map<String, Tensor>> run(String modelId, Map<String, Tensor> inputs, {List<String>? outputs}) async {
    calls.add(modelId);
    final spec = manifest[modelId];
    final x = inputs[spec.input.name]!;
    if (spec.kind == OutputKind.backbone) {
      final chk = track['${modelId}_input'] as Map<String, dynamic>;
      expect(x.shape, (chk['shape'] as List<dynamic>).cast<int>());
      var s = 0.0, s2 = 0.0;
      for (final v in x.data) {
        s += v;
        s2 += v * v;
      }
      expect(s, closeTo((chk['sum'] as num).toDouble(), 1e-6 * s2.abs() + 1e-3), reason: '$modelId input sum');
      expect(s2, closeTo((chk['sumsq'] as num).toDouble(), 1e-6 * s2.abs()), reason: '$modelId input sumsq');
      _close(x.data.sublist(0, 8), _list(chk['first']), 1e-4, '$modelId first inputs');
      final emb = modelId == 'effnet' ? effnet : musicnn;
      return {
        spec.embeddingOutput!: Tensor(emb, [x.rows, emb.length ~/ x.rows]),
      };
    }
    final means = spec.backbone == 'effnet' ? 'effnet_means_sum' : 'musicnn_means_sum';
    expect(
      x.data.fold(0.0, (a, b) => a + b),
      closeTo((track[means] as num).toDouble(), 1e-3),
      reason: '$modelId input',
    );
    final rec = (track['head_outputs'] as Map<String, dynamic>)[modelId] as Map<String, dynamic>;
    return {spec.output: Tensor(Float32List.fromList(_list(rec['data'])), (rec['shape'] as List<dynamic>).cast<int>())};
  }
}
