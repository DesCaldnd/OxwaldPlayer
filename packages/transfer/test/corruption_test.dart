import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_transfer/oxwald_transfer.dart';
import 'package:test/test.dart';

import 'helpers.dart';

Future<Uint8List> craft(
  Map<String, Uint8List> entries, {
  Map<String, Object?>? manifest,
  Map<String, String> shaOverride = const {},
}) async {
  final sink = MemorySink();
  final z = ZipWriter(sink);
  final infos = <Map<String, Object?>>[];
  for (final e in entries.entries) {
    final i = await z.addBytes(e.key, e.value, deflate: true);
    infos.add({'name': e.key, 'size': i.size, 'sha256': shaOverride[e.key] ?? i.sha256});
  }
  final m =
      manifest ??
      {
        'format': 'oxbak',
        'formatVersion': 1,
        'appVersion': '1',
        'createdAt': 1,
        'device': 'd',
        'counts': <String, int>{},
        'entries': infos,
      };
  await z.addBytes(manifestEntry, utf(jsonEncode(m)));
  await z.finish();
  return sink.toBytes();
}

Map<String, Uint8List> goodEntries({Map<String, String> override = const {}}) => {
  tracksEntry: utf(override[tracksEntry] ?? '[]'),
  eventsEntry: utf(override[eventsEntry] ?? '[]'),
  ratingsEntry: utf(override[ratingsEntry] ?? '[]'),
  playlistsEntry: utf(override[playlistsEntry] ?? '[]'),
  queueEntry: utf(override[queueEntry] ?? 'null'),
  booksEntry: utf(override[booksEntry] ?? '[]'),
  settingsEntry: utf(override[settingsEntry] ?? '{"values":{},"deviceHints":{}}'),
};

void main() {
  late OxwaldDatabase db;
  late Uint8List good;
  late ZipReader zip;

  setUp(() async {
    db = openDb();
    final ids = await seedSource(db);
    await seedState(db, ids);
    good = await exportBytes(
      db,
      options: const ExportOptions(audioFolders: [musicRoot]),
      audio: MemoryAudio({for (final t in await loadAllTracks(db)) t.path: utf('audio of ${t.path}')}),
    );
    zip = await ZipReader.open(MemorySource(good));
  });
  tearDown(() => db.close());

  Uint8List flip(String entry, int at) {
    final e = zip.entry(entry)!;
    final copy = Uint8List.fromList(good);
    copy[e.offset + 30 + utf8.encode(e.name).length + at] ^= 0x55;
    return copy;
  }

  test('an intact archive verifies', () async {
    final r = await readerOf(good);
    final v = await r.verify();
    expect(v.ok, isTrue);
    expect(v.checked, r.manifest.entries.length);
    expect(v.bytes, greaterThan(0));
    var calls = 0;
    await r.verify(onProgress: (_, _) => calls++);
    expect(calls, v.checked);
    expect((await r.verify(audio: false)).checked, v.checked - 30);
  });

  test('a flipped byte in stored audio is found by verify and by restore', () async {
    final audioName = zip.entries.firstWhere((e) => e.name.startsWith('audio/')).name;
    final r = await readerOf(flip(audioName, 3));
    final v = await r.verify();
    expect(v.ok, isFalse);
    expect(v.corrupt, [audioName]);
    final tracks = (await r.readData()).tracks;
    await expectLater(
      r.restoreAudio(MemoryRestorer(), tracks: tracks),
      throwsA(isA<BackupCorruptException>().having((e) => e.entry, 'entry', audioName)),
    );
  });

  test('a flipped byte in data is a corrupt entry (CRC) when imported', () async {
    final r = await readerOf(flip(embeddingsEntry, 20));
    await expectLater(
      r.readData(),
      throwsA(isA<BackupCorruptException>().having((e) => e.entry, 'entry', embeddingsEntry)),
    );
    final deflated = await readerOf(flip(eventsEntry, 8));
    await expectLater(deflated.readData(), throwsA(isA<BackupCorruptException>()));
    expect((await deflated.verify()).corrupt, contains(eventsEntry));
    final target = openDb();
    addTearDown(target.close);
    await expectLater(BackupImporter(target).import(deflated), throwsA(isA<BackupCorruptException>()));
  });

  test('content that is intact for ZIP but differs from the manifest sha256 is rejected', () async {
    final bad = await craft(goodEntries(), shaOverride: {eventsEntry: sha256.convert(utf('x')).toString()});
    final r = await readerOf(bad);
    await expectLater(
      r.readData(),
      throwsA(isA<BackupCorruptException>().having((e) => e.message, 'message', contains('checksum'))),
    );
    expect((await r.verify()).corrupt, [eventsEntry]);
    await expectLater(r.readEntry(eventsEntry), throwsA(isA<BackupCorruptException>()));
    // The failed import changed nothing.
    final target = openDb();
    addTearDown(target.close);
    await expectLater(BackupImporter(target).import(r), throwsA(isA<BackupCorruptException>()));
    expect(await target.playEventsDao.eventsBetween(0, 1 << 62), isEmpty);
  });

  test('entries missing from the archive', () async {
    final entries = goodEntries();
    final full = await craft(entries);
    final r0 = await readerOf(full);
    // Same manifest but without events.json.
    final manifest = r0.manifest.toJson();
    entries.remove(eventsEntry);
    final bad = await craft(entries, manifest: manifest);
    final r = await readerOf(bad);
    expect((await r.verify()).missing, [eventsEntry]);
    await expectLater(r.readData(), throwsA(isA<BackupFormatException>()));
    // An audio entry named by the catalog but absent.
    final track = const CatalogTrack(
      id: 1,
      path: '/a.mp3',
      size: 1,
      headHash: null,
      durationMs: 1,
      title: 't',
      audio: 'audio/1/a.mp3',
    );
    await expectLater(r.restoreAudio(MemoryRestorer(), tracks: [track]), throwsA(isA<BackupFormatException>()));
  });

  test('not an archive / no manifest / wrong format / newer version / broken manifest', () async {
    await expectLater(
      BackupReader.open(MemorySource(utf('hello world, definitely not zip'))),
      throwsA(isA<BackupFormatException>()),
    );
    final noManifest = MemorySink();
    final z = ZipWriter(noManifest);
    await z.addBytes('x', utf('1'));
    await z.finish();
    await expectLater(BackupReader.open(MemorySource(noManifest.toBytes())), throwsA(isA<BackupFormatException>()));

    Map<String, Object?> m(Object? format, Object? version) => {
      'format': format,
      'formatVersion': version,
      'appVersion': '1',
      'createdAt': 1,
      'device': 'd',
      'counts': <String, int>{},
      'entries': <Object?>[],
    };
    await expectLater(
      BackupReader.open(MemorySource(await craft({}, manifest: m('zip', 1)))),
      throwsA(isA<BackupFormatException>()),
    );
    await expectLater(
      BackupReader.open(MemorySource(await craft({}, manifest: m('oxbak', 'one')))),
      throwsA(isA<BackupFormatException>()),
    );
    await expectLater(
      BackupReader.open(MemorySource(await craft({}, manifest: m('oxbak', 2)))),
      throwsA(isA<UnsupportedBackupVersion>().having((e) => e.version, 'version', 2)),
    );
    await expectLater(
      BackupReader.open(MemorySource(await craft({}, manifest: {'format': 'oxbak', 'formatVersion': 1}))),
      throwsA(isA<BackupFormatException>()),
    );
    // Manifest that is not JSON.
    final sink = MemorySink();
    final z2 = ZipWriter(sink);
    await z2.addBytes(manifestEntry, utf('{nope'));
    await z2.finish();
    await expectLater(BackupReader.open(MemorySource(sink.toBytes())), throwsA(isA<BackupFormatException>()));
    // Manifest damaged inside the ZIP.
    final broken = flip(manifestEntry, 4);
    await expectLater(BackupReader.open(MemorySource(broken)), throwsA(isA<BackupException>()));
  });

  test('truncated download', () async {
    for (final cut in [good.length - 10, good.length ~/ 2, 100]) {
      await expectLater(
        BackupReader.open(MemorySource(Uint8List.sublistView(good, 0, cut))),
        throwsA(isA<BackupException>()),
        reason: 'cut at $cut',
      );
    }
  });

  group('malformed but checksummed data entries', () {
    Future<Object?> read(Map<String, String> o) async =>
        (await readerOf(await craft(goodEntries(override: o)))).readData();

    test('bad JSON', () async {
      await expectLater(read({tracksEntry: '[{'}), throwsA(isA<BackupFormatException>()));
    });
    test('wrong shape', () async {
      await expectLater(read({eventsEntry: '{"a":1}'}), throwsA(isA<BackupFormatException>()));
      await expectLater(read({tracksEntry: '[{"id":"x"}]'}), throwsA(isA<BackupFormatException>()));
      await expectLater(read({ratingsEntry: '[1]'}), throwsA(isA<BackupFormatException>()));
    });
    test('unknown enum values', () async {
      const ev = '[{"id":"e","t":1,"s":1,"e":2,"p":1,"d":1,"r":"exploded","src":"library"}]';
      await expectLater(read({eventsEntry: ev}), throwsA(isA<BackupFormatException>()));
      const tr = '[{"id":1,"path":"/a","size":1,"durationMs":1,"title":"t","kind":"podcast"}]';
      await expectLater(read({tracksEntry: tr}), throwsA(isA<BackupFormatException>()));
    });
    test('bad embeddings.bin', () async {
      Future<void> check(Uint8List bin) async {
        final bytes = await craft({...goodEntries(), embeddingsEntry: bin});
        await expectLater((await readerOf(bytes)).readData(), throwsA(isA<BackupFormatException>()));
      }

      await check(utf('not embeddings at all'));
      final b = ByteData(12)
        ..setUint32(0, 0x4D45584F, Endian.little)
        ..setUint32(4, 9, Endian.little);
      await check(b.buffer.asUint8List());
      final c = ByteData(12 + 42)
        ..setUint32(0, 0x4D45584F, Endian.little)
        ..setUint32(4, 1, Endian.little)
        ..setUint32(8, 1, Endian.little)
        ..setUint32(12, 5, Endian.little); // track index outside an empty catalog
      await check(c.buffer.asUint8List());
      final d = ByteData(12 + 42)
        ..setUint32(0, 0x4D45584F, Endian.little)
        ..setUint32(4, 1, Endian.little)
        ..setUint32(8, 1, Endian.little)
        ..setUint32(16, 1 << 20, Endian.little); // blob longer than the file
      final withTrack = {
        ...goodEntries(
          override: {tracksEntry: '[{"id":1,"path":"/a","size":1,"durationMs":1,"title":"t","kind":"music"}]'},
        ),
        embeddingsEntry: d.buffer.asUint8List(),
      };
      await expectLater((await readerOf(await craft(withTrack))).readData(), throwsA(isA<BackupFormatException>()));
      final trunc = Uint8List(14)..buffer.asByteData().setUint32(0, 0x4D45584F, Endian.little);
      trunc.buffer.asByteData().setUint32(4, 1, Endian.little);
      trunc.buffer.asByteData().setUint32(8, 1, Endian.little);
      await check(trunc);
    });
  });

  test('exception messages', () {
    expect(const BackupFormatException('x').toString(), 'BackupFormatException: x');
    expect(const BackupCorruptException('e', 'm').entry, 'e');
    expect(const UnsupportedBackupVersion(3).toString(), contains('version'));
  });
}
