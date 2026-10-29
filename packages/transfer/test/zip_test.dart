import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:oxwald_transfer/oxwald_transfer.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  Future<Uint8List> build(Future<void> Function(ZipWriter z) fill) async {
    final sink = MemorySink();
    final z = ZipWriter(sink, modified: DateTime.utc(2026, 5, 6, 7, 8, 10));
    await fill(z);
    await z.finish();
    expect(sink.closed, isTrue);
    return sink.toBytes();
  }

  test('stored, deflated and streamed entries round trip', () async {
    final big = Uint8List.fromList([for (var i = 0; i < 5000; i++) i % 7]);
    final bytes = await build((z) async {
      await z.addBytes('a.txt', utf('hello'));
      await z.addBytes('b/big.bin', big, deflate: true);
      final info = await z.addStream('c/Ünï.mp3', Stream.fromIterable([big.sublist(0, 100), big.sublist(100)]));
      expect(info.size, 5000);
      expect(info.sha256, hasLength(64));
      await z.addBytes('empty', Uint8List(0));
    });
    final r = await ZipReader.open(MemorySource(bytes));
    expect(r.entries.map((e) => e.name), ['a.txt', 'b/big.bin', 'c/Ünï.mp3', 'empty']);
    expect(await r.readAll(r.entry('a.txt')!), utf('hello'));
    expect(await r.readAll(r.entry('b/big.bin')!), big);
    expect(r.entry('b/big.bin')!.compressedSize, lessThan(big.length));
    expect(await r.readAll(r.entry('c/Ünï.mp3')!), big);
    expect(await r.readAll(r.entry('empty')!), isEmpty);
    expect(r.entry('nope'), isNull);
    // Chunked reading.
    final chunks = await r.stream(r.entry('c/Ünï.mp3')!, chunkSize: 1024).toList();
    expect(chunks.map((c) => c.length), [1024, 1024, 1024, 1024, 904]);
  });

  test('is readable by other ZIP implementations', () async {
    final big = Uint8List.fromList([for (var i = 0; i < 3000; i++) i % 11]);
    final bytes = await build((z) async {
      await z.addBytes('data/a.json', utf('{"a":1}'), deflate: true);
      await z.addStream('audio/1/x.mp3', Stream.value(big), expectedSize: big.length);
      await z.addStream('audio/2/z64.mp3', Stream.value(big), expectedSize: 5 << 30); // ZIP64 structures
    });
    final a = ZipDecoder().decodeBytes(bytes, verify: true);
    expect(a.files.map((f) => f.name), ['data/a.json', 'audio/1/x.mp3', 'audio/2/z64.mp3']);
    expect(a.findFile('audio/1/x.mp3')!.content as List<int>, big);
    expect(a.findFile('audio/2/z64.mp3')!.content as List<int>, big);
    if (Platform.isLinux && File('/usr/bin/unzip').existsSync()) {
      final dir = Directory.systemTemp.createTempSync('oxzip');
      addTearDown(() => dir.deleteSync(recursive: true));
      final f = File('${dir.path}/t.zip')..writeAsBytesSync(bytes);
      final res = Process.runSync('/usr/bin/unzip', ['-tq', f.path]);
      expect(res.exitCode, 0, reason: '${res.stdout}${res.stderr}');
    }
  });

  test('ZIP64 directory: huge sizes/offsets and more than 65535 entries', () async {
    final sink = MemorySink();
    final z = ZipWriter(sink);
    await z.addBytes('first', utf('x'));
    z.entries.add(
      const ZipEntryInfo(name: 'huge', size: 6 << 30, compressedSize: 5 << 30, crc32: 7, offset: 7 << 30, method: 0),
    );
    for (var i = 0; i < 66000; i++) {
      z.entries.add(ZipEntryInfo(name: 'e$i', size: 1, compressedSize: 1, crc32: 0, offset: 40, method: 0));
    }
    await z.finish();
    final r = await ZipReader.open(MemorySource(sink.toBytes()));
    expect(r.entries, hasLength(66002));
    final h = r.entry('huge')!;
    expect((h.size, h.compressedSize, h.offset, h.crc32), (6 << 30, 5 << 30, 7 << 30, 7));
    expect(r.entry('e65999')!.size, 1);
    expect(await r.readAll(r.entry('first')!), utf('x'));
  });

  test('writer refuses use after finish', () async {
    final sink = MemorySink();
    final z = ZipWriter(sink);
    await z.finish();
    expect(() => z.addBytes('a', utf('x')), throwsStateError);
    expect(z.finish, throwsStateError);
  });

  group('malformed input', () {
    test('too short / no directory', () async {
      expect(() => ZipReader.open(MemorySource(Uint8List(10))), throwsA(isA<ZipFormatException>()));
      expect(() => ZipReader.open(MemorySource(Uint8List(100))), throwsA(isA<ZipFormatException>()));
    });

    test('bad directory pieces', () async {
      final good = await build((z) => z.addBytes('a', utf('abc')));
      final len = good.length;
      // Directory pointing outside the file.
      final badOff = Uint8List.fromList(good);
      ByteData.sublistView(badOff).setUint32(len - 22 + 16, 100000, Endian.little);
      expect(() => ZipReader.open(MemorySource(badOff)), throwsA(isA<ZipFormatException>()));
      // Wrong directory entry signature.
      final badSig = Uint8List.fromList(good);
      final cd = ByteData.sublistView(good).getUint32(len - 22 + 16, Endian.little);
      badSig[cd] = 0;
      expect(() => ZipReader.open(MemorySource(badSig)), throwsA(isA<ZipFormatException>()));
      // ZIP64 markers without locator.
      final noLoc = Uint8List.fromList(good);
      ByteData.sublistView(noLoc).setUint16(len - 22 + 10, 0xFFFF, Endian.little);
      expect(() => ZipReader.open(MemorySource(noLoc)), throwsA(isA<ZipFormatException>()));
      // Local header destroyed.
      final badLocal = Uint8List.fromList(good);
      badLocal[0] = 0;
      final r = await ZipReader.open(MemorySource(badLocal));
      expect(() => r.readAll(r.entries.first), throwsA(isA<ZipFormatException>()));
    });

    test('CRC, truncation and unknown method are detected', () async {
      final good = await build((z) async {
        await z.addBytes('s', utf('stored data!'));
        await z.addBytes('d', Uint8List.fromList(List.filled(500, 3)), deflate: true);
      });
      final r0 = await ZipReader.open(MemorySource(good));
      final s = r0.entry('s')!, d = r0.entry('d')!;
      // Flip a byte of the stored data.
      final flip = Uint8List.fromList(good);
      flip[s.offset + 30 + 1 + 4] ^= 1;
      final r1 = await ZipReader.open(MemorySource(flip));
      expect(() => r1.readAll(r1.entry('s')!), throwsA(isA<ZipFormatException>()));
      // Flip inside deflate stream: either inflate error or CRC error.
      final flip2 = Uint8List.fromList(good);
      flip2[d.offset + 30 + 1 + 3] ^= 0xFF;
      final r2 = await ZipReader.open(MemorySource(flip2));
      expect(() => r2.readAll(r2.entry('d')!), throwsA(isA<ZipFormatException>()));
      // Entries larger than the data actually present.
      final r3 = ZipEntryInfo(name: 's', size: 99999, compressedSize: 99999, crc32: 0, offset: s.offset, method: 0);
      final reader = await ZipReader.open(MemorySource(good));
      expect(() => reader.readAll(r3), throwsA(isA<ZipFormatException>()));
      final r4 = ZipEntryInfo(name: 'd', size: 5, compressedSize: 99999, crc32: 0, offset: d.offset, method: 8);
      expect(() => reader.readAll(r4), throwsA(isA<ZipFormatException>()));
      final r5 = ZipEntryInfo(name: 's', size: 5, compressedSize: 5, crc32: 0, offset: s.offset, method: 12);
      expect(() => reader.readAll(r5), throwsA(isA<ZipFormatException>()));
      expect(const ZipFormatException('x').toString(), contains('x'));
    });
  });
}
