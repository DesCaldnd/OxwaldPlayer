import 'dart:typed_data';

/// Sequential byte output (a file, a socket, memory).
abstract interface class ByteSink {
  Future<void> add(List<int> bytes);

  /// Flushes and closes. The sink is unusable afterwards.
  Future<void> close();
}

/// Random-access byte input of known length.
abstract interface class ByteSource {
  Future<int> length();

  /// Up to [length] bytes at [offset] (fewer only at the end of the source).
  Future<Uint8List> read(int offset, int length);
}

/// Reads the audio files that go into an archive.
abstract interface class AudioProvider {
  /// Size of the file at [path] in bytes; null when it cannot be read.
  Future<int?> sizeOf(String path);

  /// File content as a stream of chunks.
  Stream<List<int>> open(String path);
}

/// Writes audio files restored from an archive.
abstract interface class AudioRestorer {
  /// Output for the file whose original path on the source device was
  /// [originalPath]; null skips the file.
  Future<ByteSink?> create(String originalPath);
}

/// In-memory [ByteSink].
class MemorySink implements ByteSink {
  final _builder = BytesBuilder(copy: false);
  bool closed = false;

  int get length => _builder.length;

  Uint8List toBytes() => _builder.toBytes();

  @override
  Future<void> add(List<int> bytes) async {
    if (closed) throw StateError('sink closed');
    _builder.add(bytes is Uint8List ? bytes : Uint8List.fromList(bytes));
  }

  @override
  Future<void> close() async => closed = true;
}

/// In-memory [ByteSource].
class MemorySource implements ByteSource {
  MemorySource(this.bytes);

  final Uint8List bytes;

  @override
  Future<int> length() async => bytes.length;

  @override
  Future<Uint8List> read(int offset, int length) async {
    if (offset < 0 || length < 0) throw RangeError('negative range');
    if (offset >= bytes.length) return Uint8List(0);
    final end = offset + length > bytes.length ? bytes.length : offset + length;
    return Uint8List.sublistView(bytes, offset, end);
  }
}
