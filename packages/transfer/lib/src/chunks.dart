import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'ports.dart';
import 'zip.dart' show DigestCatcher;

/// Default chunk size of the LAN channel.
const defaultChunkSize = 1 << 20;

/// Staging area of a receiver: random-access writes, then an atomic commit.
abstract interface class ChunkStore {
  /// Bytes currently staged (highest written offset + length).
  Future<int> length();
  Future<void> writeAt(int offset, List<int> bytes);
  Future<Uint8List> read(int offset, int length);
  Future<void> truncate(int length);

  /// Makes the staged content final.
  Future<void> commit();

  /// Drops the staged content.
  Future<void> discard();
}

/// Persists resume points so a transfer survives a restart.
abstract interface class CheckpointStore {
  Future<String?> load(String transferId);
  Future<void> save(String transferId, String json);
  Future<void> clear(String transferId);
}

class MemoryChunkStore implements ChunkStore {
  Uint8List _buf = Uint8List(0);
  bool committed = false;
  bool discarded = false;

  Uint8List get bytes => _buf;

  @override
  Future<int> length() async => _buf.length;

  @override
  Future<void> writeAt(int offset, List<int> bytes) async {
    final end = offset + bytes.length;
    if (end > _buf.length) {
      final grown = Uint8List(end)..setRange(0, _buf.length, _buf);
      _buf = grown;
    }
    _buf.setRange(offset, end, bytes);
  }

  @override
  Future<Uint8List> read(int offset, int length) async {
    final end = offset + length > _buf.length ? _buf.length : offset + length;
    return offset >= end ? Uint8List(0) : Uint8List.sublistView(_buf, offset, end);
  }

  @override
  Future<void> truncate(int length) async {
    if (length < _buf.length) _buf = Uint8List.sublistView(_buf, 0, length);
  }

  @override
  Future<void> commit() async => committed = true;

  @override
  Future<void> discard() async {
    discarded = true;
    _buf = Uint8List(0);
  }
}

class MemoryCheckpointStore implements CheckpointStore {
  final Map<String, String> data = {};

  @override
  Future<String?> load(String transferId) async => data[transferId];

  @override
  Future<void> save(String transferId, String json) async => data[transferId] = json;

  @override
  Future<void> clear(String transferId) async => data.remove(transferId);
}

/// Description of the content to transfer, sent before any chunk.
class TransferManifest {
  const TransferManifest({
    required this.id,
    required this.name,
    required this.totalBytes,
    this.chunkSize = defaultChunkSize,
    this.sha256,
  });

  factory TransferManifest.fromJson(Map<String, Object?> j) => TransferManifest(
    id: j['id']! as String,
    name: j['name']! as String,
    totalBytes: j['totalBytes']! as int,
    chunkSize: j['chunkSize']! as int,
    sha256: j['sha256'] as String?,
  );

  final String id;
  final String name;
  final int totalBytes;
  final int chunkSize;

  /// SHA-256 of the whole content when the sender knows it upfront; each
  /// chunk additionally carries its own.
  final String? sha256;

  int get chunkCount => totalBytes == 0 ? 0 : (totalBytes + chunkSize - 1) ~/ chunkSize;

  /// Length of chunk [index] (the last one may be shorter).
  int chunkLength(int index) => index == chunkCount - 1 ? totalBytes - index * chunkSize : chunkSize;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'totalBytes': totalBytes,
    'chunkSize': chunkSize,
    if (sha256 != null) 'sha256': sha256,
  };
}

/// One piece of the content.
class Chunk {
  const Chunk({required this.index, required this.offset, required this.bytes, required this.sha256});

  factory Chunk.of(int index, int offset, Uint8List bytes) =>
      Chunk(index: index, offset: offset, bytes: bytes, sha256: sha256Hex(bytes));

  final int index;
  final int offset;
  final Uint8List bytes;
  final String sha256;
}

String sha256Hex(List<int> bytes) => sha256.convert(bytes).toString();

/// Hex SHA-256 of a whole [ByteSource], read in [chunkSize] steps.
Future<String> sha256OfSource(ByteSource s, {int chunkSize = defaultChunkSize}) async {
  final len = await s.length();
  final out = DigestCatcher();
  final conv = sha256.startChunkedConversion(out);
  for (var o = 0; o < len; o += chunkSize) {
    conv.add(await s.read(o, chunkSize));
  }
  conv.close();
  return out.value.toString();
}

/// Cuts a [ByteSource] into [Chunk]s; can start anywhere (resume).
class ChunkSender {
  ChunkSender(this.source, {required this.id, required this.name, this.chunkSize = defaultChunkSize});

  final ByteSource source;
  final String id;
  final String name;
  final int chunkSize;

  /// With [withSha] the whole-content hash is computed (one extra pass).
  Future<TransferManifest> manifest({bool withSha = false}) async => TransferManifest(
    id: id,
    name: name,
    totalBytes: await source.length(),
    chunkSize: chunkSize,
    sha256: withSha ? await sha256OfSource(source, chunkSize: chunkSize) : null,
  );

  /// Chunks from [fromOffset] (rounded down to a chunk boundary) on, or only
  /// the chunk indexes in [only].
  Stream<Chunk> chunks({int fromOffset = 0, Iterable<int>? only}) async* {
    final total = await source.length();
    final count = total == 0 ? 0 : (total + chunkSize - 1) ~/ chunkSize;
    final indexes = only ?? [for (var i = fromOffset ~/ chunkSize; i < count; i++) i];
    for (final i in indexes) {
      if (i < 0 || i >= count) throw RangeError.index(i, this, 'chunk', null, count);
      final off = i * chunkSize;
      yield Chunk.of(i, off, await source.read(off, chunkSize));
    }
  }
}

enum TransferState { idle, receiving, verified, committed, failed, aborted }

/// Why a chunk was not accepted.
enum ChunkStatus { accepted, duplicate, badIndex, badSize, badChecksum }

class ChunkAck {
  const ChunkAck(this.index, this.status);

  final int index;
  final ChunkStatus status;

  /// Stored (or already stored): the sender need not repeat it.
  bool get ok => status == ChunkStatus.accepted || status == ChunkStatus.duplicate;
}

/// Where to resume: contiguous bytes from the start, and every missing chunk.
class ResumeInfo {
  const ResumeInfo({required this.nextOffset, required this.missing});

  final int nextOffset;
  final List<int> missing;
}

class TransferStateError extends StateError {
  TransferStateError(String action, TransferState state) : super('cannot $action in state ${state.name}');
}

/// Transport-independent receiver state machine:
/// `idle → begin(manifest) → receiving → verify() → verified → commit() → committed`.
/// Wrong chunks are refused (the state stays), a failed final check ends in
/// `failed` and discards the staged data. Progress is checkpointed so a
/// new session can resume from [ResumeInfo].
class TransferSession {
  TransferSession(this.store, {this.checkpoints, this.checkpointEvery = 16});

  final ChunkStore store;
  final CheckpointStore? checkpoints;

  /// Save the resume point after this many accepted chunks.
  final int checkpointEvery;

  TransferState _state = TransferState.idle;
  TransferManifest? _manifest;
  Uint8List _received = Uint8List(0);
  int _receivedCount = 0;
  int _sinceCheckpoint = 0;

  TransferState get state => _state;
  TransferManifest? get manifest => _manifest;
  int get receivedChunks => _receivedCount;

  int get receivedBytes {
    final m = _manifest;
    if (m == null) return 0;
    var n = 0;
    for (var i = 0; i < m.chunkCount; i++) {
      if (_received[i] == 1) n += m.chunkLength(i);
    }
    return n;
  }

  bool get complete => _manifest != null && _receivedCount == _manifest!.chunkCount;

  /// Accepts the manifest and returns what is still needed (everything, or
  /// the rest after a checkpoint of the same transfer).
  Future<ResumeInfo> begin(TransferManifest m) async {
    if (_state != TransferState.idle) throw TransferStateError('begin', _state);
    if (m.chunkSize <= 0 || m.totalBytes < 0) throw ArgumentError('invalid manifest');
    _manifest = m;
    _received = Uint8List(m.chunkCount);
    _receivedCount = 0;
    _state = TransferState.receiving;
    final saved = await checkpoints?.load(m.id);
    if (saved != null) {
      try {
        final j = (jsonDecode(saved) as Map).cast<String, Object?>();
        final bits = base64Decode(j['received']! as String);
        if (j['totalBytes'] == m.totalBytes &&
            j['chunkSize'] == m.chunkSize &&
            j['sha256'] == m.sha256 &&
            bits.length == m.chunkCount) {
          final staged = await store.length();
          var last = -1;
          for (var i = 0; i < bits.length; i++) {
            if (bits[i] == 1) last = i;
          }
          if (last < 0 || staged >= last * m.chunkSize + m.chunkLength(last)) {
            _received = Uint8List.fromList(bits);
            _receivedCount = bits.where((b) => b == 1).length;
          }
        }
      } on Object {
        // Unreadable checkpoint: start from scratch.
      }
    }
    if (_receivedCount == 0) await store.truncate(0);
    return resumeInfo();
  }

  ResumeInfo resumeInfo() {
    final m = _need();
    final missing = [
      for (var i = 0; i < m.chunkCount; i++)
        if (_received[i] == 0) i,
    ];
    return ResumeInfo(nextOffset: missing.isEmpty ? m.totalBytes : missing.first * m.chunkSize, missing: missing);
  }

  TransferManifest _need() {
    final m = _manifest;
    if (m == null) throw TransferStateError('use manifest', _state);
    return m;
  }

  /// Validates and stores a chunk. Never throws for bad data; see [ChunkAck].
  Future<ChunkAck> receive(Chunk c) async {
    if (_state != TransferState.receiving) throw TransferStateError('receive', _state);
    final m = _need();
    if (c.index < 0 || c.index >= m.chunkCount || c.offset != c.index * m.chunkSize) {
      return ChunkAck(c.index, ChunkStatus.badIndex);
    }
    if (c.bytes.length != m.chunkLength(c.index)) return ChunkAck(c.index, ChunkStatus.badSize);
    if (sha256Hex(c.bytes) != c.sha256) return ChunkAck(c.index, ChunkStatus.badChecksum);
    if (_received[c.index] == 1) return ChunkAck(c.index, ChunkStatus.duplicate);
    await store.writeAt(c.offset, c.bytes);
    _received[c.index] = 1;
    _receivedCount++;
    if (++_sinceCheckpoint >= checkpointEvery) await _checkpoint();
    return ChunkAck(c.index, ChunkStatus.accepted);
  }

  Future<void> _checkpoint() async {
    _sinceCheckpoint = 0;
    final m = _need();
    await checkpoints?.save(
      m.id,
      jsonEncode({
        'totalBytes': m.totalBytes,
        'chunkSize': m.chunkSize,
        'sha256': m.sha256,
        'received': base64Encode(_received),
      }),
    );
  }

  /// Persists the resume point now (e.g. when the connection drops).
  Future<void> saveCheckpoint() async {
    if (_state == TransferState.receiving) await _checkpoint();
  }

  /// All chunks present, length right and (when announced) whole-content
  /// SHA-256 equal. On mismatch the staged data is discarded and the state
  /// becomes `failed`. Returns whether the content is good.
  Future<bool> verify() async {
    if (_state != TransferState.receiving) throw TransferStateError('verify', _state);
    final m = _need();
    var ok = complete && await store.length() == m.totalBytes;
    if (ok && m.sha256 != null) {
      final out = DigestCatcher();
      final conv = sha256.startChunkedConversion(out);
      for (var o = 0; o < m.totalBytes; o += m.chunkSize) {
        conv.add(await store.read(o, m.chunkSize));
      }
      conv.close();
      ok = out.value.toString() == m.sha256;
    }
    if (ok) {
      _state = TransferState.verified;
    } else {
      _state = TransferState.failed;
      await store.discard();
      await checkpoints?.clear(m.id);
    }
    return ok;
  }

  /// Makes the verified content final.
  Future<void> commit() async {
    if (_state != TransferState.verified) throw TransferStateError('commit', _state);
    await store.commit();
    await checkpoints?.clear(_need().id);
    _state = TransferState.committed;
  }

  /// Cancels; with [keepForResume] the staged data and checkpoint stay.
  Future<void> abort({bool keepForResume = false}) async {
    if (_state == TransferState.committed) throw TransferStateError('abort', _state);
    final m = _manifest;
    if (keepForResume && m != null && _state == TransferState.receiving) {
      await _checkpoint();
    } else {
      await store.discard();
      if (m != null) await checkpoints?.clear(m.id);
    }
    _state = TransferState.aborted;
  }
}
