import 'dart:convert';
import 'dart:typed_data';

import 'package:oxwald_ml/oxwald_ml.dart';
import 'package:test/test.dart';

import 'fakes.dart';

void main() {
  final m = loadManifest();

  test('parses backbones and heads', () {
    expect(m.backbones.map((b) => b.id), ['effnet', 'musicnn']);
    expect(m.heads, hasLength(12));
    final e = m['effnet'];
    expect(e.kind, OutputKind.backbone);
    expect(e.input.name, 'melspectrogram');
    expect(e.input.shape, [null, 128, 96]);
    expect(e.input.rowLength, 128 * 96);
    expect(e.embeddingOutput, 'embeddings');
    expect((e.patchFrames, e.patchHopFrames), (128, 62));
    expect(e.classes, isEmpty);
    final sad = m['mood_sad'];
    expect(sad.kind, OutputKind.softmax);
    expect(sad.backbone, 'effnet');
    expect(sad.classIndex('sad'), 1);
    expect(m['mood_happy'].classIndex('happy'), 0);
    expect(() => sad.classIndex('happy'), throwsStateError);
    expect(m[MoodVector.themeHead].kind, OutputKind.multilabelSigmoid);
    final deam = m['arousal_valence_deam'];
    expect(deam.kind, OutputKind.regression);
    expect(deam.input.name, 'model/Placeholder:0');
    expect(deam.output, 'model/Identity:0');
    expect(deam.outputs.single.rowLength, 2);
    expect(() => m['nope'], throwsStateError);
    expect(ModelManifest.parse(jsonEncode(manifestJson())).heads, hasLength(12));
  });

  test('positive classes of every binary head are in the manifest', () {
    for (final b in MoodVector.binaryHeads) {
      expect(m[b.head].classes, contains(b.positive));
    }
  });

  test('unknown output kind is rejected; version changes with a file hash', () {
    final j = manifestJson();
    final heads = (j['heads'] as List<dynamic>).cast<Map<String, dynamic>>();
    final v1 = ModelManifest.fromJson(j).versionOf(['effnet', 'mood_sad']);
    heads.first['sha256'] = '00';
    expect(ModelManifest.fromJson(j).versionOf(['effnet', 'mood_sad']), v1); // mood_happy not included
    heads[1]['sha256'] = '00';
    expect(ModelManifest.fromJson(j).versionOf(['effnet', 'mood_sad']), isNot(v1));
    expect(ModelManifest.fromJson(j).versionOf(['effnet'], prefix: 'x'), startsWith('x-'));
    heads.first['output_kind'] = 'mystery';
    expect(() => ModelManifest.fromJson(j), throwsFormatException);
  });

  test('Tensor', () {
    final t = Tensor(Float32List.fromList([1, 2, 3, 4, 5, 6]), [2, 3]);
    expect(t.rows, 2);
    expect(t.rowLength, 3);
    expect(t.row(1), [4, 5, 6]);
    expect(t.toString(), 'Tensor[2, 3]');
    expect(() => t.shape.add(1), throwsUnsupportedError);
    expect(Tensor(Float32List(0), [0, 1280]).rowLength, 0);
    expect(() => Tensor(Float32List(5), [2, 3]), throwsArgumentError);
    expect(() => Tensor(Float32List(0), [-1, 0]), throwsArgumentError);
    expect(DecodedPcm(Float32List(6), sampleRate: 8000, channels: 2).frames, 3);
    expect(DecodedPcm(Float32List(6), sampleRate: 8000, channels: 0).frames, 0);
  });

  test('fake ports record calls', () async {
    final inf = FakeInference(m);
    await inf.close();
    expect(inf.closed, isTrue);
  });
}
