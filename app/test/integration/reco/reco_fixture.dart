import 'dart:math' as math;
import 'dart:typed_data';

import 'package:oxwald_app/integration/analysis/analysis_store.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_ml/oxwald_ml.dart';

import '../analysis/analysis_fakes.dart' show musicTrack;
import '../playback/harness.dart';

const evening = ListeningContext(
  dayPart: DayPart.evening,
  hour: 21,
  dayType: DayType.workday,
  season: Season.autumn,
  dayOfYear: 290,
);

PlayEvent playEvent(
  String id,
  int trackId, {
  required int startedAt,
  EndReason reason = EndReason.completed,
  int playedMs = 200000,
  int durationMs = 200000,
  ListeningContext? context = evening,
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

/// Random embedding of [seed]; [themes] raise the probability of the given Jamendo tag indices.
TrackEmbedding embedding(int seed, {Map<int, double> themes = const {}, String modelVer = 'ver-1'}) {
  final r = math.Random(seed);
  final backbone = Float32List.fromList([for (var i = 0; i < 1280; i++) r.nextDouble() * 2 - 1 + (i % 7) * 0.1]);
  final probs = Float32List.fromList([for (var i = 0; i < MoodVector.rawLength; i++) 0.02 + r.nextDouble() * 0.3]);
  for (final e in themes.entries) {
    probs[MoodVector.themeOffset + e.key] = e.value;
  }
  return TrackEmbedding(
    backbone: backbone,
    headProbs: probs,
    valence: 1 + r.nextDouble() * 8,
    arousal: 1 + r.nextDouble() * 8,
    modelVer: modelVer,
  );
}

/// An in-memory library with embeddings for the recommender tests, on top of the playback [Harness].
class RecoLibrary {
  RecoLibrary(this.h);

  final Harness h;
  OxwaldDatabase get db => h.db;
  late List<int> ids;
  late StyleProjector projector;
  static const ver = 'ver-1';

  /// [count] music tracks `/m/r<i>.mp3` by [count] ~ distinct artists, all analysed (style when [withPca]).
  Future<void> seed(int count, {bool withPca = true, int artists = 0}) async {
    ids = await db.tracksDao.upsertAll([
      for (var i = 0; i < count; i++)
        Track(
          id: 0,
          path: '/m/r$i.mp3',
          size: 1,
          mtime: 1,
          durationMs: 200000,
          title: 'r$i',
          artist: 'artist ${artists > 0 ? i % artists : i}',
          addedAt: 1,
        ),
    ]);
    final emb = [for (var i = 0; i < count; i++) embedding(i)];
    if (withPca) {
      projector = StyleProjector.fitFromBackbones([for (final e in emb) e.backbone], iterations: 5);
      await AnalysisStore(
        db,
      ).savePca(projector.toBytes(), PcaMeta(modelVer: ver, fittedOnCount: count, fittedAt: 1, backfilled: true));
    }
    for (var i = 0; i < count; i++) {
      await putEmbedding(ids[i], withPca ? emb[i].withStyle(projector) : emb[i], analyzedAt: 10 + i);
    }
  }

  Future<void> putEmbedding(int trackId, TrackEmbedding e, {int analyzedAt = 1000}) {
    final b = e.toBlobs();
    return db.embeddingsDao.put(
      EmbeddingRow(
        trackId: trackId,
        backbone: b.backbone,
        mood: b.mood,
        style: b.style,
        valence: e.valence,
        arousal: e.arousal,
        modelVer: e.modelVer,
        analyzedAt: analyzedAt,
      ),
    );
  }

  Future<int> addTrack(String name, {TrackKind kind = TrackKind.music, bool hidden = false}) async {
    final id = (await db.tracksDao.upsertAll([musicTrack('/m/$name.mp3', kind: kind, hidden: hidden)])).single;
    return id;
  }

  /// Evening plays where even tracks are finished and odd ones are quick-skipped.
  Future<void> addEvents(int n, {int? from}) async {
    from ??= db.clock.nowMs() - 10 * Duration.millisecondsPerDay;
    for (var i = 0; i < n; i++) {
      final id = ids[i % ids.length];
      final liked = id.isEven;
      await db.playEventsDao.insert(
        playEvent(
          'e$i',
          id,
          startedAt: from + i * 1000,
          reason: liked ? EndReason.completed : EndReason.next,
          playedMs: liked ? 200000 : 4000,
        ),
      );
    }
  }
}
