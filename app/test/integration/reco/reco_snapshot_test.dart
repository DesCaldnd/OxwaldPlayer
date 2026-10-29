import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/integration/analysis/analysis_store.dart';
import 'package:oxwald_app/integration/analysis/fm_retrain.dart';
import 'package:oxwald_app/integration/reco/context_scoring.dart';
import 'package:oxwald_app/integration/reco/liked_at.dart';
import 'package:oxwald_app/integration/reco/reco_snapshot.dart';
import 'package:oxwald_context/oxwald_context.dart' show ContextFeatures;
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_ml/oxwald_ml.dart';
import 'package:oxwald_reco/oxwald_reco.dart';

import '../playback/harness.dart';
import 'reco_fixture.dart';

void main() {
  late Harness h;
  late RecoLibrary lib;
  late RecoSnapshotBuilder builder;

  setUp(() {
    h = Harness();
    lib = RecoLibrary(h);
    builder = RecoSnapshotBuilder(db: h.db, preferNative: false);
  });
  tearDown(() => h.db.close());

  Future<RecoSnapshot> build({RecoSnapshotBuilder? b}) async {
    final s = await (b ?? builder).build(bandit: NoveltyBandit(), random: null);
    addTearDown(s.dispose);
    return s;
  }

  group('like times', () {
    test('stored like times reach the recommender; unknown likes are treated as made now', () async {
      await lib.seed(4);
      final now = h.db.clock.nowMs();
      await h.db.statsDao.setRating(lib.ids[0], Rating.like);
      await h.db.statsDao.setRating(lib.ids[1], Rating.like);
      await h.db.statsDao.setRating(lib.ids[2], Rating.dislike);
      await h.db.settingsDao.setString(
        LikedAtStore.key,
        '{"${lib.ids[0]}":1000,"${lib.ids[2]}":2000,"x":5,"${lib.ids[3]}":"bad"}',
      );
      final s = await build();
      expect(s.recommender.likedAt, {lib.ids[0]: 1000, lib.ids[1]: now});
    });
  });

  group('loading', () {
    test('music that is present and not hidden, with vectors, ratings and events', () async {
      await lib.seed(12);
      final hidden = await lib.addTrack('hidden', hidden: true);
      final book = await lib.addTrack('book', kind: TrackKind.book);
      final gone = await lib.addTrack('gone');
      await h.db.tracksDao.markMissing([gone], 5);
      final noEmbedding = await lib.addTrack('plain');
      for (final id in [hidden, book, gone]) {
        await lib.putEmbedding(id, embedding(id + 100));
      }
      await h.db.statsDao.setRating(lib.ids[0], Rating.like);
      await h.db.statsDao.setRating(lib.ids[1], Rating.dislike);
      await lib.addEvents(6);

      final s = await build();
      final r = s.recommender;
      expect(s.trackCount, 13, reason: '12 analysed + 1 without embedding');
      expect(r.tracks.keys, {...lib.ids, noEmbedding});
      expect(r.vectors.keys.toSet(), {...lib.ids}, reason: 'hidden / book / missing rows are not loaded');
      expect(s.vectorCount, 12);
      expect(s.eventCount, 6);
      expect(r.events, hasLength(6));
      expect(r.ratings, {lib.ids[0]: Rating.like, lib.ids[1]: Rating.dislike});
      expect(r.vectors[lib.ids[0]]!.mood.length, MoodVector.length);
      expect(r.vectors[lib.ids[0]]!.style.length, 64);
      expect(s.vectors, same(r.vectors));
      expect(s.scorerKind, ContextScorerKind.lift);

      final gen = r.generate(seeds: [lib.ids[0]], count: 30, context: evening);
      final got = gen.map((e) => e.trackId).toSet();
      expect(got, isNot(contains(lib.ids[1])), reason: 'disliked');
      expect(got, isNot(contains(hidden)));
      expect(got, isNot(contains(gone)));
      expect(got, isNot(contains(lib.ids[0])), reason: 'seed');
      expect(got, contains(noEmbedding), reason: 'no vectors, still a candidate');
    });

    test('recent events are those of the last two hours', () async {
      await lib.seed(4);
      final now = h.db.clock.nowMs();
      await h.db.playEventsDao.insert(playEvent('old', lib.ids[0], startedAt: now - 3 * 3600000));
      await h.db.playEventsDao.insert(playEvent('new', lib.ids[1], startedAt: now - 30 * 60000));
      final s = await build();
      expect(s.eventCount, 2);
      expect(s.recentEvents.map((e) => e.id), ['new']);
    });

    test('without a style projection vectors are mood-only (empty style)', () async {
      await lib.seed(6, withPca: false);
      final s = await build();
      expect(s.vectorCount, 6);
      expect(s.vectors.values.every((v) => v.style.isEmpty && v.mood.length == MoodVector.length), isTrue);
      expect(s.recommender.generate(seeds: [lib.ids[0]], count: 3, context: evening), hasLength(3));
    });

    test('tracks analysed before the projection get a zero style so the index stays uniform', () async {
      await lib.seed(6);
      final plain = await lib.addTrack('old');
      await lib.putEmbedding(plain, embedding(77)); // style blob empty, backbone present -> projected
      final unprojected = await lib.addTrack('old2');
      final b = embedding(78).toBlobs();
      await h.db.embeddingsDao.put(
        EmbeddingRow(
          trackId: unprojected,
          backbone: Uint8List(0),
          mood: b.mood,
          style: Uint8List(0),
          valence: 5,
          arousal: 5,
          modelVer: RecoLibrary.ver,
          analyzedAt: 99,
        ),
      );
      final s = await build();
      expect(s.vectors[plain]!.style.length, 64);
      expect(s.vectors[plain]!.style.any((x) => x != 0), isTrue, reason: 'projected from the backbone');
      expect(s.vectors[unprojected]!.style, everyElement(0));
      expect(s.vectors[unprojected]!.style.length, 64);
    });

    test('without a projection the newest model version is used; broken rows are skipped', () async {
      await lib.seed(3, withPca: false);
      final extra = await lib.addTrack('v2');
      await lib.putEmbedding(extra, embedding(5, modelVer: 'ver-2'), analyzedAt: 5000);
      final s = await build();
      expect(s.vectors.keys, [extra]);

      await h.db.embeddingsDao.put(
        EmbeddingRow(
          trackId: extra,
          backbone: Uint8List(0),
          mood: Uint8List(4),
          style: Uint8List(0),
          valence: 5,
          arousal: 5,
          modelVer: 'ver-2',
          analyzedAt: 6000,
        ),
      );
      expect((await build()).vectors, isEmpty);
    });

    test('an empty library builds an empty snapshot', () async {
      final s = await build();
      expect(s.trackCount, 0);
      expect(s.recommender.generate(count: 5, context: evening), isEmpty);
    });

    test('a broken PCA blob is ignored', () async {
      await lib.seed(4, withPca: false);
      final store = AnalysisStore(h.db);
      await h.db.settingsDao.setString(
        AnalysisStore.pcaMetaKey,
        '{"modelVer":"${RecoLibrary.ver}","count":4,"fittedAt":1}',
      );
      await h.db.settingsDao.setString(AnalysisStore.pcaKey, 'AAAA');
      expect(await store.loadPca(RecoLibrary.ver), isNotNull);
      final s = await build();
      expect(s.vectors.values.every((v) => v.style.isEmpty), isTrue);
      await h.db.settingsDao.setString(AnalysisStore.pcaMetaKey, 'not json');
      expect((await build()).vectorCount, 4);
    });

    test('big libraries decode their embeddings in an isolate with the same result', () async {
      await lib.seed(8);
      final inline = await build();
      final isolated = await build(b: RecoSnapshotBuilder(db: h.db, preferNative: false, isolateThreshold: 3));
      expect(isolated.vectors.keys, inline.vectors.keys);
      for (final id in inline.vectors.keys) {
        expect(isolated.vectors[id]!.mood, inline.vectors[id]!.mood);
        expect(isolated.vectors[id]!.style, inline.vectors[id]!.style);
      }
    });

    test('a custom decoder can replace the default one', () async {
      await lib.seed(3);
      var called = 0;
      final s = await build(
        b: RecoSnapshotBuilder(
          db: h.db,
          preferNative: false,
          decode: (rows, projector) async {
            called = rows.length;
            return decodeEmbeddings(rows.take(1).toList(), projector);
          },
        ),
      );
      expect(called, 3);
      expect(s.vectorCount, 1);
    });

    test('mood weight and config reach the recommender', () async {
      await lib.seed(3);
      final s = await builder.build(bandit: NoveltyBandit(), moodWeight: 0.4);
      addTearDown(s.dispose);
      expect(s.recommender.config.moodWeight, 0.4);
      expect(s.recommender.config.mmrLambda, 0.7);
    });
  });

  group('scorer selection', () {
    Future<void> train() async {
      await lib.seed(12);
      await lib.addEvents(150);
      final r = await FmRetrainJob(db: h.db, preferNative: false).run();
      expect(r.status, FmRetrainStatus.trained, reason: '$r');
    }

    test('lift scorer and w3 from the number of events without a trained model', () async {
      await lib.seed(8);
      await lib.addEvents(40);
      final s = await build();
      expect(s.scorerKind, ContextScorerKind.lift);
      expect(s.recommender.contextScorer, isA<LiftContextScorer>());
      expect(s.recommender.config.weights, isNot(isA<TrainedOnWeights>()));
    });

    test('a trained model gives the FM scorer, with w3 from the events it was trained on', () async {
      await train();
      final s = await build();
      expect(s.scorerKind, ContextScorerKind.fm);
      final scorer = s.recommender.contextScorer;
      expect(scorer, isA<FmContextScorer>());
      final w = s.recommender.config.weights as TrainedOnWeights;
      expect(w.trainedOnEvents, 150);
      expect(w.contextWeight(5), 0, reason: 'events in the snapshot do not matter');
      expect(w.contextWeight(5), RecoWeights().contextWeight(150));

      final p = scorer.finishProbability(lib.ids[0], evening);
      expect(p, inInclusiveRange(0.0, 1.0));
      expect(p, isNot(0.5));
      expect(s.recommender.generate(seeds: [lib.ids[0]], count: 5, context: evening), hasLength(5));
    });

    test('a model trained for another model version or context layout is not used', () async {
      await train();
      final store = AnalysisStore(h.db);
      final bytes = (await store.loadContextModelBytes())!;
      final meta = (await store.contextModelMeta())!;
      await store.saveContextModel(bytes, {...meta, 'modelVer': 'other'});
      expect((await build()).scorerKind, ContextScorerKind.lift);
      await store.saveContextModel(bytes, {...meta, 'contextLayout': ContextFeatures.version + 1});
      expect((await build()).scorerKind, ContextScorerKind.lift);
      await store.saveContextModel(bytes, meta);
      expect((await build()).scorerKind, ContextScorerKind.fm);
    });

    test('corrupt, untrained or mismatching model bytes fall back to lift', () async {
      await train();
      final store = AnalysisStore(h.db);
      await store.saveContextModel(Uint8List.fromList([1, 2, 3]), {});
      expect((await build()).scorerKind, ContextScorerKind.lift);

      final untrained = ContextModel.create(preferNative: false);
      await store.saveContextModel(untrained.toBytes(), {});
      untrained.dispose();
      expect((await build()).scorerKind, ContextScorerKind.lift);

      final wrongLayout = ContextModel.create(layout: const FmFeatureLayout(trackDims: 16), preferNative: false);
      final fm = ContextModel(wrongLayout.fm, layout: wrongLayout.layout, trainedOnEvents: 500);
      await store.saveContextModel(fm.toBytes(), {});
      fm.dispose();
      expect((await build()).scorerKind, ContextScorerKind.lift);
    });

    test('without a projection the stored model cannot be used', () async {
      await train();
      await h.db.settingsDao.remove(AnalysisStore.pcaKey);
      expect((await build()).scorerKind, ContextScorerKind.lift);
    });
  });

  group('FmContextScorer', () {
    test('unknown, style-less and zero-style tracks score 0.5; the encoded context is cached', () async {
      await lib.seed(6);
      final encoder = FmTrackEncoder(lib.projector);
      final model = ContextModel(
        FactorizationMachine.create(const FmFeatureLayout().nFeatures, preferNative: false),
        trainedOnEvents: 400,
      );
      addTearDown(model.dispose);
      final vectors = {
        1: TrackVectors.of(List.filled(67, 0.1), List.generate(64, (i) => (i % 5) - 2.0)),
        2: TrackVectors.of(List.filled(67, 0.1), const []),
        3: TrackVectors.of(List.filled(67, 0.1), List.filled(64, 0)),
      };
      final scorer = FmContextScorer(model: model, encoder: encoder, vectors: vectors);
      expect(scorer.finishProbability(99, evening), 0.5);
      expect(scorer.finishProbability(2, evening), 0.5);
      expect(scorer.finishProbability(3, evening), 0.5);
      final a = scorer.finishProbability(1, evening);
      expect(a, inInclusiveRange(0.0, 1.0));
      expect(scorer.finishProbability(1, evening), a);
      final night = evening.copyWith(place: Place.home);
      expect(scorer.finishProbability(1, night), inInclusiveRange(0.0, 1.0));
    });
  });
}
