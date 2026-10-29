import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/integration/library/file_deleter.dart';
import 'package:oxwald_app/integration/library/io_file_system.dart';

void main() {
  late Directory root;
  const fs = IoFileSystem();

  setUp(() => root = Directory.systemTemp.createTempSync('oxwald_fs_'));
  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  String p(String rel) => '${root.path}/$rel';

  group('IoFileSystem', () {
    test('listDir returns files, directories and hidden entries; skips dir links', () async {
      File(p('a.mp3')).writeAsStringSync('x');
      File(p('.nomedia')).writeAsStringSync('');
      Directory(p('sub')).createSync();
      Link(p('file_link.mp3')).createSync(p('a.mp3'));
      Link(p('dir_link')).createSync(p('sub'));
      Link(p('broken')).createSync(p('nowhere'));
      final children = await fs.listDir(root.path);
      final byName = {for (final c in children) c.name: c.isDirectory};
      expect(byName, {'a.mp3': false, '.nomedia': false, 'sub': true, 'file_link.mp3': false});
      expect(await fs.listDir('${root.path}/'), hasLength(4));
    });

    test('listDir throws for a missing directory', () {
      expect(fs.listDir(p('missing')), throwsA(isA<FileSystemException>()));
    });

    test('stat reports size, mtime and kind; null when missing', () async {
      final f = File(p('a.flac'))..writeAsBytesSync(List.filled(10, 1));
      final when = DateTime.utc(2024, 5, 6, 7, 8, 9);
      f.setLastModifiedSync(when);
      final s = (await fs.stat(f.path))!;
      expect((s.size, s.mtimeMs, s.isDirectory), (10, when.millisecondsSinceEpoch, false));
      expect((await fs.stat(root.path))!.isDirectory, isTrue);
      expect(await fs.stat(p('missing')), isNull);
    });

    test('readHead reads at most maxBytes', () async {
      File(p('a.mp3')).writeAsBytesSync(List.generate(100, (i) => i));
      expect(await fs.readHead(p('a.mp3'), 10), List.generate(10, (i) => i));
      expect(await fs.readHead(p('a.mp3'), 1000), hasLength(100));
      expect(await fs.readHead(p('a.mp3'), 0), isEmpty);
      expect(fs.readHead(p('missing'), 10), throwsA(isA<FileSystemException>()));
    });

    test('exists for files and directories', () async {
      File(p('a.mp3')).writeAsStringSync('x');
      expect(await fs.exists(p('a.mp3')), isTrue);
      expect(await fs.exists(root.path), isTrue);
      expect(await fs.exists(p('missing')), isFalse);
    });
  });

  group('IoFileDeleter', () {
    test('deletes files, treats absent ones as gone, keeps failures', () async {
      File(p('a.mp3')).writeAsStringSync('x');
      Directory(p('dir.mp3')).createSync(); // File.delete fails on a directory.
      final gone = await const IoFileDeleter().delete([p('a.mp3'), p('missing.mp3'), p('dir.mp3')]);
      expect(gone, {p('a.mp3'), p('missing.mp3')});
      expect(File(p('a.mp3')).existsSync(), isFalse);
      expect(Directory(p('dir.mp3')).existsSync(), isTrue);
    });
  });
}
