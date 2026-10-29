import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';

final testClock = FakeClock(DateTime.utc(2026, 1, 1));

OxwaldDatabase openTestDb() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return OxwaldDatabase(NativeDatabase.memory(), clock: testClock);
}

Track track(
  String path, {
  int id = 0,
  String title = 'T',
  String artist = '',
  String album = '',
  String? headHash,
  int durationMs = 200000,
  int? folderId,
  TrackKind kind = TrackKind.music,
  bool hidden = false,
  int addedAt = 1,
  int? trackNo,
}) => Track(
  id: id,
  path: path,
  size: 100,
  mtime: 10,
  durationMs: durationMs,
  title: title,
  artist: artist,
  album: album,
  headHash: headHash,
  folderId: folderId,
  kind: kind,
  hidden: hidden,
  addedAt: addedAt,
  trackNo: trackNo,
);

PlayEvent event(
  String id,
  int trackId, {
  int startedAt = 1000,
  int playedMs = 60000,
  int durationMs = 200000,
  EndReason endReason = EndReason.completed,
  ListeningContext? context,
}) => PlayEvent(
  id: id,
  trackId: trackId,
  startedAt: startedAt,
  endedAt: startedAt + playedMs,
  playedMs: playedMs,
  durationMs: durationMs,
  endReason: endReason,
  source: PlaySource.library,
  context: context,
);
