import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/playlists.dart';
import 'package:oxwald_app/integration/playlists/db_playlists_repository.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_infra/oxwald_infra.dart';

OxwaldDatabase openDb() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return OxwaldDatabase(NativeDatabase.memory(), clock: FakeClock(DateTime.utc(2026)));
}

Track t(String path, {String album = '', String? coverRef, int durationMs = 1000}) => Track(
  id: 0,
  path: path,
  size: 1,
  mtime: 1,
  durationMs: durationMs,
  title: path.split('/').last,
  artist: 'A',
  albumArtist: '',
  album: album,
  addedAt: 1,
  coverRef: coverRef,
);

class _FailingService extends PlaylistService {
  _FailingService(super.db);

  @override
  Future<Map<AutoPlaylistKind, int>> ensureAutoPlaylists({
    Iterable<AutoPlaylistKind> kinds = AutoPlaylistKind.values,
  }) => Future.error(StateError('boom'));
}

void main() {
  late OxwaldDatabase db;
  late DbPlaylistsRepository repo;
  late Directory tmp;
  late List<int> ids;

  setUp(() async {
    db = openDb();
    repo = DbPlaylistsRepository(db);
    tmp = await Directory.systemTemp.createTemp('pl_test');
    ids = await db.tracksDao.upsertAll([
      t('/m/a.mp3', album: 'X', coverRef: '/m/cover.jpg', durationMs: 1000),
      t('/m/b.mp3', album: 'Y', coverRef: 'embedded', durationMs: 2000),
      t('/m/c.mp3', album: 'Z', durationMs: 3000),
      t('/m/d.mp3', durationMs: 4000),
    ]);
  });
  tearDown(() async {
    await db.close();
    await tmp.delete(recursive: true);
  });

  Future<List<PlaylistSummary>> first() => repo.watchPlaylists().first;

  test('watchPlaylists ensures autoplaylists once and lists them before manual ones', () async {
    final id = await repo.create('Mine', trackIds: [ids[0], ids[1], ids[1]]);
    final list = await first();
    final autos = list.where((p) => p.isAuto).toList();
    expect(autos.map((p) => p.autoKind), AutoPlaylistKind.values);
    expect(list.take(autos.length).every((p) => p.isAuto), isTrue);
    final mine = list.singleWhere((p) => p.id == id);
    expect(mine.isAuto, isFalse);
    expect(mine.autoKind, isNull);
    expect(mine.trackCount, 2);
    expect(mine.totalMs, 3000);
    expect(mine.coverRefs, ['/m/cover.jpg', 'embedded:/m/b.mp3']);
    expect(mine.customCover, isNull);
    // second subscription does not duplicate the autoplaylists
    expect((await first()).where((p) => p.isAuto), hasLength(autos.length));
    // never played: all tracks
    expect(autos.singleWhere((p) => p.autoKind == AutoPlaylistKind.neverPlayed).trackCount, 4);
  });

  test('unreadable auto rule is skipped', () async {
    final id = await db.playlistsDao.create('Weird', isAuto: true, rule: '{"kind":"nope"}');
    expect((await first()).any((p) => p.id == id), isFalse);
  });

  test('create dedupes, rename, cover and delete', () async {
    final id = await repo.create('P', trackIds: [ids[0], ids[0], 999]);
    expect((await repo.watchTracks(id).first).map((e) => e.track.id), [ids[0]]);
    await repo.rename(id, 'Q');
    await repo.setCover(id, '/img.png');
    var p = (await first()).singleWhere((p) => p.id == id);
    expect((p.name, p.customCover), ('Q', '/img.png'));
    await repo.setCover(id, null);
    p = (await first()).singleWhere((p) => p.id == id);
    expect(p.customCover, isNull);
    await repo.setCover(id, '');
    expect((await first()).singleWhere((p) => p.id == id).customCover, isNull);
    await repo.delete(id);
    expect((await first()).any((p) => p.id == id), isFalse);
    expect(await repo.watchTracks(id).first, isEmpty);
  });

  test('addTracks follows duplicate policies', () async {
    final id = await repo.create('P', trackIds: [ids[0]]);
    var r = await repo.addTracks(id, [ids[0], ids[1]]);
    expect(r.needsConfirmation, isTrue);
    expect(r.check.alreadyIn, [ids[0]]);
    expect(r.addedTrackIds, isEmpty);
    r = await repo.addTracks(id, [ids[0], ids[1]], policy: PlaylistDuplicatePolicy.skipDuplicates);
    expect(r.addedTrackIds, [ids[1]]);
    r = await repo.addTracks(id, [ids[0], ids[1]], policy: PlaylistDuplicatePolicy.addAll);
    expect(r.addedTrackIds, [ids[0], ids[1]]);
    r = await repo.addTracks(id, [ids[2]]);
    expect(r.addedTrackIds, [ids[2]]);
    expect((await repo.watchTracks(id).first).map((e) => e.track.id), [ids[0], ids[1], ids[0], ids[1], ids[2]]);
    await expectLater(repo.addTracks(9999, [ids[0]]), throwsArgumentError);
  });

  test('move and removeItems reorder a manual playlist', () async {
    final id = await repo.create('P', trackIds: ids);
    var items = await repo.watchTracks(id).first;
    expect(items.every((e) => e.itemId != null), isTrue);
    final it = [for (final e in items) e.itemId!];
    await repo.move(id, it[3], beforeItemId: it[0]);
    await repo.move(id, it[0], afterItemId: it[2]);
    items = await repo.watchTracks(id).first;
    expect(items.map((e) => e.itemId), [it[3], it[1], it[2], it[0]]);
    await repo.move(id, it[3], afterItemId: it[0]);
    items = await repo.watchTracks(id).first;
    expect(items.map((e) => e.itemId), [it[1], it[2], it[0], it[3]]);
    await repo.removeItems(id, [it[1], it[0]]);
    expect((await repo.watchTracks(id).first).map((e) => e.itemId), [it[2], it[3]]);
  });

  test('manual stream re-emits on changes', () async {
    final id = await repo.create('P');
    final seen = <int>[];
    final sub = repo.watchTracks(id).listen((l) => seen.add(l.length));
    await pumpEventQueue();
    await repo.addTracks(id, [ids[0], ids[1]]);
    await pumpEventQueue();
    await sub.cancel();
    expect(seen, containsAllInOrder([0, 2]));
  });

  test('auto playlist evaluates the rule and re-emits on stats changes', () async {
    final liked = (await first()).singleWhere((p) => p.autoKind == AutoPlaylistKind.liked);
    expect(liked.trackCount, 0);
    final lists = <List<PlaylistTrack>>[];
    final sub = repo.watchTracks(liked.id).listen(lists.add);
    await pumpEventQueue();
    expect(lists.last, isEmpty);
    await db.statsDao.setRating(ids[2], Rating.like);
    await pumpEventQueue(times: 50);
    await sub.cancel();
    expect(lists.last.map((e) => e.track.id), [ids[2]]);
    expect(lists.last.single.itemId, isNull);
    expect((await first()).singleWhere((p) => p.id == liked.id).trackCount, 1);
  });

  test('watchPlaylists re-emits after changes and reports errors of the preparation', () async {
    final counts = <int>[];
    final sub = repo.watchPlaylists().listen((l) => counts.add(l.length));
    await pumpEventQueue(times: 50);
    final before = counts.last;
    await repo.create('New');
    await pumpEventQueue(times: 50);
    await sub.cancel();
    expect(counts.last, before + 1);

    final r = DbPlaylistsRepository(db, service: _FailingService(db));
    await expectLater(r.watchPlaylists(), emitsError(isA<StateError>()));
  });

  test('import reads an m3u file and reports unresolved entries', () async {
    final file = File('${tmp.path}/in.m3u8')
      ..writeAsStringSync('#EXTM3U\n#PLAYLIST:Imported\n/m/b.mp3\n/m/a.mp3\n/nowhere.mp3\n');
    final r = await repo.importM3u(file.path);
    expect((r.name, r.added, r.unresolved), ('Imported', 2, 1));
    expect((await repo.watchTracks(r.playlistId).first).map((e) => e.track.id), [ids[1], ids[0]]);
    await expectLater(repo.importM3u('${tmp.path}/missing.m3u'), throwsArgumentError);
  });

  test('export writes <name>.m3u8 (manual and auto) creating the directory', () async {
    final id = await repo.create('My/List', trackIds: [ids[0], ids[2]]);
    final dir = '${tmp.path}/out/sub';
    final path = await repo.exportM3u(id, dir);
    expect(path, '$dir/My_List.m3u8');
    final text = File(path).readAsStringSync();
    expect(text, startsWith('#EXTM3U'));
    expect(text, contains('a.mp3'));
    expect(text, contains('c.mp3'));
    final never = (await first()).firstWhere((p) => p.autoKind == AutoPlaylistKind.neverPlayed);
    final p2 = await repo.exportM3u(never.id, dir);
    expect(File(p2).readAsStringSync(), contains('d.mp3'));
  });
}
