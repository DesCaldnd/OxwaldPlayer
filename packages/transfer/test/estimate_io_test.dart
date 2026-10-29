import 'dart:io';
import 'dart:typed_data';

import 'package:oxwald_transfer/oxwald_transfer.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  group('size estimate', () {
    test('«38,2 ГБ, ~25 мин по Wi-Fi» at the default 25 MB/s', () {
      final e = SizeEstimate.of(tracks: 5000, events: 50000, embeddings: 5000, audioBytes: 38200000000 - 15000000);
      expect(e.bytesPerSecond, defaultBytesPerSecond);
      expect(e.describe(), '38,2 ГБ, ~25 мин по Wi-Fi');
      expect(e.totalBytes, e.metadataBytes + e.audioBytes);
      expect(e.duration.inMinutes, 25);
      expect(e.describe(link: 'Bluetooth'), endsWith('по Bluetooth'));
    });

    test('depends on the assumed throughput', () {
      final slow = SizeEstimate.of(
        tracks: 0,
        events: 0,
        embeddings: 0,
        audioBytes: 1000000000,
        bytesPerSecond: 1000000,
      );
      expect(slow.duration.inSeconds, closeTo(1004, 5));
      expect(slow.describe(), '1 ГБ, ~17 мин по Wi-Fi');
    });

    test('formatters', () {
      expect(formatBytesRu(0), '0 Б');
      expect(formatBytesRu(999), '999 Б');
      expect(formatBytesRu(1500), '1,5 КБ');
      expect(formatBytesRu(12000), '12 КБ');
      expect(formatBytesRu(250 * 1000 * 1000), '250 МБ');
      expect(formatBytesRu(3250 * 1000 * 1000), '3,3 ГБ');
      expect(formatBytesRu(120 * 1000 * 1000 * 1000), '120 ГБ');
      expect(formatDurationRu(const Duration(seconds: 45)), '45 с');
      expect(formatDurationRu(const Duration(minutes: 25)), '25 мин');
      expect(formatDurationRu(const Duration(minutes: 120)), '2 ч');
      expect(formatDurationRu(const Duration(minutes: 125)), '2 ч 5 мин');
      expect(groupThousands(4812), '4 812');
      expect(groupThousands(7), '7');
      expect(groupThousands(-1234567), '-1 234 567');
    });

    test('exporter estimate counts rows and audio bytes without writing', () async {
      final db = openDb();
      addTearDown(db.close);
      final ids = await seedSource(db);
      await seedState(db, ids);
      final files = {'$musicRoot/a0/t0.mp3': Uint8List(1000), '$musicRoot/a1/t1.mp3': Uint8List(2000)};
      final x = BackupExporter(db, audio: MemoryAudio(files));
      final e = await x.estimate(const ExportOptions(audioFolders: [musicRoot]), bytesPerSecond: 1000);
      expect(e.audioBytes, 3000);
      expect(e.metadataBytes, SizeEstimate.of(tracks: 33, events: 60, embeddings: 5, audioBytes: 0).metadataBytes);
      expect(e.duration.inSeconds, greaterThan(3));
      final none = await x.estimate(const ExportOptions(includeEmbeddings: false));
      expect(none.audioBytes, 0);
      expect(none.metadataBytes, lessThan(e.metadataBytes));
    });

    test('estimate is a slight overestimate of the real archive size', () async {
      final db = openDb();
      addTearDown(db.close);
      final ids = await seedSource(db);
      await seedState(db, ids);
      const o = ExportOptions(includeEmbeddings: false);
      final real = (await exportBytes(db, options: o)).length;
      final est = (await BackupExporter(db).estimate(o)).metadataBytes;
      expect(est, inInclusiveRange(real, real * 3));
    });
  });

  group('file ports', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('oxtransfer'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('export to a file, import from it, audio via files', () async {
      final db = openDb(), dst = openDb();
      addTearDown(db.close);
      addTearDown(dst.close);
      final ids = await seedSource(db);
      await seedState(db, ids);
      final music = Directory('${dir.path}/music')..createSync();
      final f = File('${music.path}/t0.mp3')..writeAsBytesSync(List.generate(5000, (i) => i & 255));
      await db.tracksDao.updateTrack((await db.tracksDao.byId(ids[0]))!.copyWith(path: f.path));

      final out = File('${dir.path}/b.oxbak');
      await BackupExporter(
        db,
        audio: const FileAudioProvider(),
      ).export(FileSink(out), options: ExportOptions(audioFolders: [music.path]));
      expect(out.lengthSync(), greaterThan(5000));

      final src = FileSource(out);
      addTearDown(src.close);
      final reader = await BackupReader.open(src);
      expect((await reader.verify()).ok, isTrue);
      expect(reader.manifest.counts['audioFiles'], 1);

      final restoreTo = Directory('${dir.path}/restored')..createSync();
      await seedSource(dst);
      final rep = await BackupImporter(dst).import(reader, ImportOptions(audioRestorer: FileAudioRestorer(restoreTo)));
      expect(rep.audioRestored, 1);
      expect(File('${restoreTo.path}${f.path}').readAsBytesSync(), f.readAsBytesSync());
      expect(await const FileAudioProvider().sizeOf('${dir.path}/nope'), isNull);
      expect(await FileAudioRestorer(Directory('/x')).create('///..'), isNull);
    });

    test('FileChunkStore stages into .part and renames on commit', () async {
      final target = File('${dir.path}/in.oxbak');
      final store = FileChunkStore(target);
      await store.writeAt(3, [3, 4, 5]);
      await store.writeAt(0, [0, 1, 2]);
      expect(await store.length(), 6);
      expect(await store.read(2, 3), [2, 3, 4]);
      await store.truncate(5);
      expect(await store.length(), 5);
      expect(File('${target.path}.part').existsSync(), isTrue);
      expect(target.existsSync(), isFalse);
      await store.commit();
      expect(target.readAsBytesSync(), [0, 1, 2, 3, 4]);
      expect(File('${target.path}.part').existsSync(), isFalse);

      final other = FileChunkStore(File('${dir.path}/x.oxbak'));
      await other.writeAt(0, [1]);
      await other.discard();
      expect(File('${dir.path}/x.oxbak.part').existsSync(), isFalse);
      await other.discard(); // nothing left: fine
    });

    test('a real transfer session over files, resumed after a restart', () async {
      final payload = Uint8List.fromList(List.generate(50000, (i) => (i * 7) & 255));
      final srcFile = File('${dir.path}/s.bin')..writeAsBytesSync(payload);
      final source = FileSource(srcFile);
      addTearDown(source.close);
      final tx = ChunkSender(source, id: 'f', name: 's.bin', chunkSize: 8192);
      final m = await tx.manifest(withSha: true);
      final target = File('${dir.path}/r.bin');
      final cp = MemoryCheckpointStore();

      var rx = TransferSession(FileChunkStore(target), checkpoints: cp);
      await rx.begin(m);
      var n = 0;
      await for (final c in tx.chunks()) {
        await rx.receive(c);
        if (++n == 3) break;
      }
      await rx.abort(keepForResume: true);

      rx = TransferSession(FileChunkStore(target), checkpoints: cp);
      final info = await rx.begin(m);
      expect(info.nextOffset, 3 * 8192);
      await for (final c in tx.chunks(fromOffset: info.nextOffset)) {
        await rx.receive(c);
      }
      expect(await rx.verify(), isTrue);
      await rx.commit();
      expect(target.readAsBytesSync(), payload);
    });
  });
}
