import 'dart:async';
import 'dart:typed_data';

import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_library/oxwald_library.dart';

const sec = 1000;
const minute = 60 * sec;

class _File {
  _File(this.bytes, this.mtimeMs);
  Uint8List bytes;
  int mtimeMs;
}

/// In-memory file system. Every mutation advances an internal clock by one
/// second and bumps the parent folder mtime, like a real FS.
class FakeFileSystem implements FileSystemPort {
  final files = <String, _File>{};
  final dirs = <String, int>{};
  var _tick = 1;
  var statCalls = 0;
  var listCalls = 0;
  var headCalls = 0;
  final failStat = <String>{};
  final failList = <String>{};
  final failHead = <String>{};

  int _now() => (_tick++) * sec;

  void mkdir(String dir) {
    if (dir == '/' || dirs.containsKey(dir)) return;
    final parent = parentDir(dir);
    mkdir(parent);
    dirs[dir] = _now();
    if (parent != '/') dirs[parent] = _now();
  }

  /// Adds a file; content defaults to a unique byte pattern derived from [seed] or the path.
  void addFile(String path, {List<int>? bytes, String? seed}) {
    mkdir(parentDir(path));
    files[path] = _File(Uint8List.fromList(bytes ?? (seed ?? path).codeUnits), _now());
    dirs[parentDir(path)] = _now();
  }

  void remove(String path) {
    files.remove(path);
    dirs[parentDir(path)] = _now();
  }

  void rename(String from, String to) {
    final f = files.remove(from)!;
    dirs[parentDir(from)] = _now();
    mkdir(parentDir(to));
    files[to] = f;
    dirs[parentDir(to)] = _now();
  }

  /// Rewrites content in place: file mtime changes, folder mtime does not.
  void rewrite(String path, List<int> bytes) {
    files[path]!
      ..bytes = Uint8List.fromList(bytes)
      ..mtimeMs = _now();
  }

  @override
  Future<List<FsChild>> listDir(String dir) async {
    listCalls++;
    if (failList.contains(dir)) throw StateError('cannot list $dir');
    final prefix = dir == '/' ? '/' : '$dir/';
    final out = <FsChild>[];
    for (final d in dirs.keys) {
      if (d.startsWith(prefix) && !d.substring(prefix.length).contains('/')) {
        out.add(FsChild(d.substring(prefix.length), isDirectory: true));
      }
    }
    for (final f in files.keys) {
      if (f.startsWith(prefix) && !f.substring(prefix.length).contains('/')) {
        out.add(FsChild(f.substring(prefix.length)));
      }
    }
    return out;
  }

  @override
  Future<FsStat?> stat(String path) async {
    statCalls++;
    if (failStat.contains(path)) throw StateError('cannot stat $path');
    final f = files[path];
    if (f != null) return FsStat(size: f.bytes.length, mtimeMs: f.mtimeMs);
    final d = dirs[path];
    if (d != null) return FsStat(size: 0, mtimeMs: d, isDirectory: true);
    return null;
  }

  @override
  Future<Uint8List> readHead(String path, int maxBytes) async {
    headCalls++;
    if (failHead.contains(path)) throw StateError('cannot read $path');
    final b = files[path]!.bytes;
    return b.length <= maxBytes ? b : Uint8List.sublistView(b, 0, maxBytes);
  }

  @override
  Future<bool> exists(String path) async => files.containsKey(path) || dirs.containsKey(path);
}

class FakeMediaStore implements MediaStorePort {
  final entries = <MediaStoreEntry>[];
  final _changes = StreamController<void>.broadcast();
  var fail = false;

  void notify() => _changes.add(null);

  @override
  Future<List<MediaStoreEntry>> listAudio() async {
    if (fail) throw StateError('MediaStore unavailable');
    return List.of(entries);
  }

  @override
  Stream<void> get changes => _changes.stream;

  /// Mirrors a file of [fs] into MediaStore.
  void index(FakeFileSystem fs, String path, {int durationMs = 3 * minute, String? title, String? alias}) {
    final f = fs.files[path]!;
    entries.add(
      MediaStoreEntry(
        path: alias ?? path,
        size: f.bytes.length,
        mtimeMs: f.mtimeMs,
        durationMs: durationMs,
        title: title,
        artist: 'MS Artist',
        album: 'MS Album',
        mimeType: 'audio/mpeg',
      ),
    );
  }
}

class FakeTagReader implements TagReaderPort {
  final tags = <String, TagData>{};
  final reads = <String>[];
  final failing = <String>{};
  TagData fallback = const TagData(durationMs: 3 * minute);

  void move(String from, String to) {
    final t = tags.remove(from);
    if (t != null) tags[to] = t;
  }

  @override
  Future<TagData> read(String path) async {
    reads.add(path);
    if (failing.contains(path)) throw FormatException('corrupt tags in $path');
    return tags[path] ?? fallback;
  }
}

class InMemoryScanStore implements ScanStorePort {
  final tracks = <int, Track>{};
  final missing = <int>{};
  final folders = <String, (int, int?)>{};
  final batchSizes = <int>[];
  final changes = <ScanChange>[];
  final markedMissing = <int>[];
  final chapters = <int, List<EmbeddedChapter>>{};
  var _nextId = 1;
  var _nextFolder = 1;

  Iterable<Track> get present => tracks.values.where((t) => !missing.contains(t.id));
  Track byPath(String path) => present.firstWhere((t) => t.path == path);
  Track? maybeByPath(String path) => present.where((t) => t.path == path).firstOrNull;

  @override
  Future<List<Track>> loadTracks() async => present.toList();

  @override
  Future<Map<String, int>> loadFolderMtimes() async => {
    for (final MapEntry(:key, :value) in folders.entries)
      if (value.$2 != null) key: value.$2!,
  };

  @override
  Future<List<Track>> findByHeadHash(String headHash, int durationMs, {int toleranceMs = 1000}) async =>
      tracks.values.where((t) => t.headHash == headHash).toList();

  @override
  Future<Map<String, int>> ensureFolders(Map<String, int?> mtimeByPath) async {
    final out = <String, int>{};
    for (final MapEntry(key: path, value: mtime) in mtimeByPath.entries) {
      final cur = folders[path];
      final id = cur?.$1 ?? _nextFolder++;
      folders[path] = (id, mtime ?? cur?.$2);
      out[path] = id;
    }
    return out;
  }

  @override
  Future<void> upsertTracks(List<ScannedTrack> batch) async {
    batchSizes.add(batch.length);
    for (final s in batch) {
      changes.add(s.change);
      var t = s.track;
      if (t.id == 0) t = t.copyWith(id: _nextId++);
      tracks[t.id] = t;
      missing.remove(t.id);
      if (s.chapters.isNotEmpty) chapters[t.id] = s.chapters;
    }
  }

  @override
  Future<void> markMissing(List<int> trackIds) async {
    markedMissing.addAll(trackIds);
    missing.addAll(trackIds);
  }
}

class Harness {
  Harness({bool withMediaStore = true}) : media = withMediaStore ? FakeMediaStore() : null {
    scanner = LibraryScanner(
      store: store,
      fileSystem: fs,
      tagReader: tags,
      mediaStore: media,
      clock: FakeClock(DateTime.utc(2026, 10, 1)),
    );
  }

  final fs = FakeFileSystem();
  final tags = FakeTagReader();
  final store = InMemoryScanStore();
  final FakeMediaStore? media;
  late final LibraryScanner scanner;

  static const root = '/storage/emulated/0/Music';
  ScanConfig config = const ScanConfig(roots: [root]);

  Future<ScanResult> scan({ScanMode mode = ScanMode.incremental, ScanConfig? cfg}) =>
      scanner.scan(cfg ?? config, mode: mode);
}
