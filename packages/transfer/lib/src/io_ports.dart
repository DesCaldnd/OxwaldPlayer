import 'dart:io';
import 'dart:typed_data';

import 'chunks.dart';
import 'ports.dart';

/// [ByteSink] writing a file.
class FileSink implements ByteSink {
  FileSink(File file) : _raf = file.openSync(mode: FileMode.write);

  final RandomAccessFile _raf;

  @override
  Future<void> add(List<int> bytes) async => _raf.writeFrom(bytes);

  @override
  Future<void> close() => _raf.close();
}

/// [ByteSource] reading a file.
class FileSource implements ByteSource {
  FileSource(File file) : _raf = file.openSync();

  final RandomAccessFile _raf;

  @override
  Future<int> length() => _raf.length();

  @override
  Future<Uint8List> read(int offset, int length) async {
    await _raf.setPosition(offset);
    return _raf.read(length);
  }

  Future<void> close() => _raf.close();
}

/// [ChunkStore] staging into `<target>.part` and renaming on commit.
class FileChunkStore implements ChunkStore {
  FileChunkStore(this.target) : _part = File('${target.path}.part');

  final File target;
  final File _part;
  RandomAccessFile? _raf;

  RandomAccessFile get _file => _raf ??= _part.openSync(mode: FileMode.append);

  @override
  Future<int> length() async => _file.length();

  @override
  Future<void> writeAt(int offset, List<int> bytes) async {
    final f = _file;
    await f.setPosition(offset);
    await f.writeFrom(bytes);
  }

  @override
  Future<Uint8List> read(int offset, int length) async {
    final f = _file;
    await f.setPosition(offset);
    return f.read(length);
  }

  @override
  Future<void> truncate(int length) async => _file.truncate(length);

  @override
  Future<void> commit() async {
    await _raf?.close();
    _raf = null;
    await _part.rename(target.path);
  }

  @override
  Future<void> discard() async {
    await _raf?.close();
    _raf = null;
    if (_part.existsSync()) await _part.delete();
  }
}

/// [AudioProvider] over local files.
class FileAudioProvider implements AudioProvider {
  const FileAudioProvider();

  @override
  Future<int?> sizeOf(String path) async {
    final f = File(path);
    return f.existsSync() ? f.length() : null;
  }

  @override
  Stream<List<int>> open(String path) => File(path).openRead();
}

/// [AudioRestorer] writing below [root] keeping the original relative path.
class FileAudioRestorer implements AudioRestorer {
  const FileAudioRestorer(this.root);

  final Directory root;

  @override
  Future<ByteSink?> create(String originalPath) async {
    final rel = originalPath.split('/').where((s) => s.isNotEmpty && s != '.' && s != '..').join('/');
    if (rel.isEmpty) return null;
    final f = File('${root.path}/$rel');
    await f.parent.create(recursive: true);
    return FileSink(f);
  }
}
