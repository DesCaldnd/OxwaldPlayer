import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_stats/oxwald_stats.dart';

const h = 3600000;
const day = 86400000;

/// UTC ms of a UTC wall time.
int utc(int y, [int m = 1, int d = 1, int hh = 0, int mm = 0]) => DateTime.utc(y, m, d, hh, mm).millisecondsSinceEpoch;

/// Zone with offset [before] until each transition instant, then the next
/// offset (like a tzdb rule list).
class TransitionZone extends LocalTimeZone {
  const TransitionZone(this.initialMs, this.transitions);

  final int initialMs;

  /// (utc instant, offset from then on), ascending.
  final List<(int, int)> transitions;

  @override
  int offsetMs(int utcMs) {
    var o = initialMs;
    for (final (at, off) in transitions) {
      if (utcMs >= at) o = off;
    }
    return o;
  }
}

/// Central European time for 2026: +1, DST +2 from 29 Mar 01:00 UTC to 25 Oct 01:00 UTC.
final berlin2026 = TransitionZone(h, [(utc(2026, 3, 29, 1), 2 * h), (utc(2026, 10, 25, 1), h)]);

/// A zone whose DST starts at local midnight: −3 → −2 at 2026-11-01 00:00 local
/// (03:00 UTC), so 1 Nov local starts at 01:00; ends 2027-02-21 00:00 local
/// (−2 → −3 at 02:00 UTC) so 20 Feb 23:00–24:00 happens twice.
final midnightDst = TransitionZone(-3 * h, [(utc(2026, 11, 1, 3), -2 * h), (utc(2027, 2, 21, 2), -3 * h)]);

Track track(
  int id, {
  String title = '',
  String artist = '',
  String albumArtist = '',
  String album = '',
  String? path,
  TrackKind kind = TrackKind.music,
  bool hidden = false,
  int addedAt = 0,
  int durationMs = 200000,
}) => Track(
  id: id,
  path: path ?? '/music/t$id.mp3',
  size: 1,
  mtime: 0,
  durationMs: durationMs,
  title: title.isEmpty ? 'T$id' : title,
  artist: artist,
  albumArtist: albumArtist,
  album: album,
  kind: kind,
  hidden: hidden,
  addedAt: addedAt,
);

var _seq = 0;

PlayEvent ev(
  int trackId,
  int startedAt, {
  int playedMs = 120000,
  int durationMs = 200000,
  EndReason reason = EndReason.completed,
  String? id,
}) => PlayEvent(
  id: id ?? 'e${_seq++}',
  trackId: trackId,
  startedAt: startedAt,
  endedAt: startedAt + playedMs,
  playedMs: playedMs,
  durationMs: durationMs,
  endReason: reason,
  source: PlaySource.library,
);

/// A quick skip (next before 30 s): not counted.
PlayEvent skip(int trackId, int startedAt, {String? id}) =>
    ev(trackId, startedAt, playedMs: 5000, reason: EndReason.next, id: id);

FakeClock clockAt(int utcMs) => FakeClock(DateTime.fromMillisecondsSinceEpoch(utcMs, isUtc: true));
