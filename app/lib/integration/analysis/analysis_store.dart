import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Variable;
import 'package:oxwald_data/oxwald_data.dart';

import 'analysis_models.dart';

/// Persisted state of the analysis stack in the `settings` table (written from the app and from the background
/// isolate, which both open the same database file).
class AnalysisStore {
  AnalysisStore(this.db);

  final OxwaldDatabase db;

  static const pcaKey = 'analysis.style_pca';
  static const pcaMetaKey = 'analysis.style_pca_meta';
  static const failuresKey = 'analysis.failures';
  static const lastRunKey = 'analysis.last_run';
  static const ctxModelKey = 'analysis.ctx_model';
  static const ctxMetaKey = 'analysis.ctx_model_meta';

  SettingsDao get _s => db.settingsDao;

  /// Music tracks with an embedding of [modelVer].
  Future<int> analyzedCount(String modelVer) async {
    final r = await db
        .customSelect(
          'SELECT COUNT(*) AS c FROM embedding e JOIN track t ON t.id = e.track_id '
          "WHERE e.model_ver = ? AND t.kind = 'music' AND t.hidden = 0 AND t.missing_since IS NULL",
          variables: [Variable<String>(modelVer)],
        )
        .getSingle();
    return r.read<int>('c');
  }

  /// Music tracks the analysis applies to (same filter as `EmbeddingsDao.pendingTrackIds`).
  Future<int> analyzableCount() async {
    final r = await db
        .customSelect(
          "SELECT COUNT(*) AS c FROM track WHERE kind = 'music' AND hidden = 0 AND missing_since IS NULL "
          'AND drm_protected = 0',
        )
        .getSingle();
    return r.read<int>('c');
  }

  // ---------------------------------------------------------------- style projector

  /// The fitted PCA and the facts about it, or null if none (or it belongs to another model version).
  Future<({Uint8List bytes, PcaMeta meta})?> loadPca(String modelVer) async {
    final raw = await _s.getString(pcaKey);
    final metaRaw = await _s.getString(pcaMetaKey);
    if (raw == null || metaRaw == null) return null;
    try {
      final meta = PcaMeta.fromJson(jsonDecode(metaRaw) as Map<String, Object?>);
      if (meta.modelVer != modelVer) return null;
      return (bytes: base64Decode(raw), meta: meta);
    } on FormatException {
      return null;
    }
  }

  Future<void> savePca(Uint8List bytes, PcaMeta meta) => db.transaction(() async {
    await _s.setString(pcaKey, base64Encode(bytes));
    await _s.setString(pcaMetaKey, jsonEncode(meta.toJson()));
  });

  Future<void> markPcaBackfilled(PcaMeta meta) =>
      _s.setString(pcaMetaKey, jsonEncode(meta.copyWith(backfilled: true).toJson()));

  // ---------------------------------------------------------------- failures

  /// Failure counts per track id for [modelVer] (reset when the model version changes).
  Future<Map<int, int>> loadFailures(String modelVer) async {
    final raw = await _s.getString(failuresKey);
    if (raw == null) return {};
    try {
      final j = jsonDecode(raw) as Map<String, Object?>;
      if (j['modelVer'] != modelVer) return {};
      final counts = j['counts'] as Map<String, Object?>;
      return {for (final e in counts.entries) int.parse(e.key): (e.value as num).toInt()};
    } on Object {
      return {};
    }
  }

  Future<void> saveFailures(String modelVer, Map<int, int> counts) => _s.setString(
    failuresKey,
    jsonEncode({
      'modelVer': modelVer,
      'counts': {
        for (final e in counts.entries)
          if (e.value > 0) '${e.key}': e.value,
      },
    }),
  );

  // ---------------------------------------------------------------- last run

  Future<AnalysisRunStats?> lastRun() async {
    final raw = await _s.getString(lastRunKey);
    if (raw == null) return null;
    try {
      return AnalysisRunStats.decode(raw);
    } on Object {
      return null;
    }
  }

  Future<void> saveLastRun(AnalysisRunStats s) => _s.setString(lastRunKey, s.encode());

  // ---------------------------------------------------------------- context model

  Future<Uint8List?> loadContextModelBytes() async {
    final raw = await _s.getString(ctxModelKey);
    if (raw == null) return null;
    try {
      return base64Decode(raw);
    } on FormatException {
      return null;
    }
  }

  Future<void> saveContextModel(Uint8List bytes, Map<String, Object?> meta) => db.transaction(() async {
    await _s.setString(ctxModelKey, base64Encode(bytes));
    await _s.setString(ctxMetaKey, jsonEncode(meta));
  });

  Future<Map<String, Object?>?> contextModelMeta() async {
    final raw = await _s.getString(ctxMetaKey);
    if (raw == null) return null;
    try {
      return jsonDecode(raw) as Map<String, Object?>;
    } on Object {
      return null;
    }
  }
}

/// Facts about the stored style PCA.
class PcaMeta {
  const PcaMeta({required this.modelVer, required this.fittedOnCount, required this.fittedAt, this.backfilled = false});

  factory PcaMeta.fromJson(Map<String, Object?> j) => PcaMeta(
    modelVer: j['modelVer']! as String,
    fittedOnCount: (j['count']! as num).toInt(),
    fittedAt: (j['fittedAt']! as num).toInt(),
    backfilled: j['backfilled'] == true,
  );

  final String modelVer;

  /// Analysed tracks in the library when it was fitted (for the «library grew ≥ 20 %» rule).
  final int fittedOnCount;
  final int fittedAt;

  /// All stored style blobs were re-projected with this PCA.
  final bool backfilled;

  PcaMeta copyWith({bool? backfilled}) => PcaMeta(
    modelVer: modelVer,
    fittedOnCount: fittedOnCount,
    fittedAt: fittedAt,
    backfilled: backfilled ?? this.backfilled,
  );

  Map<String, Object?> toJson() => {
    'modelVer': modelVer,
    'count': fittedOnCount,
    'fittedAt': fittedAt,
    'backfilled': backfilled,
  };
}
