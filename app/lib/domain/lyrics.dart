import 'package:oxwald_core/oxwald_core.dart';

/// One timed lyric line; [text] may be empty (instrumental gap).
class LyricLine {
  const LyricLine(this.timeMs, this.text);

  final int timeMs;
  final String text;

  @override
  bool operator ==(Object other) => other is LyricLine && other.timeMs == timeMs && other.text == text;

  @override
  int get hashCode => Object.hash(timeMs, text);

  @override
  String toString() => 'LyricLine($timeMs, $text)';
}

/// Lyrics of a track: time-synced lines and/or plain text (at least one is non-null).
class Lyrics {
  const Lyrics({this.synced, this.plain});

  final List<LyricLine>? synced;
  final String? plain;

  bool get isSynced => synced != null && synced!.isNotEmpty;
  bool get isEmpty => !isSynced && (plain == null || plain!.trim().isEmpty);

  /// Text lines for plain display (synced lines joined when only synced exist).
  String get displayText => plain ?? (synced ?? const []).map((l) => l.text).join('\n');
}

/// Where lyrics came from.
enum LyricsSource { embedded, sidecar, lrclib }

class LyricsResult {
  const LyricsResult(this.lyrics, this.source, {this.savedAsLrc = false});

  final Lyrics lyrics;
  final LyricsSource source;

  /// Downloaded and stored next to the track as `.lrc`.
  final bool savedAsLrc;
}

enum LyricsLookupStatus {
  /// [LyricsLookup.result] is set.
  found,

  /// Nothing found (cached for 7 days).
  notFound,

  /// Online lookup is not allowed right now (no network, or no user request / Wi-Fi setting).
  skipped,

  /// Network/server failure; not cached.
  failed,
}

class LyricsLookup {
  const LyricsLookup(this.status, [this.result]);

  final LyricsLookupStatus status;
  final LyricsResult? result;
}

/// Lyrics source chain (§5.5): embedded tags → sidecar `.lrc` → LRCLIB.
abstract interface class LyricsRepository {
  /// Embedded tags, then sidecar file; no network.
  Future<LyricsResult?> local(Track track);

  /// [local], then online when [userInitiated] or auto-on-Wi-Fi allows it.
  Future<LyricsLookup> resolve(Track track, {bool userInitiated = false});

  /// Whether a manual online lookup can run now (network available).
  Future<bool> onlineLookupAllowed();
}

/// Default binding: no lyrics anywhere (entry point stays hidden).
class NoLyricsRepository implements LyricsRepository {
  const NoLyricsRepository();

  @override
  Future<LyricsResult?> local(Track track) async => null;

  @override
  Future<LyricsLookup> resolve(Track track, {bool userInitiated = false}) async =>
      const LyricsLookup(LyricsLookupStatus.skipped);

  @override
  Future<bool> onlineLookupAllowed() async => false;
}
