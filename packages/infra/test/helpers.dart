import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_library/oxwald_library.dart';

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
  String genre = '',
  String? headHash,
  int durationMs = 200000,
  int? folderId,
  TrackKind kind = TrackKind.music,
  bool kindManual = false,
  bool hidden = false,
  String? coverRef,
}) => Track(
  id: id,
  path: path,
  size: 100,
  mtime: 10,
  durationMs: durationMs,
  title: title,
  artist: artist,
  album: album,
  genre: genre,
  headHash: headHash,
  folderId: folderId,
  kind: kind,
  kindManual: kindManual,
  hidden: hidden,
  coverRef: coverRef,
  addedAt: 1,
);

PlayEvent event(String id, int trackId, {int playedMs = 60000}) => PlayEvent(
  id: id,
  trackId: trackId,
  startedAt: 1000,
  endedAt: 1000 + playedMs,
  playedMs: playedMs,
  durationMs: 200000,
  endReason: EndReason.completed,
  source: PlaySource.library,
);

/// In-memory file system: files are path → content; directories are implied.
class FakeFs implements FileSystemPort {
  final files = <String, ({String content, int mtime})>{};
  var dirMtime = 1;

  void put(String path, String content, {int mtime = 1000}) {
    files[path] = (content: content, mtime: mtime);
    dirMtime++;
  }

  void move(String from, String to) {
    files[to] = files.remove(from)!;
    dirMtime++;
  }

  void removeFile(String path) {
    files.remove(path);
    dirMtime++;
  }

  bool _isDir(String p) => files.keys.any((f) => f.startsWith('$p/'));

  @override
  Future<List<FsChild>> listDir(String dir) async {
    final names = <String, bool>{};
    for (final f in files.keys) {
      if (!f.startsWith('$dir/')) continue;
      final rest = f.substring(dir.length + 1);
      final i = rest.indexOf('/');
      names[i < 0 ? rest : rest.substring(0, i)] = i >= 0;
    }
    return [for (final e in names.entries) FsChild(e.key, isDirectory: e.value)];
  }

  @override
  Future<FsStat?> stat(String path) async {
    final f = files[path];
    if (f != null) return FsStat(size: f.content.length, mtimeMs: f.mtime);
    if (_isDir(path)) return FsStat(size: 0, mtimeMs: dirMtime, isDirectory: true);
    return null;
  }

  @override
  Future<Uint8List> readHead(String path, int maxBytes) async => Uint8List.fromList(utf8.encode(files[path]!.content));

  @override
  Future<bool> exists(String path) async => files.containsKey(path) || _isDir(path);
}

/// Tags: duration by path (default 200 s); chapters optional.
class FakeTags implements TagReaderPort {
  final durations = <String, int>{};
  final chapters = <String, List<EmbeddedChapter>>{};
  final genres = <String, String>{};

  @override
  Future<TagData> read(String path) async => TagData(
    title: path.substring(path.lastIndexOf('/') + 1),
    durationMs: durations[path] ?? 200000,
    chapters: chapters[path] ?? const [],
    genre: genres[path] ?? '',
  );
}
