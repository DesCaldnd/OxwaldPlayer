import 'dart:typed_data';

import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_transfer/oxwald_transfer.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  late OxwaldDatabase src;
  late OxwaldDatabase dst;

  setUp(() {
    src = openDb();
    dst = openDb();
  });
  tearDown(() async {
    await src.close();
    await dst.close();
  });

  test('export → import into a fresh scanned library: everything is identical', () async {
    final ids = await seedSource(src);
    await seedState(src, ids);
    await seedSource(dst, reverse: true); // same files scanned in a different order: other ids

    final bytes = await exportBytes(
      src,
      options: const ExportOptions(appVersion: '1.2.3', device: 'Pixel 7'),
    );
    final reader = await readerOf(bytes);
    final m = reader.manifest;
    expect(m.formatVersion, 1);
    expect(m.appVersion, '1.2.3');
    expect(m.device, 'Pixel 7');
    expect(m.createdAt, testClock.nowMs());
    expect(m.counts['tracks'], 33);
    expect(m.counts['events'], 60);
    expect(m.counts['ratings'], 2);
    expect(m.counts['playlists'], 2);
    expect(m.counts['playlistItems'], 4);
    expect(m.counts['books'], 1);
    expect(m.counts['bookmarks'], 2);
    expect(m.counts['embeddings'], 5);
    expect(m.counts['audioFiles'], 0);
    expect(m.entries.map((e) => e.name), containsAll([tracksEntry, eventsEntry, embeddingsEntry, settingsEntry]));
    expect((await reader.verify()).ok, isTrue);

    final report = await BackupImporter(dst).import(reader);
    expect(report.total, 33);
    expect(report.matched, 33);
    expect(report.match.count(MatchMethod.path), 33);
    expect(report.unmatched, isEmpty);
    expect(report.summaryRu, 'Сопоставлено 33 из 33');
    expect(report.eventsAdded, 60);
    expect(report.eventsDuplicate, 0);
    expect(report.statsRecomputed, 20);
    expect(report.ratingsApplied, 2);
    expect(report.playlistsCreated, 2);
    expect(report.playlistItemsAdded, 4);
    expect(report.booksCreated, 1);
    expect(report.bookmarksAdded, 2);
    expect(report.queueRestored, isTrue);
    expect(report.embeddingsImported, 5);
    expect(report.settingsApplied, 2); // scan roots are a device hint
    expect(report.flagsUpdated, 2);

    final a = await snapshot(src), b = await snapshot(dst);
    // Settings: the device-specific hint is not applied.
    expect((a['settings']! as Map).remove('library.scan_roots'), isNotNull);
    expect(b, a);
    expect(await queueOf(dst), await queueOf(src));
  });

  test('importing the same archive twice changes nothing', () async {
    final ids = await seedSource(src);
    await seedState(src, ids);
    await seedSource(dst);
    final bytes = await exportBytes(src);
    await BackupImporter(dst).import(await readerOf(bytes));
    final first = await snapshot(dst);
    final r = await BackupImporter(dst).import(await readerOf(bytes));
    expect(await snapshot(dst), first);
    expect(r.eventsAdded, 0);
    expect(r.eventsDuplicate, 60);
    expect(r.playlistsCreated, 0);
    expect(r.playlistsMerged, 2);
    expect(r.playlistItemsAdded, 0);
    expect(r.booksCreated + r.booksUpdated, 0);
    expect(r.bookmarksAdded, 0);
    expect(r.embeddingsImported, 0);
    expect(r.queueRestored, isFalse);
    expect(r.settingsApplied, 0);
  });

  test('audio travels inside the archive and is restored before matching', () async {
    final ids = await seedSource(src);
    await seedState(src, ids);
    final files = <String, Uint8List>{
      for (var i = 0; i < 33; i++)
        (await src.tracksDao.byId(ids[i]))!.path: Uint8List.fromList(List.generate(20 + i, (j) => (i + j) & 255)),
    };
    final audio = MemoryAudio(files);
    final opts = const ExportOptions(audioFolders: ['/sdcard/Music', '/storage/emulated/0/Books/']);
    final est = await BackupExporter(src, audio: audio).estimate(opts);
    final total = files.values.fold(0, (a, b) => a + b.length);
    expect(est.audioBytes, total);

    final bytes = await exportBytes(src, options: opts, audio: audio);
    final reader = await readerOf(bytes);
    expect(reader.manifest.counts['audioFiles'], 33);
    expect(reader.manifest.counts['audioBytes'], total);
    expect((await reader.verify()).checked, reader.manifest.entries.length);

    // Fresh device: no tracks; the "rescan" after restoring the files creates them.
    final restorer = MemoryRestorer();
    var rescans = 0;
    final report = await BackupImporter(dst).import(
      reader,
      ImportOptions(
        audioRestorer: restorer,
        afterAudioRestore: () async {
          rescans++;
          await seedSource(dst, reverse: true);
        },
      ),
    );
    expect(rescans, 1);
    expect(report.audioRestored, 33);
    expect(report.matched, 33);
    for (final e in files.entries) {
      expect(restorer.out[e.key]!.toBytes(), e.value);
    }
    expect((await dst.playEventsDao.eventsBetween(0, 1 << 62)), hasLength(60));
  });

  test('audio selection: only files under the chosen folders and only readable ones', () async {
    await seedSource(src);
    final audio = MemoryAudio({
      '$musicRoot/a0/t0.mp3': utf('zero'),
      '$musicRoot/a1/t1.mp3': utf('one'),
      '/storage/emulated/0/Books/b/ch1.mp3': utf('book'),
    });
    final bytes = await exportBytes(
      src,
      options: const ExportOptions(audioFolders: ['/sdcard/Music/a0', '$musicRoot/a1']),
      audio: audio,
    );
    final r = await readerOf(bytes);
    expect(r.manifest.counts['audioFiles'], 2);
    final data = await r.readData();
    expect(data.tracks.where((t) => t.audio != null).map((t) => t.path), [
      '$musicRoot/a0/t0.mp3',
      '$musicRoot/a1/t1.mp3',
    ]);
    final restorer = MemoryRestorer()..skip.add('$musicRoot/a1/t1.mp3');
    final done = await r.restoreAudio(restorer);
    expect(done, ['$musicRoot/a0/t0.mp3']);
    expect(restorer.out.keys, ['$musicRoot/a0/t0.mp3']);
    expect(
      () => BackupExporter(src).export(MemorySink(), options: const ExportOptions(audioFolders: [musicRoot])),
      throwsStateError,
    );
  });

  test('optional parts: no embeddings, empty library', () async {
    final bytes = await exportBytes(src, options: const ExportOptions(includeEmbeddings: false));
    final r = await readerOf(bytes);
    expect(r.manifest.entry(embeddingsEntry), isNull);
    final d = await r.readData();
    expect(d.tracks, isEmpty);
    expect(d.queue, isNull);
    final rep = await BackupImporter(dst).import(r);
    expect(rep.total, 0);
    expect(rep.summaryRu, 'Сопоставлено 0 из 0');
    expect(rep.queueRestored, isFalse);
  });

  test('progress callback and manifest last', () async {
    final ids = await seedSource(src);
    await seedState(src, ids);
    final names = <String>[];
    final sink = MemorySink();
    await BackupExporter(src, audio: MemoryAudio({'$musicRoot/a0/t0.mp3': utf('x')}), clock: testClock).export(
      sink,
      options: const ExportOptions(audioFolders: [musicRoot]),
      onProgress: (n, b) => names.add(n),
    );
    expect(names.first, tracksEntry);
    expect(names, contains('audio/${ids[0]}/t0.mp3'));
    expect(names.last, manifestEntry);
    final z = await ZipReader.open(MemorySource(sink.toBytes()));
    expect(z.entries.last.name, manifestEntry);
  });
}
