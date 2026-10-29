import 'dart:math' as math;
import 'dart:typed_data';

import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_reco/oxwald_reco.dart';

const h = 3600000;
const day = 86400000;
const minute = 60000;

/// 2026-10-29 12:00 UTC.
final nowMs = DateTime.utc(2026, 10, 29, 12).millisecondsSinceEpoch;

Track track(int id, {String artist = '', TrackKind kind = TrackKind.music, bool hidden = false, int? addedAt}) =>
    Track(
      id: id,
      path: '/music/t$id.mp3',
      size: 1,
      mtime: 0,
      durationMs: 200000,
      title: 'T$id',
      artist: artist,
      kind: kind,
      hidden: hidden,
      addedAt: addedAt ?? nowMs - 365 * day,
    );

const ctxEveningHome = ListeningContext(
  dayPart: DayPart.evening,
  hour: 20,
  dayType: DayType.workday,
  season: Season.autumn,
  dayOfYear: 302,
  place: Place.home,
);

const ctxMorningWork = ListeningContext(
  dayPart: DayPart.morning,
  hour: 8,
  dayType: DayType.workday,
  season: Season.autumn,
  dayOfYear: 302,
  place: Place.work,
);

var _eid = 0;

PlayEvent play(
  int trackId,
  int startedAt, {
  int playedMs = 200000,
  EndReason endReason = EndReason.completed,
  ListeningContext? context,
}) => PlayEvent(
  id: 'e${_eid++}',
  trackId: trackId,
  startedAt: startedAt,
  endedAt: startedAt + playedMs,
  playedMs: playedMs,
  durationMs: 200000,
  endReason: endReason,
  source: PlaySource.library,
  context: context,
);

PlayEvent skip(int trackId, int startedAt, {ListeningContext? context}) =>
    play(trackId, startedAt, playedMs: 5000, endReason: EndReason.next, context: context);

Float32List randomVec(math.Random r, int n) => Float32List.fromList([for (var i = 0; i < n; i++) r.nextDouble() * 2 - 1]);

TrackVectors randomVectors(math.Random r, {int mood = 70, int style = 64}) =>
    TrackVectors(mood: randomVec(r, mood), style: randomVec(r, style), valence: 1 + 8 * r.nextDouble(), arousal: 5);

/// Library of [n] random vectors, ids 1..n.
Map<int, TrackVectors> randomLibrary(int n, {int seed = 1, int mood = 70, int style = 64}) {
  final r = math.Random(seed);
  return {for (var i = 1; i <= n; i++) i: randomVectors(r, mood: mood, style: style)};
}
