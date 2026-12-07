// ignore_for_file: depend_on_referenced_packages
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/transfer.dart';
import 'package:oxwald_app/features/transfer/data/transfer_service.dart';
import 'package:oxwald_app/features/transfer/logic/pairing_payload.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_transfer/oxwald_transfer.dart';

import 'transfer_support.dart';

void main() {
  late Directory tmp;
  late OxwaldDatabase src;
  late OxwaldDatabase dst;
  late List<String> shared;
  late List<String> rescans;
  String? picked;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('oxwald_transfer_test');
    Directory('${tmp.path}/send').createSync();
    Directory('${tmp.path}/recv').createSync();
    src = openDb();
    dst = openDb();
    shared = [];
    rescans = [];
    picked = null;
  });
  tearDown(() async {
    await src.close();
    await dst.close();
    tmp.deleteSync(recursive: true);
  });

  DbTransferService service(
    OxwaldDatabase db, {
    String side = 'send',
    List<String> ips = const ['127.0.0.1'],
    List<String>? exportDirs,
    List<String> roots = const [],
    Duration idle = const Duration(minutes: 5),
    Future<void> Function()? beforeExport,
    Future<void> Function()? afterRestore,
  }) => DbTransferService(
    db: db,
    tempDir: () async => Directory('${tmp.path}/$side'),
    exportDirs: exportDirs ?? ['${tmp.path}/$side/export'],
    scanRoots: () async => roots,
    pickFile: () async => picked,
    share: (p) async => shared.add(p),
    audioRestoreRoot: '${tmp.path}/restored',
    beforeExport: beforeExport,
    afterAudioRestore: afterRestore ?? () async => rescans.add('rescan'),
    addresses: () async => ips,
    identityFactory: (_) async => sharedIdentity(),
    chunkSize: 4096,
    idleTimeout: idle,
    maxAttempts: 2,
    baseDelay: const Duration(milliseconds: 1),
    appVersion: '9.9.9',
    device: 'Test',
  );

  List<FileSystemEntity> leftovers(String side) => Directory('${tmp.path}/$side').listSync().whereType<File>().toList();

  test('overview counts what will be transferred and lists scan roots', () async {
    await seedLibrary(src);
    final o = await service(src, roots: ['/music', '/books']).overview();
    expect(o.events, 6);
    expect(o.ratings, 1);
    expect(o.playlists, 1);
    expect(o.books, 0);
    expect(o.analyzedTracks, 0);
    expect(o.folders, ['/music', '/books']);
  });

  test('estimate: audio sizes come from the files, labels are Russian', () async {
    final dir = Directory('${tmp.path}/music/a')..createSync(recursive: true);
    File('${dir.path}/t0.mp3').writeAsBytesSync(randomBytes(3000));
    await src.tracksDao.upsertAll([mkTrack(0, root: '${tmp.path}/music')]);
    final s = service(src);
    final without = await s.estimate(const TransferOptions());
    final withAudio = await s.estimate(TransferOptions(includeAudio: true, audioFolders: ['${tmp.path}/music']));
    expect(withAudio.totalBytes - without.totalBytes, 3000);
    expect(withAudio.sizeLabel, endsWith('КБ'));
    expect(withAudio.timeLabel, startsWith('~'));
    expect(withAudio.shortLabel, contains(' · ~'));
    // includeAudio false ignores the folders
    expect((await s.estimate(TransferOptions(audioFolders: ['${tmp.path}/music']))).totalBytes, without.totalBytes);
  });

  group('channel A: sender → receiver over TLS loopback', () {
    test('full transfer imports into the other database and cleans up', () async {
      await seedLibrary(src);
      await seedLibrary(dst, state: false);
      final sender = service(src);
      final receiver = service(dst, side: 'recv');
      final sendProgress = <TransferProgress>[];
      final prep = <TransferPhase>[];
      final session = await sender.startSend(const TransferOptions(), onProgress: (p) => prep.add(p.phase));
      final sub = session.progress.listen(sendProgress.add);
      final finished = session.finished;
      expect(prep, contains(TransferPhase.preparing));
      final payload = PairingPayload.decode(session.qrPayload);
      expect(payload.ips, ['127.0.0.1']);
      expect(payload.certSha256, sharedIdentity().sha256);

      final recvPhases = <TransferPhase>[];
      final result = await receiver.receive(session.qrPayload, onProgress: (p) => recvPhases.add(p.phase));
      await finished;
      await sub.cancel();

      expect(result.summary, 'Сопоставлено 4 из 4');
      expect(result.matched, 4);
      expect(result.unmatched, isEmpty);
      expect(
        recvPhases,
        containsAllInOrder([TransferPhase.transferring, TransferPhase.verifying, TransferPhase.importing]),
      );
      expect((await dst.playEventsDao.eventsBetween(0, 1 << 62)).length, 6);
      expect((await dst.playlistsDao.all()).map((p) => p.name), ['Road']);
      expect(sendProgress.map((p) => p.phase), contains(TransferPhase.transferring));
      expect(sendProgress.last.phase, TransferPhase.done);
      expect(leftovers('send'), isEmpty);
      expect(leftovers('recv'), isEmpty);
    });

    test('the QR code is single-use', () async {
      await seedLibrary(src);
      await seedLibrary(dst, state: false);
      final session = await service(src).startSend(const TransferOptions());
      final f = session.finished;
      await service(dst, side: 'recv').receive(session.qrPayload);
      await f;
      await expectLater(
        service(dst, side: 'recv').receive(session.qrPayload),
        throwsA(
          isA<TransferException>().having(
            (e) => e.kind,
            'kind',
            isIn([TransferErrorKind.network, TransferErrorKind.auth]),
          ),
        ),
      );
    });

    test('a QR code with a foreign certificate fingerprint is refused', () async {
      await seedLibrary(src);
      final session = await service(src).startSend(const TransferOptions());
      addTearDown(session.cancel);
      final p = PairingPayload.decode(session.qrPayload);
      final forged = PairingPayload(ips: p.ips, port: p.port, token: p.token, certSha256: '0' * 64).encode();
      await expectLater(
        service(dst, side: 'recv').receive(forged),
        throwsA(isA<TransferException>().having((e) => e.kind, 'kind', TransferErrorKind.certificate)),
      );
    });

    test('invalid QR text', () async {
      await expectLater(
        service(dst, side: 'recv').receive('https://example.com'),
        throwsA(isA<TransferException>().having((e) => e.kind, 'kind', TransferErrorKind.invalidCode)),
      );
    });

    test('unreachable sender: network error after retries, no temp files left', () async {
      final p = PairingPayload(ips: const ['127.0.0.1'], port: 1, token: newToken(), certSha256: '1' * 64);
      await expectLater(
        service(dst, side: 'recv').receive(p.encode()),
        throwsA(isA<TransferException>().having((e) => e.kind, 'kind', TransferErrorKind.network)),
      );
      expect(leftovers('recv'), isEmpty);
    });

    test('cancel before the first chunk', () async {
      await seedLibrary(src);
      final session = await service(src).startSend(const TransferOptions());
      addTearDown(session.cancel);
      final cancel = TransferCancel()..cancel();
      await expectLater(
        service(dst, side: 'recv').receive(session.qrPayload, cancel: cancel),
        throwsA(isA<TransferException>().having((e) => e.kind, 'kind', TransferErrorKind.cancelled)),
      );
    });

    test('no Wi-Fi: a clear error and nothing started', () async {
      await expectLater(
        service(src, ips: const []).startSend(const TransferOptions()),
        throwsA(isA<TransferException>().having((e) => e.kind, 'kind', TransferErrorKind.network)),
      );
      expect(leftovers('send'), isEmpty);
    });

    test('cancel stops the server and removes the archive', () async {
      await seedLibrary(src);
      final session = await service(src).startSend(const TransferOptions());
      await session.cancel();
      await session.finished;
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(leftovers('send'), isEmpty);
    });

    test('nobody connects: finished fails with a timeout', () async {
      await seedLibrary(src);
      final session = await service(src, idle: const Duration(milliseconds: 100)).startSend(const TransferOptions());
      await expectLater(
        session.finished,
        throwsA(isA<TransferException>().having((e) => e.kind, 'kind', TransferErrorKind.timeout)),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(leftovers('send'), isEmpty);
    });

    test('audio files travel inside the archive and are restored, then the library is rescanned', () async {
      final music = Directory('${tmp.path}/music/a')..createSync(recursive: true);
      final audio = {for (var i = 0; i < 2; i++) '${music.path}/t$i.mp3': randomBytes(9000 + i, i + 5)};
      audio.forEach((p, b) => File(p).writeAsBytesSync(b));
      await src.tracksDao.upsertAll([for (var i = 0; i < 2; i++) mkTrack(i, root: '${tmp.path}/music')]);
      final session = await service(
        src,
      ).startSend(TransferOptions(includeAudio: true, audioFolders: ['${tmp.path}/music']));
      final f = session.finished;
      final r = await service(dst, side: 'recv').receive(session.qrPayload);
      await f;
      expect(r.audioRestored, 2);
      expect(rescans, ['rescan']);
      expect(r.matched, 0);
      expect(r.unmatched, ['Artist 0 — Song 0', 'Artist 1 — Song 1']);
      expect(r.total, 2);
      final restored = File('${tmp.path}/restored${music.path}/t1.mp3');
      expect(restored.readAsBytesSync(), audio['${music.path}/t1.mp3']);
    });
  });

  group('channel B: files', () {
    Future<Book> scanBook(OxwaldDatabase db, String root) async {
      await db.tracksDao.upsertAll([
        for (var chapter = 1; chapter <= 2; chapter++)
          Track(
            id: 0,
            path: '$root/Books/War and Peace/0$chapter.mp3',
            size: 10,
            mtime: 1,
            durationMs: 1800000,
            title: 'Chapter $chapter',
            artist: 'Tolstoy',
            album: 'War and Peace',
            headHash: 'chapter-$chapter',
            addedAt: 1,
          ),
      ]);
      await LibraryIndexer(db).reindex();
      return (await db.booksDao.allBooks()).single;
    }

    test('restores older listening progress into a freshly indexed audiobook', () async {
      await seedLibrary(src);
      await seedLibrary(dst, state: false);
      final sourceBook = await scanBook(src, '/old');
      const position = 1880000;
      final olderDate = dst.clock.nowMs() - const Duration(days: 3).inMilliseconds;
      await src.booksDao.updateBook(
        sourceBook.copyWith(
          status: BookStatus.listening,
          positionMs: position,
          chapterIdx: 1,
          speed: 1.25,
          updatedAt: olderDate,
        ),
      );
      final path = await service(src).exportFile(const TransferOptions());

      final freshBook = await scanBook(dst, '/new');
      await service(dst, side: 'recv').importFile(path);

      final restored = (await dst.booksDao.allBooks()).single;
      expect(restored.id, freshBook.id);
      expect(restored.status, BookStatus.listening);
      expect(restored.positionMs, position);
      expect(restored.chapterIdx, 1);
      expect(restored.speed, 1.25);
      expect(restored.updatedAt, olderDate);
      expect(await dst.playEventsDao.eventsBetween(0, 1 << 62), hasLength(6));

      await dst.booksDao.savePosition(restored.id, positionMs: 0, chapterIdx: 0, status: BookStatus.notStarted);
      await service(dst, side: 'recv').importFile(path);
      final reset = (await dst.booksDao.allBooks()).single;
      expect(reset.positionMs, 0);
      expect(reset.status, BookStatus.notStarted);
    });

    test('saves current listening position and restores it when the audiobook is indexed later', () async {
      await seedLibrary(src);
      await seedLibrary(dst, state: false);
      final sourceBook = await scanBook(src, '/old');
      const position = 1880000;
      final sender = service(
        src,
        beforeExport: () => src.booksDao.savePosition(sourceBook.id, positionMs: position, chapterIdx: 1),
      );
      final path = await sender.exportFile(const TransferOptions());

      final receiver = service(dst, side: 'recv');
      final result = await receiver.importFile(path);
      expect(result.summary, contains('Прогресс книг будет восстановлен'));
      expect(await dst.booksDao.allBooks(), isEmpty);
      expect(await dst.playEventsDao.eventsBetween(0, 1 << 62), hasLength(6));

      await dst.settingsDao.setBool('device.integrations.torrent_delivery', true);
      await dst.settingsDao.setInt('device.sync.rating.1', 42);
      final unrelatedArchive = await receiver.exportFile(const TransferOptions());
      final file = FileSource(File(unrelatedArchive));
      addTearDown(file.close);
      final backup = await (await BackupReader.open(file)).readData();
      expect(backup.settings.deviceHints.keys.where(isInternalDeviceSetting), isEmpty);

      await BackupImporter(dst).restorePendingBooks();
      expect(await dst.booksDao.allBooks(), isEmpty);
      final freshBook = await scanBook(dst, '/new');
      await BackupImporter(dst).restorePendingBooks();

      final restored = (await dst.booksDao.allBooks()).single;
      expect(restored.id, freshBook.id);
      expect(restored.positionMs, position);
      expect(restored.chapterIdx, 1);
      expect(restored.status, BookStatus.listening);
      expect(await dst.settingsDao.getString(pendingBookRestoresKey), isNull);
    });

    test('export writes an .oxbak, import reads it', () async {
      await seedLibrary(src);
      await seedLibrary(dst, state: false);
      final prog = <double?>[];
      final path = await service(src).exportFile(const TransferOptions(), onProgress: (p) => prog.add(p.fraction));
      expect(path, matches(RegExp(r'/send/export/oxwald-\d{8}T\d{4}\.oxbak$')));
      expect(File(path).lengthSync(), greaterThan(0));
      expect(prog, isNotEmpty);
      final phases = <TransferPhase>[];
      final r = await service(dst, side: 'recv').importFile(path, onProgress: (p) => phases.add(p.phase));
      expect(r.summary, 'Сопоставлено 4 из 4');
      expect(phases, [TransferPhase.importing, TransferPhase.done]);
      expect((await dst.playEventsDao.eventsBetween(0, 1 << 62)), hasLength(6));
    });

    test('summary mentions what was not found', () async {
      await seedLibrary(src);
      await dst.tracksDao.upsertAll([mkTrack(0), mkTrack(1)]);
      final path = await service(src).exportFile(const TransferOptions());
      final r = await service(dst, side: 'recv').importFile(path);
      expect(r.summary, 'Сопоставлено 2 из 4, 2 не найдено');
      expect(r.unmatched, hasLength(2));
    });

    test('falls back to the next directory when the first cannot be written', () async {
      await seedLibrary(src);
      File('${tmp.path}/blocked').writeAsStringSync('a file, not a directory');
      final path = await service(
        src,
        exportDirs: ['${tmp.path}/blocked/sub', '${tmp.path}/fallback'],
      ).exportFile(const TransferOptions());
      expect(path, startsWith('${tmp.path}/fallback/'));
    });

    test('every directory failing is a storage error', () async {
      File('${tmp.path}/blocked').writeAsStringSync('x');
      await expectLater(
        service(
          src,
          exportDirs: ['${tmp.path}/blocked/a', '${tmp.path}/blocked/b'],
        ).exportFile(const TransferOptions()),
        throwsA(isA<TransferException>().having((e) => e.kind, 'kind', TransferErrorKind.storage)),
      );
    });

    test('importing garbage or a missing file gives readable errors', () async {
      final bad = File('${tmp.path}/bad.oxbak')..writeAsBytesSync(randomBytes(500));
      final s = service(dst, side: 'recv');
      await expectLater(
        s.importFile(bad.path),
        throwsA(isA<TransferException>().having((e) => e.kind, 'kind', TransferErrorKind.corrupt)),
      );
      await expectLater(
        s.importFile('${tmp.path}/none.oxbak'),
        throwsA(isA<TransferException>().having((e) => e.kind, 'kind', TransferErrorKind.storage)),
      );
    });

    test('share and pick are delegated', () async {
      final s = service(src);
      await s.shareFile('/x/y.oxbak');
      expect(shared, ['/x/y.oxbak']);
      expect(await s.pickBackupFile(), isNull);
      picked = '/z.oxbak';
      expect(await s.pickBackupFile(), '/z.oxbak');
    });
  });
}
