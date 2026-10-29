import 'dart:convert';

import 'package:drift/drift.dart' show Variable;
import 'package:oxwald_data/oxwald_data.dart';

/// One event of the analysis journal.
class AnalysisLogEntry {
  const AnalysisLogEntry({required this.at, required this.source, required this.kind, required this.message});

  factory AnalysisLogEntry.fromJson(Map<String, Object?> j) => AnalysisLogEntry(
    at: (j['t'] as num?)?.toInt() ?? 0,
    source: j['s'] as String? ?? '?',
    kind: j['k'] as String? ?? '?',
    message: j['m'] as String? ?? '',
  );

  /// Wall clock, ms since epoch.
  final int at;

  /// Who wrote it: `worker.now`, `worker.periodic` (WorkManager isolate) or `app` (main isolate).
  final String source;

  /// Short machine-readable event name: `job_start`, `models`, `track_ok`, `track_fail`, `job_end`…
  final String kind;
  final String message;

  Map<String, Object?> toJson() => {'t': at, 's': source, 'k': kind, 'm': message};

  /// `2026-05-01 12:00:03.120 [worker.now] track_ok: …` (local time).
  String format() {
    final d = DateTime.fromMillisecondsSinceEpoch(at);
    String two(int n) => n.toString().padLeft(2, '0');
    final stamp =
        '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}:${two(d.second)}'
        '.${d.millisecond.toString().padLeft(3, '0')}';
    return '$stamp [$source] $kind: $message';
  }

  @override
  String toString() => format();
}

/// Durable ring buffer of the last [capacity] analysis events, kept in the `settings` table so that both the WorkManager
/// isolate and the app write to it and the next device test can read exactly what happened.
///
/// Every event is its own row `device.analysis_log.<ms>.<seq>-<source>` (one atomic upsert, so two isolates cannot
/// overwrite each other's events the way a read-modify-write of one JSON value would); the oldest rows beyond
/// [capacity] are pruned after each write. The `device.` prefix keeps the rows out of «apply settings» on restore.
/// [add] never throws: the journal must not be able to break an analysis run.
class AnalysisLog {
  AnalysisLog(this.db, {this.source = 'app', this.capacity = defaultCapacity, int Function()? nowMs})
    : _nowMs = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch);

  static const keyPrefix = 'device.analysis_log.';
  static const defaultCapacity = 60;
  static const maxMessageLength = 700;

  final OxwaldDatabase db;
  final String source;
  final int capacity;
  final int Function() _nowMs;

  static int _seq = 0;

  /// Appends an event; returns false when it could not be stored.
  Future<bool> add(String kind, String message) async {
    try {
      final at = _nowMs();
      final text = message.length <= maxMessageLength ? message : '${message.substring(0, maxMessageLength)}…';
      final key = '$keyPrefix${at.toString().padLeft(13, '0')}.${(_seq++ % 1000).toString().padLeft(3, '0')}-$source';
      // customStatement does not notify drift streams: log rows must not wake every settings watcher.
      await db.customStatement('INSERT OR REPLACE INTO settings ("key", value) VALUES (?, ?)', [
        key,
        jsonEncode(AnalysisLogEntry(at: at, source: source, kind: kind, message: text).toJson()),
      ]);
      await db.customStatement(
        'DELETE FROM settings WHERE "key" GLOB \'$keyPrefix*\' AND "key" NOT IN '
        '(SELECT "key" FROM settings WHERE "key" GLOB \'$keyPrefix*\' ORDER BY "key" DESC LIMIT $capacity)',
      );
      return true;
    } on Object {
      return false;
    }
  }

  /// All stored events, oldest first.
  Future<List<AnalysisLogEntry>> entries() async {
    final rows = await db
        .customSelect(
          'SELECT value FROM settings WHERE "key" GLOB ? ORDER BY "key"',
          variables: [Variable<String>('$keyPrefix*')],
        )
        .get();
    final out = <AnalysisLogEntry>[];
    for (final r in rows) {
      try {
        out.add(AnalysisLogEntry.fromJson(jsonDecode(r.read<String>('value')) as Map<String, Object?>));
      } on Object {
        // A corrupt row is skipped, the rest of the journal stays readable.
      }
    }
    return out;
  }

  /// The journal as text (what the «Копировать» button puts into the clipboard); empty string when nothing is stored.
  Future<String> text() async => formatEntries(await entries());

  static String formatEntries(List<AnalysisLogEntry> entries) => entries.map((e) => e.format()).join('\n');

  Future<void> clear() => db.customStatement('DELETE FROM settings WHERE "key" GLOB \'$keyPrefix*\'');

  /// True when [source] (prefix match, e.g. `worker`) wrote an event of [kind] at or after [sinceMs].
  Future<bool> hasEvent(String kind, {required int sinceMs, String? sourcePrefix}) async {
    final all = await entries();
    return all.any(
      (e) => e.kind == kind && e.at >= sinceMs && (sourcePrefix == null || e.source.startsWith(sourcePrefix)),
    );
  }
}
