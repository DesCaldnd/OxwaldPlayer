import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/integration/analysis/analysis_store.dart';
import 'package:oxwald_app/integration/analysis/fm_retrain.dart';
import 'package:oxwald_context/oxwald_context.dart' show ContextFeatures;
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_ml/oxwald_ml.dart';

import 'analysis_fakes.dart';

const ctx = ListeningContext(
  dayPart: DayPart.evening,
  hour: 21,
  dayType: DayType.workday,
  season: Season.autumn,
  dayOfYear: 290,
);

PlayEvent event(
  String id,
  int trackId, {
  EndReason reason = EndReason.completed,
  int playedMs = 200000,
  int durationMs = 200000,
  ListeningContext? context = ctx,
  int startedAt = 1000,
}) => PlayEvent(
  id: id,
  trackId: trackId,
  startedAt: startedAt,
  endedAt: startedAt + playedMs,
  playedMs: playedMs,
  durationMs: durationMs,
  endReason: reason,
  source: PlaySource.library,
  context: context,
);

void main() {
  group('labels and sample building', () {
    test('finished (counted) = 1, quick skip = 0, anything else is no signal', () {
      expect(fmLabel(event('a', 1)), 1);
      expect(fmLabel(event('b', 1, reason: EndReason.next, playedMs: 5000)), 0);
      expect(fmLabel(event('c', 1, reason: EndReason.next, playedMs: 60000)), 1, reason: 'skipped late but counted');
      expect(fmLabel(event('d', 1, reason: EndReason.stopped, playedMs: 10000)), isNull);
      // short track: counted at 50 %, then skipped before 30 s -> counted wins
      expect(fmLabel(event('e', 1, reason: EndReason.next, playedMs: 20000, durationMs: 40000)), 1);
    });

    test('buildFmSamples encodes the context, skips events without context / label / track vector', () {
      final samples = buildFmSamples([
        event('1', 1),
        event('2', 2, reason: EndReason.next, playedMs: 3000),
        event('3', 3, context: null),
        event('4', 4, reason: EndReason.stopped, playedMs: 1000),
        event('5', 5),
      ], (id) => id == 5 ? null : List<double>.filled(32, id.toDouble()));
      expect(samples.map((s) => (s.trackId, s.label)), [(1, 1.0), (2, 0.0)]);
      expect(samples.first.context, ContextFeatures.encode(ctx));
      expect(samples.first.context.length, ContextFeatures.length);
      expect(samples[1].track, List<double>.filled(32, 2));
    });
  });

  group('FmTrackEncoder', () {
    late StyleProjector projector;
    setUpAll(() {
      final r = math.Random(3);
      projector = StyleProjector.fitFromBackbones([
        for (var i = 0; i < 30; i++) [for (var d = 0; d < 1280; d++) r.nextDouble() * (1 + d % 5) - 1],
      ], iterations: 5);
    });

    test('takes the first 32 whitened components scaled to a std of 0.3 and clamps outliers', () {
      final enc = FmTrackEncoder(projector);
      final eig = projector.pca.eigenvalues;
      final style = List<double>.generate(64, (i) => math.sqrt(eig[i]) * (i.isEven ? 1 : -2));
      final v = enc.fromStyle(style);
      expect(v.length, 32);
      expect(v[0], closeTo(0.3, 1e-9));
      expect(v[1], closeTo(-0.6, 1e-9));
      expect(enc.fromStyle(List<double>.filled(64, 1e9)).take(10).every((x) => x == 1.5), isTrue);
      expect(enc.fromStyle(List<double>.filled(64, -1e9)).take(10).every((x) => x == -1.5), isTrue);
    });

    test('from backbone = project then reduce; wrong sizes are rejected', () {
      final enc = FmTrackEncoder(projector);
      final bb = fakeEmbedding(1).backbone;
      expect(enc.fromBackbone(bb), enc.fromStyle(projector.project(bb)));
      expect(() => enc.fromStyle(List<double>.filled(10, 0)), throwsArgumentError);
      expect(() => FmTrackEncoder(projector, dims: 100), throwsArgumentError);
    });
  });

  group('FmRetrainJob', () {
    late OxwaldDatabase db;
    late AnalysisStore store;
    late StyleProjector projector;
    const ver = 'ver-1';

    setUp(() {
      db = openMemoryDb(clock: FakeClock(DateTime.fromMillisecondsSinceEpoch(2000000)));
      store = AnalysisStore(db);
    });
    tearDown(() => db.close());

    Future<List<int>> seed({int tracks = 12, bool withPca = true, bool withStyle = true}) async {
      final ids = await addTracks(db, tracks);
      final embeddings = [for (var i = 0; i < tracks; i++) fakeEmbedding(i, modelVer: ver)];
      projector = StyleProjector.fitFromBackbones([for (final e in embeddings) e.backbone], iterations: 5);
      if (withPca) {
        await store.savePca(
          projector.toBytes(),
          PcaMeta(modelVer: ver, fittedOnCount: tracks, fittedAt: 1, backfilled: true),
        );
      }
      for (var i = 0; i < tracks; i++) {
        final b = (withStyle ? embeddings[i].withStyle(projector) : embeddings[i]).toBlobs();
        await db.embeddingsDao.put(
          EmbeddingRow(
            trackId: ids[i],
            backbone: b.backbone,
            mood: b.mood,
            style: b.style,
            valence: 5,
            arousal: 5,
            modelVer: ver,
            analyzedAt: 10 + i,
          ),
        );
      }
      return ids;
    }

    /// Users like even tracks in the evening and skip odd ones.
    Future<void> addEvents(List<int> ids, int n) async {
      for (var i = 0; i < n; i++) {
        final id = ids[i % ids.length];
        final liked = id.isEven;
        await db.playEventsDao.insert(
          event(
            'e$i',
            id,
            reason: liked ? EndReason.completed : EndReason.next,
            playedMs: liked ? 200000 : 4000,
            startedAt: 1000 + i,
          ),
        );
      }
    }

    test('without a style projection nothing is trained', () async {
      await seed(withPca: false);
      final r = await FmRetrainJob(db: db, preferNative: false).run();
      expect(r.status, FmRetrainStatus.noProjector);
      expect(await store.loadContextModelBytes(), isNull);
    });

    test('too few samples or a missing class: not enough data', () async {
      final ids = await seed();
      await addEvents(ids, 20);
      var r = await FmRetrainJob(db: db, preferNative: false).run();
      expect(r.status, FmRetrainStatus.notEnoughData);
      expect(r.samples, 20);
    });

    test('a missing class is not enough either', () async {
      final ids = await seed();
      for (var i = 0; i < 150; i++) {
        await db.playEventsDao.insert(event('only$i', ids[0], startedAt: 10 + i));
      }
      final r = await FmRetrainJob(db: db, preferNative: false).run();
      expect(r.status, FmRetrainStatus.notEnoughData);
      expect(r.positives, 150);
    });

    test('trains from finished/quick-skip events and stores the model bytes and metadata', () async {
      final ids = await seed();
      await addEvents(ids, 150);
      // events without a stored context / label are ignored
      await db.playEventsDao.insert(event('nocontext', ids[0], context: null, startedAt: 5000));
      await db.playEventsDao.insert(
        event('paused', ids[0], reason: EndReason.stopped, playedMs: 2000, startedAt: 5001),
      );

      final job = FmRetrainJob(db: db, preferNative: false, config: const FmRetrainConfig(minSamples: 100));
      final r = await job.run();

      expect(r.status, FmRetrainStatus.trained, reason: '$r');
      expect(r.samples, 150);
      expect(r.positives, 75);
      expect(r.report, isNotNull);

      final bytes = (await store.loadContextModelBytes())!;
      final model = ContextModel.fromBytes(bytes, preferNative: false);
      addTearDown(model.dispose);
      expect(model.trainedOnEvents, 150);
      expect(model.layout.contextDims, ContextFeatures.length);
      expect(model.layout.trackDims, 32);

      final meta = (await store.contextModelMeta())!;
      expect(meta['events'], 150);
      expect(meta['finished'], 75);
      expect(meta['contextLayout'], ContextFeatures.version);
      expect(meta['modelVer'], ver);

      // learned something: liked (even) tracks score higher than skipped (odd) ones in the same context
      final enc = FmTrackEncoder(projector);
      final c = ContextFeatures.encode(ctx);
      double score(int id) => model.ctxScore(
        enc.fromStyle(Float16.decode(Float16.encode(projector.project(fakeEmbedding(id - 1).backbone)))),
        c,
        trackId: id,
      );
      final liked = [for (final id in ids.where((i) => i.isEven)) score(id)];
      final skipped = [for (final id in ids.where((i) => i.isOdd)) score(id)];
      expect(
        liked.reduce((a, b) => a + b) / liked.length,
        greaterThan(skipped.reduce((a, b) => a + b) / skipped.length),
      );
    });

    test('events of tracks analysed with another model version, or without embeddings, are ignored', () async {
      final ids = await seed(tracks: 4);
      final extra = await db.tracksDao.upsertAll([musicTrack('/unanalysed.mp3')]);
      await addEvents([...ids, extra.single], 40);
      final r = await FmRetrainJob(
        db: db,
        preferNative: false,
        config: const FmRetrainConfig(minSamples: 1, minPerClass: 1),
      ).run();
      expect(r.status, FmRetrainStatus.trained);
      expect(r.samples, lessThan(40));
      expect(r.samples, 32, reason: '8 of 40 events belong to the unanalysed track');
    });

    test('style is recomputed from the backbone when the stored style blob is empty', () async {
      final ids = await seed(tracks: 4, withStyle: false);
      await addEvents(ids, 40);
      final r = await FmRetrainJob(
        db: db,
        preferNative: false,
        config: const FmRetrainConfig(minSamples: 10, minPerClass: 3),
        modelVer: ver,
      ).run();
      expect(r.status, FmRetrainStatus.trained);
      expect(r.samples, 40);
    });

    test('only the most recent maxEvents events within the lookback window are used', () async {
      final ids = await seed(tracks: 4);
      await addEvents(ids, 40);
      final r = await FmRetrainJob(
        db: db,
        preferNative: false,
        config: const FmRetrainConfig(minSamples: 1, minPerClass: 1, maxEvents: 10),
      ).run();
      expect(r.samples, 10);
      final old = await FmRetrainJob(
        db: db,
        preferNative: false,
        config: const FmRetrainConfig(minSamples: 1, minPerClass: 1, lookback: Duration(milliseconds: 1)),
      ).run();
      expect(old.status, FmRetrainStatus.notEnoughData);
      expect(old.samples, 0);
    });

    test('a diverging fit keeps the previous model', () async {
      final ids = await seed(tracks: 4);
      await addEvents(ids, 40);
      await store.saveContextModel(Uint8List.fromList([9, 9]), {'old': true});
      final r = await FmRetrainJob(
        db: db,
        preferNative: false,
        config: const FmRetrainConfig(minSamples: 1, minPerClass: 1),
        hyperParams: const FmHyperParams(learningRate: 1e30, epochs: 10),
      ).run();
      expect(r.status, FmRetrainStatus.diverged);
      expect(r.toString(), contains('diverged'));
      expect(await store.loadContextModelBytes(), [9, 9]);
      expect((await store.contextModelMeta())!['old'], isTrue);
    });
  });
}
