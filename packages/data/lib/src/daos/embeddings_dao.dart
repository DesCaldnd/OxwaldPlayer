import 'package:drift/drift.dart';

import '../database.dart';
import '../tables.dart';

part 'embeddings_dao.g.dart';

/// Audio embeddings (§8). Vectors are raw little-endian float16 blobs; the
/// ml package encodes/decodes them.
@DriftAccessor(tables: [Embeddings, Tracks])
class EmbeddingsDao extends DatabaseAccessor<OxwaldDatabase>
    with _$EmbeddingsDaoMixin {
  EmbeddingsDao(super.attachedDatabase);

  Future<void> put(EmbeddingRow row) =>
      into(embeddings).insertOnConflictUpdate(row);

  Future<EmbeddingRow?> get(int trackId) => (select(
    embeddings,
  )..where((e) => e.trackId.equals(trackId))).getSingleOrNull();

  Future<List<EmbeddingRow>> all({String? modelVer}) => (select(embeddings)
        ..where(
          (e) => modelVer == null
              ? const Constant(true)
              : e.modelVer.equals(modelVer),
        ))
      .get();

  /// Music tracks without an embedding of [modelVer] (analysis backlog),
  /// skipping hidden and DRM-protected files.
  Future<List<int>> pendingTrackIds(String modelVer) async {
    final q = selectOnly(tracks)
      ..addColumns([tracks.id])
      ..join([
        leftOuterJoin(
          embeddings,
          embeddings.trackId.equalsExp(tracks.id) &
              embeddings.modelVer.equals(modelVer),
          useColumns: false,
        ),
      ])
      ..where(
        embeddings.trackId.isNull() &
            tracks.hidden.equals(false) &
            tracks.drmProtected.equals(false) &
            tracks.kind.equals('music'),
      )
      ..orderBy([OrderingTerm.asc(tracks.id)]);
    return [for (final r in await q.get()) r.read(tracks.id)!];
  }

  Future<int> deleteFor(int trackId) =>
      (delete(embeddings)..where((e) => e.trackId.equals(trackId))).go();
}
