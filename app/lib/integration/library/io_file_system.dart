import 'dart:io';
import 'dart:typed_data';

import 'package:oxwald_library/oxwald_library.dart';

/// [FileSystemPort] over `dart:io` for user-selected roots (SD card,
/// Download, Telegram…).
class IoFileSystem implements FileSystemPort {
  const IoFileSystem();

  /// Immediate children, hidden ones included. Symbolic links to files are
  /// reported as files; links to directories (and broken links) are skipped
  /// so the scanner cannot loop. Throws [FileSystemException] when [dir]
  /// cannot be listed.
  @override
  Future<List<FsChild>> listDir(String dir) async {
    final result = <FsChild>[];
    await for (final e in Directory(dir).list(followLinks: false)) {
      final name = _name(e.path);
      if (e is Directory) {
        result.add(FsChild(name, isDirectory: true));
      } else if (e is File) {
        result.add(FsChild(name));
      } else if (await FileSystemEntity.type(e.path) == FileSystemEntityType.file) {
        result.add(FsChild(name));
      }
    }
    return result;
  }

  static String _name(String path) {
    var p = path;
    while (p.length > 1 && p.endsWith(Platform.pathSeparator)) {
      p = p.substring(0, p.length - 1);
    }
    final i = p.lastIndexOf(Platform.pathSeparator);
    return i < 0 ? p : p.substring(i + 1);
  }

  @override
  Future<FsStat?> stat(String path) async {
    final s = await FileStat.stat(path);
    if (s.type == FileSystemEntityType.notFound) return null;
    return FsStat(
      size: s.size,
      mtimeMs: s.modified.millisecondsSinceEpoch,
      isDirectory: s.type == FileSystemEntityType.directory,
    );
  }

  @override
  Future<Uint8List> readHead(String path, int maxBytes) async {
    final raf = await File(path).open();
    try {
      final builder = BytesBuilder(copy: false);
      while (builder.length < maxBytes) {
        final chunk = await raf.read(maxBytes - builder.length);
        if (chunk.isEmpty) break;
        builder.add(chunk);
      }
      return builder.takeBytes();
    } finally {
      await raf.close();
    }
  }

  @override
  Future<bool> exists(String path) async =>
      await FileSystemEntity.type(path) != FileSystemEntityType.notFound;
}
