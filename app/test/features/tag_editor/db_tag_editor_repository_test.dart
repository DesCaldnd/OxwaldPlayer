import 'dart:math';
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/tag_editor.dart';
import 'package:oxwald_app/features/tag_editor/data/db_tag_editor_repository.dart';
import 'package:oxwald_app/features/tag_editor/data/platform_tag_writer.dart';
import 'package:oxwald_app/features/tag_editor/logic/tag_backup.dart';
import 'package:oxwald_app/features/tag_editor/logic/tag_form.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_platform/oxwald_platform.dart' as platform;

import '../../fakes/fakes.dart';
import 'tag_editor_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeClock clock;
  late OxwaldDatabase db;
  late FakeTagWriter writer;
  late Map<int, Uint8List> covers;
  late DbTagEditorRepository repo;

  Future<List<int>> seed(int n, {String artist = 'Old Artist'}) => db.tracksDao.upsertAll([
    for (var i = 1; i <= n; i++)
      fakeTrack(
        0,
        title: 'Track $i',
        artist: artist,
        album: 'Old Album',
        path: '/m/file$i.mp3',
        year: 2000,
        trackNo: 99,
      ),
  ]);

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    clock = FakeClock(DateTime.utc(2026, 10, 29, 12));
    db = OxwaldDatabase(NativeDatabase.memory(), clock: clock);
    writer = FakeTagWriter();
    covers = {};
    repo = DbTagEditorRepository(db, writer, coverReader: (t) async => covers[t.id], random: Random(1));
  });
  tearDown(() => db.close());

  test('apply: backs up, writes once, updates rows, reports', () async {
    final ids = await seed(3);
    final tracks = await repo.loadTracks(ids);
    final form = TagFormState.fromTracks(tracks).withText(TagKey.artist, 'New').numberSequentially();
    final report = await repo.apply(form.toEdits());

    expect(writer.calls, hasLength(1));
    expect(writer.calls.single.map((r) => r.path), ['/m/file1.mp3', '/m/file2.mp3', '/m/file3.mp3']);
    expect(writer.calls.single.first.fields, {TagKey.artist: 'New', TagKey.trackNo: 1});
    expect(report.okCount, 3);
    expect(report.failedCount, 0);
    expect(report.failures, isEmpty);
    final after = await repo.loadTracks(ids);
    expect(after.map((t) => t.artist), everyElement('New'));
    expect(after.map((t) => t.trackNo), [1, 2, 3]);
    expect(after.first.album, 'Old Album');

    final backup = await db.tagBackupDao.batchById(report.batchId);
    expect(backup.keys, unorderedEquals(ids));
    final b = TrackBackup.tryParse(backup[ids.first]!)!;
    expect(b.fields, {TagKey.artist: 'Old Artist', TagKey.trackNo: 99});
    expect(b.coverChanged, isFalse);
    final info = (await repo.lastBatchInfo())!;
    expect(info.batchId, report.batchId);
    expect(info.trackCount, 3);
    expect(info.createdAt, DateTime.fromMillisecondsSinceEpoch(clock.nowMs()));
  });

  test('partial failure: failed files keep their rows and have no backup', () async {
    final ids = await seed(4);
    writer.failPaths.addAll({'/m/file2.mp3', '/m/file4.mp3'});
    final form = TagFormState.fromTracks(await repo.loadTracks(ids)).withText(TagKey.genre, 'Jazz');
    final report = await repo.apply(form.toEdits());

    expect(report.okCount, 2);
    expect(report.failedCount, 2);
    expect(report.failures.map((f) => f.path), ['/m/file2.mp3', '/m/file4.mp3']);
    expect(report.failures.first.error, 'unsupported');
    expect((await repo.loadTracks(ids)).map((t) => t.genre), ['Jazz', '', 'Jazz', '']);
    expect((await db.tagBackupDao.batchById(report.batchId)).keys, [ids[0], ids[2]]);
    expect((await repo.lastBatchInfo())!.trackCount, 2);
  });

  test('all files fail: nothing changes and no backup is left', () async {
    final ids = await seed(2);
    writer.failPaths.addAll({'/m/file1.mp3', '/m/file2.mp3'});
    final form = TagFormState.fromTracks(await repo.loadTracks(ids)).withText(TagKey.genre, 'Jazz');
    final report = await repo.apply(form.toEdits());
    expect(report.okCount, 0);
    expect(await repo.lastBatchInfo(), isNull);
    expect((await repo.loadTracks(ids)).map((t) => t.genre), ['', '']);
  });

  test('a thrown writer error (consent declined) fails the whole batch', () async {
    final ids = await seed(2);
    writer.throwError = PlatformException(code: 'consent_failed', message: 'declined');
    final form = TagFormState.fromTracks(await repo.loadTracks(ids)).withText(TagKey.genre, 'Jazz');
    final report = await repo.apply(form.toEdits());
    expect(report.failedCount, 2);
    expect(report.failures.first.error, contains('consent_failed'));
    expect(await repo.lastBatchInfo(), isNull);
  });

  test('a short writer answer counts the missing files as failed', () async {
    final ids = await seed(3);
    writer.shortBy = 1;
    final form = TagFormState.fromTracks(await repo.loadTracks(ids)).withText(TagKey.genre, 'Jazz');
    final report = await repo.apply(form.toEdits());
    expect(report.okCount, 2);
    expect(report.failures.single.error, 'no result');
  });

  test('unknown track ids and an empty batch', () async {
    final ids = await seed(1);
    final report = await repo.apply([
      const TrackTagEdit(999, fields: {TagKey.genre: 'x'}),
      TrackTagEdit(ids.first, fields: const {TagKey.genre: 'x'}),
    ]);
    expect(report.okCount, 1);
    expect(report.failures.single.error, 'track not found');
    final empty = await repo.apply(const []);
    expect(empty.outcomes, isEmpty);
    expect(writer.calls, hasLength(1));
    expect(await repo.loadTracks([999]), isEmpty);
    expect(await repo.trackCover(999), isNull);
  });

  test('undo restores tags in files and DB, then drops the backup', () async {
    final ids = await seed(3);
    final form = TagFormState.fromTracks(
      await repo.loadTracks(ids),
    ).withText(TagKey.artist, 'New').numberSequentially();
    await repo.apply(form.toEdits());
    writer.calls.clear();

    final report = await repo.undoLast();
    expect(report.isUndo, isTrue);
    expect(report.okCount, 3);
    expect(writer.calls, hasLength(1));
    expect(writer.calls.single.first.fields, {TagKey.artist: 'Old Artist', TagKey.trackNo: 99});
    final after = await repo.loadTracks(ids);
    expect(after.map((t) => t.artist), everyElement('Old Artist'));
    expect(after.map((t) => t.trackNo), everyElement(99));
    expect(await repo.lastBatchInfo(), isNull);
    final again = await repo.undoLast();
    expect(again.outcomes, isEmpty);
    expect(again.isUndo, isTrue);
  });

  test('undo restores values that were empty before by clearing them', () async {
    final ids = await seed(1);
    final form = TagFormState.fromTracks(
      await repo.loadTracks(ids),
    ).withText(TagKey.genre, 'Jazz').withText(TagKey.discNo, '2');
    await repo.apply(form.toEdits());
    await repo.undoLast();
    final t = (await repo.loadTracks(ids)).single;
    expect(t.genre, '');
    expect(t.discNo, isNull);
    expect(writer.calls.last.single.fields, {TagKey.genre: '', TagKey.discNo: null});
  });

  test('undo with a partial failure keeps the backup of the failed files only', () async {
    final ids = await seed(3);
    final form = TagFormState.fromTracks(await repo.loadTracks(ids)).withText(TagKey.artist, 'New');
    await repo.apply(form.toEdits());
    writer.failPaths.add('/m/file2.mp3');
    final report = await repo.undoLast();
    expect(report.okCount, 2);
    expect(report.failures.single.path, '/m/file2.mp3');
    expect((await repo.loadTracks(ids)).map((t) => t.artist), ['Old Artist', 'New', 'Old Artist']);
    expect((await repo.lastBatchInfo())!.trackCount, 1);
    writer.failPaths.clear();
    expect((await repo.undoLast()).okCount, 1);
    expect((await repo.loadTracks(ids)).map((t) => t.artist), everyElement('Old Artist'));
  });

  test('undo skips tracks that left the library', () async {
    final ids = await seed(2);
    final form = TagFormState.fromTracks(await repo.loadTracks(ids)).withText(TagKey.artist, 'New');
    await repo.apply(form.toEdits());
    await db.tracksDao.deleteByIds([ids.first]);
    final report = await repo.undoLast();
    expect(report.okCount, 1);
    expect(report.failures.single.error, 'track not found');
    expect(await repo.lastBatchInfo(), isNull);
  });

  test('undo with a corrupt backup row reports it', () async {
    final ids = await seed(1);
    await db.tagBackupDao.saveBatch('${clock.nowMs()}-abc', {ids.first: 'not json'});
    final report = await repo.undoLast();
    expect(report.failures.single.error, 'bad backup');
  });

  test('cover: old cover is backed up and restored, removal is undone', () async {
    final ids = await seed(2);
    covers[ids[0]] = Uint8List.fromList([1, 2, 3]);
    final form = TagFormState.fromTracks(await repo.loadTracks(ids)).withCover(CoverOpSet(Uint8List.fromList([9])));
    final report = await repo.apply(form.toEdits());
    expect((writer.calls.single.first.cover as CoverReplaced).bytes, [9]);
    final backups = await db.tagBackupDao.batchById(report.batchId);
    expect(TrackBackup.tryParse(backups[ids[0]]!)!.cover, [1, 2, 3]);
    expect(TrackBackup.tryParse(backups[ids[1]]!)!.cover, isNull);

    await repo.undoLast();
    final restore = writer.calls.last;
    expect((restore[0].cover as CoverReplaced).bytes, [1, 2, 3]);
    expect(restore[1].cover, isA<CoverRemoved>());
  });

  test('cover reader failures count as "no cover"; no reader means no cover', () async {
    final ids = await seed(1);
    final failing = DbTagEditorRepository(db, writer, coverReader: (_) => throw StateError('io'));
    expect(await failing.trackCover(ids.first), isNull);
    expect(await DbTagEditorRepository(db, writer).trackCover(ids.first), isNull);
    covers[ids.first] = Uint8List.fromList([5]);
    expect(await repo.trackCover(ids.first), [5]);
  });

  test('backups expire after 7 days', () async {
    final ids = await seed(2);
    final form = TagFormState.fromTracks(await repo.loadTracks(ids)).withText(TagKey.artist, 'New');
    final report = await repo.apply(form.toEdits());

    clock.advance(const Duration(days: 6, hours: 23));
    expect(await repo.lastBatchInfo(), isNotNull);
    clock.advance(const Duration(hours: 2));
    expect(await repo.lastBatchInfo(), isNull);
    expect(await db.tagBackupDao.batchById(report.batchId), isEmpty);
    expect((await repo.undoLast()).outcomes, isEmpty);
  });

  test('a new batch purges old backups and becomes the last one', () async {
    final ids = await seed(1);
    final first = await repo.apply([
      TrackTagEdit(ids.first, fields: const {TagKey.genre: 'A'}),
    ]);
    clock.advance(const Duration(days: 8));
    final second = await repo.apply([
      TrackTagEdit(ids.first, fields: const {TagKey.genre: 'B'}),
    ]);
    expect(await db.tagBackupDao.batchById(first.batchId), isEmpty);
    expect((await repo.lastBatchInfo())!.batchId, second.batchId);
    clock.advance(const Duration(minutes: 5));
    final third = await repo.apply([
      TrackTagEdit(ids.first, fields: const {TagKey.genre: 'C'}),
    ]);
    expect((await repo.lastBatchInfo())!.batchId, third.batchId);
    expect(third.batchId, isNot(second.batchId));
  });

  test('acceptance (§14.2 stage 2): a batch of 50 tracks without errors, one writer call, fully undoable', () async {
    final ids = await seed(50);
    var form = TagFormState.fromTracks(await repo.loadTracks(ids));
    form = form
        .withText(TagKey.artist, 'Северный Свет')
        .withText(TagKey.album, 'Северное сияние')
        .withText(TagKey.year, '2024');
    form = form.numberSequentially(pad: 2).withCover(CoverOpSet(tinyPng));
    final report = await repo.apply(form.toEdits());

    expect(writer.calls, hasLength(1));
    expect(writer.calls.single, hasLength(50));
    expect(report.outcomes, hasLength(50));
    expect(report.failedCount, 0);
    final after = await repo.loadTracks(ids);
    expect(after.map((t) => t.artist).toSet(), {'Северный Свет'});
    expect(after.map((t) => t.album).toSet(), {'Северное сияние'});
    expect(after.map((t) => t.year).toSet(), {2024});
    expect(after.map((t) => t.trackNo), [for (var i = 1; i <= 50; i++) i]);
    expect((await repo.lastBatchInfo())!.trackCount, 50);

    final undo = await repo.undoLast();
    expect(undo.okCount, 50);
    expect(undo.failedCount, 0);
    final restored = await repo.loadTracks(ids);
    expect(restored.map((t) => t.artist).toSet(), {'Old Artist'});
    expect(restored.map((t) => t.year).toSet(), {2000});
    expect(restored.map((t) => t.trackNo).toSet(), {99});
  });

  group('TrackBackup / batch ids', () {
    test('json round trip and rejection of garbage', () {
      final t = fakeTrack(1, year: 1999, trackNo: 3);
      final b = TrackBackup.of(t, [TagKey.year, TagKey.title], coverChanged: true, cover: Uint8List.fromList([7]));
      final r = TrackBackup.tryParse(b.toJson())!;
      expect(r.fields, {TagKey.year: 1999, TagKey.title: 'Track 1'});
      expect(r.cover, [7]);
      expect(r.toEdit(5).trackId, 5);
      expect(TrackBackup.tryParse('[]'), isNull);
      expect(TrackBackup.tryParse('{"fields": 1}'), isNull);
      expect(TrackBackup.tryParse('{"fields": {"year": "x"}}'), isNull);
      expect(TrackBackup.tryParse('{"fields": {"title": 5}}'), isNull);
      expect(TrackBackup.tryParse('{"fields": {}, "coverChanged": true, "cover": "@@@"}'), isNull);
      expect(TrackBackup.tryParse('{"fields": {}}')!.toEdit(1).cover, isA<CoverUnchanged>());
      expect(TrackBackup.tryParse('{"fields": {}}')!.toEdit(1).isEmpty, isTrue);
    });

    test('batch id carries the timestamp', () {
      final id = newBatchId(1700000000000, Random(3));
      expect(id, startsWith('1700000000000-'));
      expect(batchTime(id), DateTime.fromMillisecondsSinceEpoch(1700000000000));
      expect(batchTime('foreign'), isNull);
      expect(newBatchId(1, Random(3)), isNot(newBatchId(1, Random(4))));
    });
  });

  group('PlatformTagWriter', () {
    const channel = MethodChannel(platform.MediaFilesPlatform.channelName);
    tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null),
    );

    test('maps requests and results', () async {
      Map<Object?, Object?>? sent;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
        sent = call.arguments as Map<Object?, Object?>;
        return [
          {'ok': true, 'path': '/a.mp3'},
          {'ok': false, 'path': '/b.mp3', 'code': 'unsupported', 'error': 'opus'},
          {'ok': false, 'path': '/c.mp3', 'code': 'declined'},
        ];
      });
      final w = PlatformTagWriter(platform.MediaFilesPlatform());
      final results = await w.writeTags([
        const TagWriteRequest('/a.mp3', fields: {TagKey.year: 2000, TagKey.albumArtist: 'X'}),
        TagWriteRequest('/b.mp3', cover: CoverReplaced(Uint8List.fromList([1]))),
        const TagWriteRequest('/c.mp3', cover: CoverChange.removed),
      ]);
      expect(results.map((r) => r.ok), [true, false, false]);
      expect(results[1].message, 'opus');
      expect(results[2].message, isNotEmpty);
      final edits = sent!['edits']! as List;
      expect((edits[0] as Map)['fields'], {'year': 2000, 'albumArtist': 'X'});
      expect((edits[1] as Map)['cover'], [1]);
      expect((edits[2] as Map)['removeCover'], true);
    });
  });
}
