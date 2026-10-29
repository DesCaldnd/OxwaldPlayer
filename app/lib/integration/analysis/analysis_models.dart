import 'dart:convert';

/// Where an analysis run is.
enum AnalysisPhase { idle, analyzing, fittingStyle, backfillingStyle, indexing, done }

/// Live progress of [AnalysisRunner] (also sent from the background isolate to the app as a WorkManager progress map).
class AnalysisRunProgress {
  const AnalysisRunProgress({
    required this.done,
    required this.total,
    this.failed = 0,
    this.currentTrackId,
    this.currentTitle,
    this.phase = AnalysisPhase.analyzing,
    this.avgTrackMs,
  });

  factory AnalysisRunProgress.fromJson(Map<String, Object?> j) => AnalysisRunProgress(
    done: (j['done'] as num?)?.toInt() ?? 0,
    total: (j['total'] as num?)?.toInt() ?? 0,
    failed: (j['failed'] as num?)?.toInt() ?? 0,
    currentTrackId: (j['trackId'] as num?)?.toInt(),
    currentTitle: j['title'] as String?,
    phase: AnalysisPhase.values.asNameMap()[j['phase']] ?? AnalysisPhase.analyzing,
    avgTrackMs: (j['avgMs'] as num?)?.toDouble(),
  );

  /// Tracks analysed with the current models, including those from earlier runs (so a resumed run continues the
  /// counter: «3 120 / 4 830»).
  final int done;

  /// Analysable music tracks (analysed + queued in this run).
  final int total;

  /// Failed tracks in this run.
  final int failed;
  final int? currentTrackId;
  final String? currentTitle;
  final AnalysisPhase phase;

  /// Average analysis time per track in this run, ms.
  final double? avgTrackMs;

  bool get finished => phase == AnalysisPhase.done || phase == AnalysisPhase.idle;

  Map<String, Object?> toJson() => {
    'done': done,
    'total': total,
    'failed': failed,
    'trackId': ?currentTrackId,
    'title': ?currentTitle,
    'phase': phase.name,
    'avgMs': ?avgTrackMs,
  };

  @override
  String toString() => 'AnalysisRunProgress($done/$total, failed $failed, ${phase.name})';
}

/// Result of one [AnalysisRunner.run]; the last one is kept in settings for the debug line.
class AnalysisRunStats {
  const AnalysisRunStats({
    required this.startedAt,
    required this.durationMs,
    required this.processed,
    required this.failed,
    required this.skippedBroken,
    required this.remaining,
    required this.analyzedTotal,
    this.avgTrackMs,
    this.cancelled = false,
    this.projectorFitted = false,
    this.reindexed = false,
    this.error,
  });

  factory AnalysisRunStats.fromJson(Map<String, Object?> j) => AnalysisRunStats(
    startedAt: (j['startedAt'] as num?)?.toInt() ?? 0,
    durationMs: (j['durationMs'] as num?)?.toInt() ?? 0,
    processed: (j['processed'] as num?)?.toInt() ?? 0,
    failed: (j['failed'] as num?)?.toInt() ?? 0,
    skippedBroken: (j['skippedBroken'] as num?)?.toInt() ?? 0,
    remaining: (j['remaining'] as num?)?.toInt() ?? 0,
    analyzedTotal: (j['analyzedTotal'] as num?)?.toInt() ?? 0,
    avgTrackMs: (j['avgTrackMs'] as num?)?.toDouble(),
    cancelled: j['cancelled'] == true,
    projectorFitted: j['projectorFitted'] == true,
    reindexed: j['reindexed'] == true,
    error: j['error'] as String?,
  );

  factory AnalysisRunStats.decode(String s) => AnalysisRunStats.fromJson(jsonDecode(s) as Map<String, Object?>);

  /// Wall-clock start, ms since epoch.
  final int startedAt;
  final int durationMs;

  /// Tracks analysed successfully in this run.
  final int processed;

  /// Tracks that failed in this run (retried in later runs, up to the attempt limit).
  final int failed;

  /// Pending tracks not attempted because they already failed too many times.
  final int skippedBroken;

  /// Pending tracks left after the run (cancelled / broken / failed).
  final int remaining;

  /// Tracks with an embedding of the current model version after the run.
  final int analyzedTotal;

  /// Mean analysis time per successfully analysed track, ms (spec target ≤ 1500 on a 2023 phone).
  final double? avgTrackMs;
  final bool cancelled;
  final bool projectorFitted;
  final bool reindexed;
  final String? error;

  Map<String, Object?> toJson() => {
    'startedAt': startedAt,
    'durationMs': durationMs,
    'processed': processed,
    'failed': failed,
    'skippedBroken': skippedBroken,
    'remaining': remaining,
    'analyzedTotal': analyzedTotal,
    'avgTrackMs': ?avgTrackMs,
    'cancelled': cancelled,
    'projectorFitted': projectorFitted,
    'reindexed': reindexed,
    'error': ?error,
  };

  String encode() => jsonEncode(toJson());

  /// One line for the settings debug row, e.g. `Анализ: 120 треков, 1.42 с/трек, ошибок 2`.
  String get debugLine {
    final avg = avgTrackMs == null ? '—' : '${(avgTrackMs! / 1000).toStringAsFixed(2)} с/трек';
    final err = error == null ? '' : ', ошибка: ${error!.length <= 80 ? error : '${error!.substring(0, 80)}…'}';
    return 'Анализ: $processed треков, $avg, ошибок $failed${cancelled ? ', прерван' : ''}$err';
  }

  @override
  String toString() => debugLine;
}

/// «3 120» — thousands separated by a no-break space.
String formatCount(int n) {
  final s = n.abs().toString();
  final b = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(' ');
    b.write(s[i]);
  }
  return b.toString();
}

/// Notification text «3 120 / 4 830».
String progressText(int done, int total) => '${formatCount(done)} / ${formatCount(total)}';
