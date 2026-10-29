import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  late OxwaldDatabase db;
  late FoldersDao dao;
  setUp(() {
    db = openTestDb();
    dao = db.foldersDao;
  });
  tearDown(() => db.close());

  test('normalize', () {
    expect(FoldersDao.normalize('/a//b/'), '/a/b');
    expect(FoldersDao.normalize('a/b'), 'a/b');
    expect(FoldersDao.normalize('/'), '/');
  });

  test('ensurePath creates the parent chain', () async {
    final id = await dao.ensurePath('/storage/music/rock/');
    final leaf = (await dao.byId(id))!;
    expect(leaf.path, '/storage/music/rock');
    final mid = (await dao.byId(leaf.parentId!))!;
    expect(mid.path, '/storage/music');
    final root = (await dao.byId(mid.parentId!))!;
    expect(root.path, '/storage');
    expect(root.parentId, isNull);
  });

  test('ensurePath is idempotent and reuses ancestors', () async {
    final a = await dao.ensurePath('/m/a');
    expect(await dao.ensurePath('/m//a'), a);
    final b = await dao.ensurePath('/m/b');
    expect((await dao.byId(b))!.parentId, (await dao.byPath('/m'))!.id);
  });

  test('ensurePath with relative paths', () async {
    final id = await dao.ensurePath('x/y');
    expect((await dao.byId(id))!.path, 'x/y');
    expect((await dao.byPath('x'))!.parentId, isNull);
  });

  test('ensurePath rejects empty / root', () {
    expect(() => dao.ensurePath('/'), throwsArgumentError);
    expect(() => dao.ensurePath(''), throwsArgumentError);
  });

  test('byPath / byId missing', () async {
    expect(await dao.byPath('/x'), isNull);
    expect(await dao.byId(1), isNull);
  });

  test('children', () async {
    await dao.ensurePath('/m/b');
    await dao.ensurePath('/m/a');
    await dao.ensurePath('/n');
    final roots = await dao.children(null);
    expect(roots.map((f) => f.path), ['/m', '/n']);
    final kids = await dao.children(roots.first.id);
    expect(kids.map((f) => f.path), ['/m/a', '/m/b']);
  });

  test('withTrackCounts direct and total, hidden excluded, kind filter', () async {
    final a = await dao.ensurePath('/m/a');
    final aa = await dao.ensurePath('/m/a/x');
    final b = await dao.ensurePath('/m/b');
    final ids = await db.tracksDao.upsertAll([
      track('/m/a/1', folderId: a),
      track('/m/a/2', folderId: a, kind: TrackKind.book),
      track('/m/a/x/3', folderId: aa),
      track('/m/b/4', folderId: b),
      track('/m/b/5', folderId: b),
      track('/loose'),
    ]);
    await db.tracksDao.setHidden([ids[4]], true);
    final r = {for (final f in await dao.withTrackCounts()) f.folder.path: f};
    expect(r.keys.toList(), ['/m', '/m/a', '/m/a/x', '/m/b']);
    expect(r['/m']!.direct, 0);
    expect(r['/m']!.total, 4);
    expect(r['/m/a']!.direct, 2);
    expect(r['/m/a']!.total, 3);
    expect(r['/m/b']!.total, 1);
    final books = {for (final f in await dao.withTrackCounts(kind: TrackKind.book)) f.folder.path: f.total};
    expect(books, {'/m': 1, '/m/a': 1, '/m/a/x': 0, '/m/b': 0});
  });

  test('withDirectTrackCounts: only folders with own visible tracks of the kind, ordered by path', () async {
    final a = await dao.ensurePath('/m/a');
    final x = await dao.ensurePath('/m/a/x');
    final b = await dao.ensurePath('/m/b');
    final c = await dao.ensurePath('/m/c');
    final ids = await db.tracksDao.upsertAll([
      track('/m/a/1', folderId: a),
      track('/m/a/2', folderId: a, kind: TrackKind.book),
      track('/m/a/x/3', folderId: x),
      track('/m/b/4', folderId: b),
      track('/m/b/5', folderId: b, hidden: true),
      track('/m/c/6', folderId: c),
      track('/loose'),
    ]);
    await db.tracksDao.markMissing([ids[5]], 5);
    final music = await dao.withDirectTrackCounts(kind: TrackKind.music);
    expect(
      [for (final f in music) (f.folder.path, f.direct, f.total)],
      [('/m/a', 1, 1), ('/m/a/x', 1, 1), ('/m/b', 1, 1)],
    );
    final any = {for (final f in await dao.withDirectTrackCounts()) f.folder.path: f.direct};
    expect(any, {'/m/a': 2, '/m/a/x': 1, '/m/b': 1});
    expect([for (final f in await dao.withDirectTrackCounts(kind: TrackKind.book)) f.folder.path], ['/m/a']);
  });

  test('deleteByIds cascades to children and nulls track folder', () async {
    final a = await dao.ensurePath('/m/a');
    final m = (await dao.byPath('/m'))!.id;
    final tid = (await db.tracksDao.upsertAll([track('/m/a/1', folderId: a)])).single;
    expect(await dao.deleteByIds([m]), 1);
    expect(await dao.byId(a), isNull);
    expect((await db.tracksDao.byId(tid))!.folderId, isNull);
  });
}
