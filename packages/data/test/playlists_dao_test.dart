import 'package:oxwald_data/oxwald_data.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  late OxwaldDatabase db;
  late PlaylistsDao dao;
  late List<int> t;
  setUp(() async {
    db = openTestDb();
    dao = db.playlistsDao;
    t = await db.tracksDao.upsertAll([for (var i = 0; i < 5; i++) track('/$i', title: 't$i')]);
  });
  tearDown(() => db.close());

  Future<List<int>> order(int p) async => (await dao.items(p)).map((i) => i.trackId).toList();

  test('create / byId / all / rename / cover / rule / delete', () async {
    final now = testClock.nowMs();
    final id = await dao.create('Zeta', isAuto: true, rule: '{}', cover: 'c');
    final p = (await dao.byId(id))!;
    expect(p.name, 'Zeta');
    expect(p.isAuto, isTrue);
    expect(p.rule, '{}');
    expect(p.cover, 'c');
    expect(p.createdAt, now);
    await dao.create('Alpha');
    expect((await dao.all()).map((p) => p.name), ['Alpha', 'Zeta']);
    testClock.advance(const Duration(seconds: 5));
    await dao.rename(id, 'Beta');
    await dao.setCover(id, null);
    await dao.setRule(id, '{"a":1}');
    final r = (await dao.byId(id))!;
    expect(r.name, 'Beta');
    expect(r.cover, isNull);
    expect(r.rule, '{"a":1}');
    expect(r.updatedAt, now + 5000);
    await dao.addTracks(id, [t[0]]);
    await dao.deletePlaylist(id);
    expect(await dao.byId(id), isNull);
    expect(await dao.items(id), isEmpty);
  });

  test('watchAll emits', () async {
    final exp = expectLater(
      dao.watchAll().map((l) => l.map((p) => p.name).toList()),
      emitsInOrder([
        <String>[],
        ['A'],
      ]),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await dao.create('A');
    await exp;
  });

  test('addTracks appends in order with increasing pos', () async {
    final p = await dao.create('P');
    final ids = await dao.addTracks(p, [t[0], t[1]]);
    expect(ids, hasLength(2));
    await dao.addTracks(p, [t[2], t[0]]);
    final items = await dao.items(p);
    expect(items.map((i) => i.trackId), [t[0], t[1], t[2], t[0]]);
    final pos = items.map((i) => i.pos).toList();
    expect([...pos]..sort(), pos);
    expect(pos.toSet(), hasLength(4));
    expect(await dao.count(p), 4);
  });

  test('entries join tracks; watchEntries emits', () async {
    final p = await dao.create('P');
    await dao.addTracks(p, [t[3], t[1]]);
    final e = await dao.entries(p);
    expect(e.map((x) => x.track.title), ['t3', 't1']);
    expect(e.first.item.playlistId, p);
    final exp = expectLater(dao.watchEntries(p).map((l) => l.length), emitsInOrder([2, 3]));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await dao.addTracks(p, [t[4]]);
    await exp;
  });

  test('moveItem between neighbours, to start and to end', () async {
    final p = await dao.create('P');
    final i = await dao.addTracks(p, [t[0], t[1], t[2], t[3]]);
    await dao.moveItem(i[3], afterItemId: i[0], beforeItemId: i[1]);
    expect(await order(p), [t[0], t[3], t[1], t[2]]);
    await dao.moveItem(i[2], beforeItemId: i[0]);
    expect(await order(p), [t[2], t[0], t[3], t[1]]);
    await dao.moveItem(i[0], afterItemId: i[1]);
    expect(await order(p), [t[2], t[3], t[1], t[0]]);
  });

  test('moveItem rebalances when neighbours have no room', () async {
    final p = await dao.create('P');
    final i = await dao.addTracks(p, [t[0], t[1], t[2]]);
    await db.customStatement("UPDATE playlist_item SET pos = 'm'");
    // Ties are broken by id, so the order is i0, i1, i2.
    await dao.moveItem(i[2], afterItemId: i[0], beforeItemId: i[1]);
    expect(await order(p), [t[0], t[2], t[1]]);
    final pos = (await dao.items(p)).map((x) => x.pos).toSet();
    expect(pos, hasLength(3));
  });

  test('removeItems', () async {
    final p = await dao.create('P');
    final i = await dao.addTracks(p, [t[0], t[1], t[2]]);
    expect(await dao.removeItems([i[1]]), 1);
    expect(await order(p), [t[0], t[2]]);
  });

  test('duplicates', () async {
    final p = await dao.create('P');
    await dao.addTracks(p, [t[0], t[1], t[1]]);
    expect(await dao.duplicates(p, [t[1], t[2], t[0]]), {t[0], t[1]});
    expect(await dao.duplicates(p, []), isEmpty);
  });

  test('deleting a track removes its playlist items', () async {
    final p = await dao.create('P');
    await dao.addTracks(p, [t[0], t[1]]);
    await db.tracksDao.deleteByIds([t[0]]);
    expect(await order(p), [t[1]]);
  });
}
