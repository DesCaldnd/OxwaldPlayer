import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  late OxwaldDatabase db;
  late TracksDao dao;
  setUp(() {
    db = openTestDb();
    dao = db.tracksDao;
  });
  tearDown(() => db.close());

  test('markMissing / clearMissing / missingIds / missingSince', () async {
    final ids = await dao.upsertAll([track('/m/a.mp3'), track('/m/b.mp3'), track('/m/c.mp3')]);
    expect(await dao.missingIds(), isEmpty);
    await dao.markMissing([ids[0], ids[2]], 100);
    await dao.markMissing([ids[0]], 200);
    expect(await dao.missingIds(), [ids[0], ids[2]]);
    expect(await dao.missingSince(ids[0]), 100, reason: 'first time kept');
    expect(await dao.missingSince(ids[1]), isNull);
    expect(await dao.missingSince(999), isNull);
    await dao.clearMissing([ids[2]]);
    expect(await dao.missingIds(), [ids[0]]);
    await dao.markMissing([], 1);
  });

  test('listings exclude missing tracks unless asked', () async {
    final f = await db.foldersDao.ensurePath('/m');
    final ids = await dao.upsertAll([
      track('/m/a.mp3', title: 'Alpha', folderId: f, headHash: 'h'),
      track('/m/b.mp3', title: 'Alpha two', folderId: f),
    ]);
    await dao.markMissing([ids[0]], 5);

    expect((await dao.all()).map((t) => t.id), [ids[1]]);
    expect(await dao.all(const TrackFilter(includeMissing: true)), hasLength(2));
    expect((await dao.watchAll().first).map((t) => t.id), [ids[1]]);
    expect((await dao.search('alpha')).map((t) => t.id), [ids[1]]);
    expect(await dao.search('alpha', filter: const TrackFilter(includeMissing: true)), hasLength(2));
    expect((await dao.byIds(ids)).map((t) => t.id), [ids[1]]);
    expect((await dao.byIds(ids, includeMissing: true)).map((t) => t.id), ids);
    expect(await dao.tracksInFolder(f), hasLength(1));
    expect(await dao.tracksInFolder(f, includeMissing: true), hasLength(2));
    expect(await dao.tracksInFolder(f, recursive: true), hasLength(1));
    expect((await dao.fileIndex()).keys, ['/m/b.mp3']);
    expect(await dao.fileIndex(includeMissing: true), hasLength(2));
    // Point lookups and move candidates still see it.
    expect(await dao.byId(ids[0]), isNotNull);
    expect(await dao.byPath('/m/a.mp3'), isNotNull);
    expect(await dao.byHeadHash('h', 200000), hasLength(1));

    final counts = await db.foldersDao.withTrackCounts();
    expect(counts.single.direct, 1);

    final p = await db.playlistsDao.create('P');
    await db.playlistsDao.addTracks(p, ids);
    expect((await db.playlistsDao.entries(p)).map((e) => e.track.id), [ids[1]]);
    expect(await db.playlistsDao.entries(p, includeMissing: true), hasLength(2));
    expect(await db.playlistsDao.watchEntries(p).first, hasLength(1));

    expect(await db.embeddingsDao.pendingTrackIds('v1'), [ids[1]]);
  });

  test('upsertAll by path makes a missing row present; updateTrack does not', () async {
    final ids = await dao.upsertAll([track('/m/a.mp3'), track('/m/b.mp3')]);
    await dao.markMissing(ids, 5);
    await dao.updateTrack((await dao.byId(ids[1]))!.copyWith(title: 'X'));
    expect(await dao.missingSince(ids[1]), 5);
    await dao.upsertAll([track('/m/a.mp3', title: 'back')]);
    expect(await dao.missingIds(), [ids[1]]);
  });

  test('purgeMissing deletes old missing tracks with their stats', () async {
    final ids = await dao.upsertAll([track('/m/a.mp3'), track('/m/b.mp3'), track('/m/c.mp3')]);
    await db.playEventsDao.insert(event('e', ids[0]));
    await dao.markMissing([ids[0]], 10);
    await dao.markMissing([ids[1]], 20);
    expect(await dao.purgeMissing(10), isEmpty);
    expect(await dao.purgeMissing(15), [ids[0]]);
    expect(await dao.byId(ids[0]), isNull);
    expect(await db.statsDao.statsFor(ids[0]), isNull);
    expect(await dao.missingIds(), [ids[1]]);
    expect(await dao.byId(ids[2]), isNotNull);
  });

  test('folder mtimes', () async {
    final a = await db.foldersDao.ensurePath('/m/a');
    expect(await db.foldersDao.mtimes(), isEmpty);
    await db.foldersDao.setMtime(a, 42);
    expect(await db.foldersDao.mtimes(), {'/m/a': 42});
    expect((await db.foldersDao.byId(a))!.mtime, 42);
    await db.foldersDao.setMtime(a, null);
    expect(await db.foldersDao.mtimes(), isEmpty);
  });
}
