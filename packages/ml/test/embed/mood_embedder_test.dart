import 'dart:typed_data';

import 'package:oxwald_ml/oxwald_ml.dart';
import 'package:test/test.dart';

import 'fakes.dart';

void main() {
  final manifest = loadManifest();
  const mel = DartMelFrontend();

  MoodEmbedder embedder(PcmDecoderPort d, InferencePort i, {ModelManifest? m, String? av}) => MoodEmbedder(
    decoder: d,
    inference: i,
    manifest: m ?? manifest,
    mel: mel,
    avHead: av ?? MoodEmbedder.defaultAvHead,
  );

  test('3 fragments: one batch per backbone, heads on fragment means, positive class by name', () async {
    final dec = FakeDecoder((p, s, d) async => sinePcm(d, seed: s / 10000));
    final inf = FakeInference(manifest);
    final e = embedder(dec, inf);
    final r = await e.embed('/music/a.flac', 180000);
    expect(r, isA<EmbedSuccess>());
    final ok = r as EmbedSuccess;
    expect(dec.calls, [
      ('/music/a.flac', 40000, 10000),
      ('/music/a.flac', 85000, 10000),
      ('/music/a.flac', 130000, 10000),
    ]);
    expect(ok.fragments, hasLength(3));
    expect(ok.fragmentFailures, isEmpty);
    expect(inf.loaded, e.modelIds);
    expect(inf.inputsOf('effnet').single.shape, [27, 128, 96]);
    expect(inf.inputsOf('musicnn').single.shape, [15, 187, 96]);
    expect(inf.inputsOf('mood_sad').single.shape, [3, 1280]);
    expect(inf.inputsOf('arousal_valence_deam').single.shape, [3, 200]);
    expect(inf.runs, hasLength(2 + 9 + 1 + 1));

    final t = ok.embedding;
    expect(t.backbone, hasLength(1280));
    expect(t.backbone[100] - t.backbone[0], closeTo(0.1, 1e-4));
    // happy, sad, relaxed, aggressive, party, danceable, acoustic, electronic, voice
    expect(t.headProbs.sublist(0, 9), [
      for (final p in [.8, .2, .2, .8, .2, .8, .8, .8, .2]) closeTo(p, 1e-6),
    ]);
    expect(t.probability('mood_sad'), closeTo(0.2, 1e-6));
    expect(t.themeProbability(0), closeTo(0.01, 1e-7));
    expect(t.themeProbability(8), closeTo(0.02, 1e-7));
    expect(t.valence, closeTo(4, 1e-6)); // rows 3, 4, 5 averaged
    expect(t.arousal, closeTo(6, 1e-6));
    expect(t.voiceScore, closeTo(0.2, 1e-6));
    expect(t.musicality, closeTo(0.8, 1e-6));
    expect(t.style, isNull);
    expect(t.modelVer, e.modelVer);
    expect(t.mood, hasLength(MoodVector.length));
  });

  test('batch decoder: one call for all fragments, no per-fragment decodes', () async {
    final dec = FakeDecoder((p, s, d) async => sinePcm(d, seed: s / 10000));
    final batches = <List<AudioFragment>>[];
    final e = MoodEmbedder(
      decoder: dec,
      inference: FakeInference(manifest),
      manifest: manifest,
      mel: mel,
      decodeWindows: (path, fragments) async {
        batches.add(fragments);
        return [for (final f in fragments) await dec.decode(path, startMs: f.startMs, durationMs: f.lengthMs)];
      },
    );
    final reference =
        await embedder(
              FakeDecoder((p, s, d) async => sinePcm(d, seed: s / 10000)),
              FakeInference(manifest),
            ).embed('/music/a.flac', 180000)
            as EmbedSuccess;
    final r = await e.embed('/music/a.flac', 180000) as EmbedSuccess;
    expect(batches.single.map((f) => f.startMs), [40000, 85000, 130000]);
    expect(r.fragments, hasLength(3));
    expect(r.embedding.valence, closeTo(reference.embedding.valence, 1e-9));
  });

  test('batch decoder failure or a wrong-length answer falls back to per-fragment decoding', () async {
    for (final bad in <Future<List<DecodedPcm>> Function(String, List<AudioFragment>)>[
      (_, _) async => throw StateError('native batch failed'),
      (_, _) async => const [],
    ]) {
      final dec = FakeDecoder((p, s, d) async => sinePcm(d));
      final e = MoodEmbedder(
        decoder: dec,
        inference: FakeInference(manifest),
        manifest: manifest,
        mel: mel,
        decodeWindows: bad,
      );
      final r = await e.embed('/music/a.flac', 180000);
      expect(r, isA<EmbedSuccess>());
      expect(dec.calls, hasLength(3));
    }
  });

  test('a backbone that collapses the batch to one row (XNNPACK on device) is re-run row by row', () async {
    final dec = FakeDecoder((p, s, d) async => sinePcm(d, seed: s / 10000));
    final reference = await embedder(dec, FakeInference(manifest)).embed('/music/a.flac', 180000) as EmbedSuccess;

    final inf = FakeInference(
      manifest,
      fn: (m, i, o) {
        final out = syntheticOutputs(manifest, m, i);
        if (m != 'musicnn' || i.values.single.rows == 1) return out;
        final t = out.values.single;
        return {
          out.keys.single: Tensor(Float32List.sublistView(t.data, 0, t.rowLength), [1, t.rowLength]),
        };
      },
    );
    final e = embedder(dec, inf);
    final r = await e.embed('/music/a.flac', 180000);
    expect(r, isA<EmbedSuccess>());
    final shapes = inf.inputsOf('musicnn').map((t) => t.shape.first).toList();
    expect(shapes.first, 15); // the batched attempt
    expect(shapes.skip(1), everyElement(1)); // then one patch at a time
    expect(shapes, hasLength(16));
    final got = (r as EmbedSuccess).embedding;
    expect(got.valence, closeTo(reference.embedding.valence, 1e-6));
    expect(got.arousal, closeTo(reference.embedding.arousal, 1e-6));

    // The fallback is remembered: the next track goes row by row right away.
    inf.runs.clear();
    await e.embed('/music/b.flac', 180000);
    expect(inf.inputsOf('musicnn').map((t) => t.shape.first), everyElement(1));
  });

  test('a backbone returning a wrong shape that is not a collapsed batch still fails clearly', () async {
    final dec = FakeDecoder((p, s, d) async => sinePcm(d));
    final inf = FakeInference(
      manifest,
      fn: (m, i, o) {
        final out = syntheticOutputs(manifest, m, i);
        if (m != 'musicnn') return out;
        return {
          out.keys.single: Tensor(Float32List(6), [2, 3]),
        };
      },
    );
    final r = await embedder(dec, inf).embed('/music/a.flac', 180000);
    expect(r, isA<EmbedFailure>());
    expect('${(r as EmbedFailure).cause}', contains('expected [15, 200]'));
  });

  test('a row-by-row run that returns inconsistent rows fails', () async {
    final dec = FakeDecoder((p, s, d) async => sinePcm(d));
    var call = 0;
    final inf = FakeInference(
      manifest,
      fn: (m, i, o) {
        final out = syntheticOutputs(manifest, m, i);
        if (m != 'musicnn') return out;
        final t = out.values.single;
        call++;
        if (call == 1) {
          return {
            out.keys.single: Tensor(Float32List.sublistView(t.data, 0, t.rowLength), [1, 200]),
          };
        }
        return {
          out.keys.single: Tensor(Float32List(call == 3 ? 10 : 200), [1, call == 3 ? 10 : 200]),
        };
      },
    );
    final r = await embedder(dec, inf).embed('/music/a.flac', 180000);
    expect(r, isA<EmbedFailure>());
    expect('${(r as EmbedFailure).cause}', contains('for one row'));
  });

  test('heads of fragments are averaged (per-row outputs)', () async {
    final inf = FakeInference(
      manifest,
      fn: (m, inputs, outputs) {
        final out = syntheticOutputs(manifest, m, inputs);
        if (m != 'mood_happy') return out;
        final x = inputs.values.single;
        return {
          'activations': Tensor(
            Float32List.fromList([
              for (var r = 0; r < x.rows; r++) ...[0.1 * (r + 1), 1 - 0.1 * (r + 1)],
            ]),
            [x.rows, 2],
          ),
        };
      },
    );
    final r = await embedder(FakeDecoder((p, s, d) async => sinePcm(d)), inf).embed('x', 60000) as EmbedSuccess;
    expect(r.embedding.probability('mood_happy'), closeTo(0.2, 1e-6)); // (0.1 + 0.2 + 0.3) / 3
  });

  test('short track: one fragment padded by repetition to one MusiCNN patch', () async {
    final dec = FakeDecoder((p, s, d) async => sinePcm(d));
    final inf = FakeInference(manifest);
    final r = await embedder(dec, inf).embed('s', 500);
    expect(r, isA<EmbedSuccess>());
    expect(dec.calls.single, ('s', 0, 500));
    expect(inf.inputsOf('effnet').single.shape, [1, 128, 96]);
    expect(inf.inputsOf('musicnn').single.shape, [1, 187, 96]);
  });

  test('unknown duration: one fragment from the start', () async {
    final dec = FakeDecoder((p, s, d) async => sinePcm(d));
    final r = await embedder(dec, FakeInference(manifest)).embed('u', 0);
    expect(r, isA<EmbedSuccess>());
    expect(dec.calls.single, ('u', 0, 10000));
  });

  test('stereo 44.1 kHz input is mixed down and resampled', () async {
    final dec = FakeDecoder((p, s, d) async {
      final n = d * 441 ~/ 10;
      return DecodedPcm(
        Float32List.fromList([for (var i = 0; i < 2 * n; i++) (i % 50) / 100 - 0.25]),
        sampleRate: 44100,
        channels: 2,
      );
    });
    final inf = FakeInference(manifest);
    final r = await embedder(dec, inf).embed('st', 15000);
    expect(r, isA<EmbedSuccess>());
    expect(inf.inputsOf('effnet').single.shape, [9, 128, 96]);
  });

  test('a failing fragment is skipped; all failing is an error', () async {
    var n = 0;
    final dec = FakeDecoder((p, s, d) async {
      if (n++ == 1) throw StateError('codec');
      return sinePcm(d);
    });
    final inf = FakeInference(manifest);
    final r = await embedder(dec, inf).embed('f', 100000) as EmbedSuccess;
    expect(r.fragments, hasLength(2));
    expect(r.fragmentFailures.single.fragment, const AudioFragment(45000, 10000));
    expect(r.fragmentFailures.single.toString(), contains('codec'));
    expect(inf.inputsOf('effnet').single.shape, [18, 128, 96]);

    final empty = FakeDecoder((p, s, d) async => DecodedPcm(Float32List(0), sampleRate: 48000, channels: 2));
    final bad = FakeDecoder((p, s, d) async => DecodedPcm(Float32List(3), sampleRate: 48000, channels: 2));
    for (final d in [empty, bad, FakeDecoder((p, s, d) => Future.error(Exception('io')))]) {
      final f = await embedder(d, FakeInference(manifest)).embed('f', 100000);
      expect(f, isA<EmbedFailure>());
      f as EmbedFailure;
      expect(f.reason, 'no fragment could be decoded');
      expect(f.fragmentFailures, hasLength(3));
      expect(f.toString(), contains('no fragment'));
      expect(f.cause, isNotNull, reason: 'the first fragment error explains the failure');
      expect(f.toString(), contains(f.fragmentFailures.first.error.toString()));
    }
  });

  test('embed measures where the time went (decode vs inference) for the analysis log', () async {
    final dec = FakeDecoder((p, s, d) async {
      await Future<void>.delayed(const Duration(milliseconds: 15));
      return sinePcm(d);
    });
    final r = await embedder(dec, FakeInference(manifest)).embed('t', 60000) as EmbedSuccess;
    expect(r.timings.decodeMs, greaterThanOrEqualTo(40), reason: '3 fragments x 15 ms');
    expect(r.timings.inferMs, greaterThanOrEqualTo(0));
    expect(r.timings.toString(), allOf(contains('decode'), contains('infer')));
    final f =
        await embedder(
              FakeDecoder((p, s, d) => Future.error(Exception('io'))),
              FakeInference(manifest),
            ).embed('t', 60000)
            as EmbedFailure;
    expect(f.timings, isNotNull);
    expect(embedder(dec, FakeInference(manifest)).melBackend, anyOf('native', 'dart'));
  });

  test('inference errors and malformed outputs become EmbedFailure', () async {
    final dec = FakeDecoder((p, s, d) async => sinePcm(d));
    Future<EmbedFailure> run(RunFn fn) async =>
        (await embedder(dec, FakeInference(manifest, fn: fn)).embed('x', 5000)) as EmbedFailure;

    final thrown = await run((m, i, o) => throw StateError('ort'));
    expect(thrown.reason, 'inference failed');
    expect(thrown.error, isA<StateError>());
    expect(thrown.stackTrace, isNotNull);
    expect(thrown.toString(), contains('ort'));

    final missing = await run((m, i, o) => {});
    expect('${missing.error}', contains('returned no "embeddings"'));

    final shape = await run(
      (m, i, o) => {
        'embeddings': Tensor(Float32List(5), [1, 5]),
      },
    );
    expect('${shape.error}', contains('expected [4, 1280]'));
  });

  test('embedAudio rejects an empty fragment list', () {
    expect(
      embedder(FakeDecoder((p, s, d) async => sinePcm(d)), FakeInference(manifest)).embedAudio([]),
      throwsArgumentError,
    );
  });

  test('init validates the manifest, loads once and can be retried after a failure', () async {
    final inf = FakeInference(manifest);
    final e = embedder(FakeDecoder((p, s, d) async => sinePcm(d)), inf);
    await Future.wait([e.init(), e.init()]);
    await e.init();
    expect(inf.loaded, e.modelIds);

    final j = manifestJson();
    final heads = (j['heads'] as List<dynamic>).cast<Map<String, dynamic>>();
    heads.firstWhere((h) => h['id'] == 'mood_sad')['classes'] = ['non_sad', 'unhappy'];
    final broken = embedder(
      FakeDecoder((p, s, d) async => sinePcm(d)),
      FakeInference(manifest),
      m: ModelManifest.fromJson(j),
    );
    await expectLater(broken.init(), throwsA(isA<StateError>().having((s) => s.message, 'message', contains('"sad"'))));
    await expectLater(broken.init(), throwsStateError); // not cached
    final r = await broken.embed('x', 5000);
    expect(r, isA<EmbedFailure>());

    final j2 = manifestJson();
    final theme = (j2['heads'] as List<dynamic>).cast<Map<String, dynamic>>().firstWhere(
      (h) => h['id'] == MoodVector.themeHead,
    );
    theme['classes'] = (theme['classes'] as List<dynamic>).sublist(0, 50);
    final e2 = embedder(
      FakeDecoder((p, s, d) async => sinePcm(d)),
      FakeInference(manifest),
      m: ModelManifest.fromJson(j2),
    );
    await expectLater(
      e2.init(),
      throwsA(isA<StateError>().having((s) => s.message, 'message', contains('50 classes'))),
    );
  });

  test('emoMusic can replace DEAM; model version depends on the models used', () async {
    final inf = FakeInference(manifest);
    final e = embedder(FakeDecoder((p, s, d) async => sinePcm(d)), inf, av: 'arousal_valence_emomusic');
    final r = await e.embed('x', 5000) as EmbedSuccess;
    expect(inf.inputsOf('arousal_valence_emomusic').single.shape, [1, 200]);
    expect(r.embedding.valence, closeTo(3, 1e-6));
    final deam = embedder(FakeDecoder((p, s, d) async => sinePcm(d)), inf);
    expect(e.modelVer, isNot(deam.modelVer));
    expect(deam.modelVer, matches(RegExp(r'^mood1-[0-9a-f]{8}$')));
    expect(deam.modelVer, embedder(FakeDecoder((p, s, d) async => sinePcm(d)), inf).modelVer);
    expect(
      MoodEmbedder(decoder: FakeDecoder((p, s, d) async => sinePcm(d)), inference: inf, manifest: manifest).mel,
      isNotNull,
    );
  });

  test('padByRepetition and minSamplesForFrames', () {
    expect(minSamplesForFrames(187), 47361);
    expect(mel.frameCount(minSamplesForFrames(187)), 187);
    expect(mel.frameCount(minSamplesForFrames(187) - 1), 186);
    expect(minSamplesForFrames(1), 1);
    final x = Float32List.fromList([1, 2, 3]);
    expect(padByRepetition(x, 8), [1, 2, 3, 1, 2, 3, 1, 2]);
    expect(padByRepetition(x, 3), same(x));
    expect(padByRepetition(Float32List(0), 5), isEmpty);
  });

  Map<String, Tensor> poisoned(String model, Map<String, Tensor> inputs, String target, {int at = 0}) {
    final out = syntheticOutputs(manifest, model, inputs);
    if (model == target) {
      for (final t in out.values) {
        t.data[at] = double.nan;
      }
    }
    return out;
  }

  for (final model in ['effnet', 'musicnn', 'mood_sad', 'mtg_jamendo_moodtheme', 'arousal_valence_deam']) {
    test('NaN from $model -> EmbedFailure naming the tensor, never a success', () async {
      final dec = FakeDecoder((p, s, d) async => sinePcm(d));
      final inf = FakeInference(manifest, fn: (m, i, o) => poisoned(m, i, model));
      final r = await embedder(dec, inf).embed('/music/a.flac', 180000);
      expect(r, isA<EmbedFailure>());
      final f = r as EmbedFailure;
      expect(f.reason, startsWith('non-finite model output ($model.'));
      expect(f.isDataError, isTrue);
      expect(f.decodedFormats, isNotEmpty);
      expect(f.toString(), contains('16000 Hz, 1 ch'));
    });
  }

  test('Inf from a head is rejected as well', () async {
    final dec = FakeDecoder((p, s, d) async => sinePcm(d));
    final inf = FakeInference(
      manifest,
      fn: (m, i, o) {
        final out = syntheticOutputs(manifest, m, i);
        if (m == 'arousal_valence_deam') out.values.first.data[1] = double.infinity;
        return out;
      },
    );
    final r = await embedder(dec, inf).embed('/music/a.flac', 180000);
    expect(r, isA<EmbedFailure>());
    expect((r as EmbedFailure).isDataError, isTrue);
  });

  test('silent input gives a finite embedding', () async {
    final dec = FakeDecoder((p, s, d) async => DecodedPcm(Float32List(d * 16), sampleRate: 16000, channels: 1));
    final r = await embedder(dec, FakeInference(manifest)).embed('/music/silence.flac', 180000);
    expect(r, isA<EmbedSuccess>());
    final t = (r as EmbedSuccess).embedding;
    expect(t.valence.isFinite && t.arousal.isFinite, isTrue);
    expect(t.mood.every((v) => v.isFinite), isTrue);
  });

  test('NaN / Inf samples from the decoder are neutralised before the models see them', () async {
    final dec = FakeDecoder((p, s, d) async {
      final pcm = sinePcm(d);
      pcm.samples[100] = double.nan;
      pcm.samples[200] = double.infinity;
      return pcm;
    });
    final inf = FakeInference(manifest);
    final r = await embedder(dec, inf).embed('/music/a.flac', 180000);
    expect(r, isA<EmbedSuccess>());
    for (final t in inf.inputsOf('effnet')) {
      expect(t.data.every((v) => v.isFinite), isTrue);
    }
  });

  test('sanitizeSamples repairs and counts', () {
    final x = Float32List.fromList([double.nan, 2, -2, 0.5, double.negativeInfinity]);
    expect(sanitizeSamples(x), 2);
    expect(x, [0, 2, -2, 0.5, 0]);
  });

  test('decoded format is part of a failure report', () async {
    final dec = FakeDecoder(
      (p, s, d) async => DecodedPcm(Float32List(0), sampleRate: 96000, channels: 6, encoding: 'PCM_24BIT_PACKED'),
    );
    final r = await embedder(dec, FakeInference(manifest)).embed('/music/a.flac', 180000);
    expect(r, isA<EmbedFailure>());
    expect(
      DecodedPcm(Float32List(0), sampleRate: 96000, channels: 6, encoding: 'PCM_24BIT_PACKED').format,
      '96000 Hz, 6 ch, PCM_24BIT_PACKED',
    );
  });
}
