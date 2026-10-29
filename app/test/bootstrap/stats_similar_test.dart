import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/bootstrap/stats_wiring.dart';
import 'package:oxwald_app/integration/reco/reco_snapshot.dart';
import 'package:oxwald_reco/oxwald_reco.dart';

import '../integration/playback/harness.dart';
import '../integration/reco/reco_fixture.dart';

void main() {
  late Harness h;
  late RecoLibrary lib;
  late DbStatsRepository repo;

  setUp(() {
    h = Harness();
    lib = RecoLibrary(h);
    repo = DbStatsRepository(h.db, clock: h.db.clock);
  });
  tearDown(() => h.db.close());

  Future<Map<int, TrackVectors>> vectorsOfDb() async => decodeEmbeddings([
    for (final r in await h.db.embeddingsDao.all())
      EmbeddingBlobs(r.trackId, r.mood, r.style, Uint8List(0), r.valence, r.arousal),
  ], null);

  test('without an embedding there are no similar tracks', () async {
    await lib.seed(5);
    final plain = await lib.addTrack('plain');
    expect((await repo.trackStats(plain)).similar, isEmpty);
    expect((await repo.trackStats(12345)).similar, isEmpty);
  });

  test('without a recommender the 10 nearest tracks come from the embeddings, most similar first', () async {
    await lib.seed(16);
    final id = lib.ids.first;
    final expected = [for (final n in VectorIndex(await vectorsOfDb()).knnOf(id, 10)) n.id];
    final similar = (await repo.trackStats(id)).similar;
    expect(similar.map((t) => t.id), expected);
    expect(similar, hasLength(10));
    expect(similar.map((t) => t.id), isNot(contains(id)));
  });

  test('hidden tracks are not suggested', () async {
    await lib.seed(8);
    final id = lib.ids.first;
    final best = VectorIndex(await vectorsOfDb()).knnOf(id, 1).single.id;
    await h.db.tracksDao.setHidden([best], true);
    final ids = (await repo.trackStats(id)).similar.map((t) => t.id).toList();
    expect(ids, isNot(contains(best)));
    expect(ids, isNotEmpty);
  });

  test('the recommender index is preferred when it knows the track; otherwise the embeddings are used', () async {
    await lib.seed(12);
    final id = lib.ids.first;
    final all = await vectorsOfDb();
    // An index of just 4 tracks: the answer must come from it, not from the database.
    final small = VectorIndex({for (final t in lib.ids.take(4)) t: all[t]!});
    repo.indexSource = () => small;
    expect((await repo.trackStats(id)).similar.map((t) => t.id).toSet(), lib.ids.take(4).toSet()..remove(id));

    repo.indexSource = () => VectorIndex({for (final t in lib.ids.skip(1).take(3)) t: all[t]!});
    expect((await repo.trackStats(id)).similar, hasLength(10), reason: 'index lacks the track: fallback');

    repo.indexSource = () => null;
    expect((await repo.trackStats(id)).similar, hasLength(10));
  });

  test('a failing source means no similar tracks, not a failing screen', () async {
    await lib.seed(6);
    repo.indexSource = () => throw StateError('x');
    final stats = await repo.trackStats(lib.ids.first);
    expect(stats.similar, isEmpty);
    expect(stats.trackId, lib.ids.first);
  });
}
