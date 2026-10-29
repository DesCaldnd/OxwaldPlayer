import 'dart:typed_data';

import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  late OxwaldDatabase db;
  setUp(() => db = openTestDb());
  tearDown(() => db.close());

  group('QueueStateDao', () {
    test('load empty, save, overwrite, savePosition, clear', () async {
      final dao = db.queueStateDao;
      expect(await dao.load(), isNull);
      await dao.savePosition(1, 1); // no row: no-op
      expect(await dao.load(), isNull);
      await dao.save(
        const SavedQueue(
          itemsJson: '[1,2]',
          shuffleItemsJson: '[2,1]',
          currentIdx: 1,
          seedsJson: '[7]',
          seenUntil: 3,
          modesJson: '{"r":"all"}',
          positionMs: 42,
        ),
      );
      var q = (await dao.load())!;
      expect(q.itemsJson, '[1,2]');
      expect(q.shuffleItemsJson, '[2,1]');
      expect(q.currentIdx, 1);
      expect(q.seedsJson, '[7]');
      expect(q.seenUntil, 3);
      expect(q.modesJson, '{"r":"all"}');
      expect(q.positionMs, 42);
      await dao.save(const SavedQueue(itemsJson: '[3]', currentIdx: 0, modesJson: '{}', positionMs: 0));
      q = (await dao.load())!;
      expect(q.itemsJson, '[3]');
      expect(q.shuffleItemsJson, isNull);
      expect(q.seenUntil, isNull);
      await dao.savePosition(0, 999);
      expect((await dao.load())!.positionMs, 999);
      final n = await db.customSelect('SELECT COUNT(*) AS c FROM queue_state').getSingle();
      expect(n.read<int>('c'), 1);
      await dao.clear();
      expect(await dao.load(), isNull);
    });
  });

  group('SettingsDao', () {
    test('strings', () async {
      final dao = db.settingsDao;
      expect(await dao.getString('k'), isNull);
      await dao.setString('k', 'v');
      await dao.setString('k', 'w');
      expect(await dao.getString('k'), 'w');
      expect(await dao.all(), {'k': 'w'});
      await dao.remove('k');
      expect(await dao.getString('k'), isNull);
    });

    test('typed helpers with fallbacks', () async {
      final dao = db.settingsDao;
      expect(await dao.getBool('b'), isNull);
      expect(await dao.getBool('b', fallback: true), isTrue);
      await dao.setBool('b', false);
      expect(await dao.getBool('b', fallback: true), isFalse);
      await dao.setBool('b', true);
      expect(await dao.getBool('b'), isTrue);
      await dao.setString('b', 'junk');
      expect(await dao.getBool('b', fallback: false), isFalse);

      expect(await dao.getInt('i', fallback: 3), 3);
      await dao.setInt('i', -12);
      expect(await dao.getInt('i'), -12);
      await dao.setString('i', 'x');
      expect(await dao.getInt('i'), isNull);

      expect(await dao.getDouble('d', fallback: 1.5), 1.5);
      await dao.setDouble('d', 0.25);
      expect(await dao.getDouble('d'), 0.25);
    });

    test('watchString', () async {
      final dao = db.settingsDao;
      final exp = expectLater(dao.watchString('k'), emitsInOrder([null, 'a']));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await dao.setString('k', 'a');
      await exp;
    });
  });

  group('TagBackupDao', () {
    test('saveBatch / batchById / batchIds / delete / purge', () async {
      final dao = db.tagBackupDao;
      final t0 = testClock.nowMs();
      await dao.saveBatch('b1', {1: '{"title":"a"}', 2: '{"title":"b"}'});
      testClock.advance(const Duration(seconds: 10));
      await dao.saveBatch('b2', {1: '{"title":"c"}'});
      await dao.saveBatch('b2', {1: '{"title":"d"}'});
      expect(await dao.batchById('b1'), {1: '{"title":"a"}', 2: '{"title":"b"}'});
      expect(await dao.batchById('b2'), {1: '{"title":"d"}'});
      expect(await dao.batchById('nope'), isEmpty);
      expect(await dao.batchIds(), ['b2', 'b1']);
      expect(await dao.purgeOlderThan(t0 + 1), 2);
      expect(await dao.batchById('b1'), isEmpty);
      expect(await dao.deleteBatch('b2'), 1);
      expect(await dao.batchIds(), isEmpty);
    });
  });

  group('DownloadCacheDao', () {
    test('put / get / fresh / purge', () async {
      final dao = db.downloadCacheDao;
      expect(await dao.get('w'), isNull);
      expect(await dao.fresh('w', 1000), isNull);
      final t0 = testClock.nowMs();
      await dao.put('w', '{"t":1}');
      final r = (await dao.get('w'))!;
      expect(r.json, '{"t":1}');
      expect(r.fetchedAt, t0);
      testClock.advance(const Duration(seconds: 2));
      expect(await dao.fresh('w', 5000), '{"t":1}');
      expect(await dao.fresh('w', 1000), isNull);
      await dao.put('w', '{"t":2}');
      expect(await dao.fresh('w', 0), '{"t":2}');
      expect(await dao.purgeOlderThan(testClock.nowMs() + 1), 1);
      expect(await dao.get('w'), isNull);
    });
  });

  group('EmbeddingsDao', () {
    EmbeddingRow emb(int trackId, String ver) => EmbeddingRow(
      trackId: trackId,
      backbone: Uint8List(2560),
      mood: Uint8List(140),
      style: Uint8List.fromList(List.filled(128, 7)),
      valence: 0.5,
      arousal: -0.25,
      modelVer: ver,
      analyzedAt: 9,
    );

    test('put / get / all / pending / delete', () async {
      final dao = db.embeddingsDao;
      final ids = await db.tracksDao.upsertAll([
        track('/1'),
        track('/2'),
        track('/3'),
        track('/4', kind: TrackKind.book),
        track('/5'),
      ]);
      await db.tracksDao.setHidden([ids[4]], true);
      await dao.put(emb(ids[0], 'v1'));
      await dao.put(emb(ids[1], 'v0'));
      final e = (await dao.get(ids[0]))!;
      expect(e.backbone.length, 2560);
      expect(e.style.first, 7);
      expect(e.valence, 0.5);
      expect(e.arousal, -0.25);
      expect(e.modelVer, 'v1');
      expect(await dao.all(), hasLength(2));
      expect(await dao.all(modelVer: 'v1'), hasLength(1));
      expect(await dao.pendingTrackIds('v1'), [ids[1], ids[2]]);
      await dao.put(emb(ids[1], 'v1'));
      expect(await dao.pendingTrackIds('v1'), [ids[2]]);
      expect(await dao.deleteFor(ids[0]), 1);
      expect(await dao.get(ids[0]), isNull);
    });
  });
}
