import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/integration/analysis/analysis_log.dart';
import 'package:oxwald_data/oxwald_data.dart';

import 'analysis_fakes.dart';

void main() {
  late OxwaldDatabase db;
  var now = 1000;

  setUp(() {
    db = openMemoryDb();
    now = 1000;
  });
  tearDown(() => db.close());

  AnalysisLog log({String source = 'app', int capacity = 5}) =>
      AnalysisLog(db, source: source, capacity: capacity, nowMs: () => now++);

  test('stores events in the settings table, oldest first, and formats them', () async {
    final l = log();
    expect(await l.add('job_start', 'hello'), isTrue);
    expect(await l.add('track_ok', '#1 1.2 s'), isTrue);
    final e = await l.entries();
    expect(e.map((x) => x.kind), ['job_start', 'track_ok']);
    expect(e.first.source, 'app');
    expect(e.first.message, 'hello');
    final keys = (await db.settingsDao.all()).keys.where((k) => k.startsWith(AnalysisLog.keyPrefix));
    expect(keys, hasLength(2), reason: 'one row per event, in the device-only settings namespace');
    expect(await l.text(), allOf(contains('[app] job_start: hello'), contains('track_ok: #1 1.2 s'), contains('\n')));
  });

  test('keeps only the last `capacity` events', () async {
    final l = log(capacity: 5);
    for (var i = 0; i < 12; i++) {
      await l.add('e', 'n$i');
    }
    final e = await l.entries();
    expect(e.map((x) => x.message), ['n7', 'n8', 'n9', 'n10', 'n11']);
  });

  test('same millisecond keeps the write order', () async {
    final l = AnalysisLog(db, nowMs: () => 5, capacity: 100);
    for (var i = 0; i < 20; i++) {
      await l.add('e', '$i');
    }
    expect((await l.entries()).map((x) => x.message), [for (var i = 0; i < 20; i++) '$i']);
  });

  test('long messages are cut, corrupt rows are skipped, clear empties the journal', () async {
    final l = log();
    await l.add('e', 'x' * 5000);
    expect((await l.entries()).single.message.length, AnalysisLog.maxMessageLength + 1);
    await db.settingsDao.setString('${AnalysisLog.keyPrefix}0000000000001.000-x', 'not json');
    expect(await l.entries(), hasLength(1));
    await l.clear();
    expect(await l.entries(), isEmpty);
    expect(await l.text(), '');
  });

  test('add never throws, even when storing fails', () async {
    await db.customStatement('DROP TABLE settings');
    expect(await log().add('e', 'm'), isFalse);
  });

  test('hasEvent filters by kind, time and source prefix', () async {
    final w = log(source: 'worker.now');
    await w.add('worker_start', 'x');
    final at = (await w.entries()).single.at;
    expect(await w.hasEvent('worker_start', sinceMs: at, sourcePrefix: 'worker'), isTrue);
    expect(await w.hasEvent('worker_start', sinceMs: at + 1), isFalse);
    expect(await w.hasEvent('worker_start', sinceMs: 0, sourcePrefix: 'app'), isFalse);
    expect(await w.hasEvent('other', sinceMs: 0), isFalse);
  });

  test('two connections (app and worker isolate) both append without losing events', () async {
    final dir = await Directory.systemTemp.createTemp('oxw_log');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/db.sqlite');
    final a = OxwaldDatabase(NativeDatabase(file));
    final b = OxwaldDatabase(NativeDatabase(file));
    addTearDown(a.close);
    addTearDown(b.close);
    final la = AnalysisLog(a, source: 'app', capacity: 100);
    final lb = AnalysisLog(b, source: 'worker.now', capacity: 100);
    for (var i = 0; i < 10; i++) {
      await la.add('e', 'a$i');
      await lb.add('e', 'b$i');
    }
    final all = await la.entries();
    expect(all, hasLength(20));
    expect(all.where((e) => e.source == 'worker.now'), hasLength(10));
  });
}
