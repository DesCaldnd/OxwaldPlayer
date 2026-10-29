import 'dart:convert';
import 'dart:typed_data';

import 'package:oxwald_transfer/oxwald_transfer.dart';
import 'package:test/test.dart';

import 'helpers.dart';

Uint8List content(int n) => Uint8List.fromList([for (var i = 0; i < n; i++) (i * 31 + i ~/ 7) & 255]);

void main() {
  final data = content(10 * 1024 + 123); // 11 chunks of 1 KiB, the last one 123 bytes
  late MemorySource source;
  late ChunkSender sender;

  setUp(() {
    source = MemorySource(data);
    sender = ChunkSender(source, id: 't1', name: 'backup.oxbak', chunkSize: 1024);
  });

  test('manifest arithmetic and json', () async {
    final m = await sender.manifest(withSha: true);
    expect(m.chunkCount, 11);
    expect(m.chunkLength(0), 1024);
    expect(m.chunkLength(10), 123);
    expect(m.sha256, sha256Hex(data));
    expect(m.sha256, await sha256OfSource(source, chunkSize: 100));
    final back = TransferManifest.fromJson(jsonDecode(jsonEncode(m.toJson())) as Map<String, Object?>);
    expect(
      (back.id, back.name, back.totalBytes, back.chunkSize, back.sha256),
      ('t1', 'backup.oxbak', data.length, 1024, m.sha256),
    );
    expect((await sender.manifest()).sha256, isNull);
    expect(const TransferManifest(id: 'e', name: 'e', totalBytes: 0).chunkCount, 0);
  });

  test('sender: all chunks, from an offset, only some', () async {
    final all = await sender.chunks().toList();
    expect(all.map((c) => c.offset), [for (var i = 0; i < 11; i++) i * 1024]);
    expect(all.last.bytes, hasLength(123));
    expect(all.first.sha256, sha256Hex(data.sublist(0, 1024)));
    expect((await sender.chunks(fromOffset: 3000).map((c) => c.index).toList()).first, 2);
    expect(await sender.chunks(only: [9, 1]).map((c) => c.index).toList(), [9, 1]);
    expect(sender.chunks(only: [11]).toList(), throwsRangeError);
    expect(await ChunkSender(MemorySource(Uint8List(0)), id: 'z', name: 'z').chunks().toList(), isEmpty);
  });

  test('happy path: manifest → chunks → verify → commit', () async {
    final store = MemoryChunkStore();
    final s = TransferSession(store);
    expect(s.state, TransferState.idle);
    final info = await s.begin(await sender.manifest(withSha: true));
    expect((info.nextOffset, info.missing.length), (0, 11));
    expect(s.state, TransferState.receiving);
    await for (final c in sender.chunks()) {
      expect((await s.receive(c)).status, ChunkStatus.accepted);
    }
    expect(s.complete, isTrue);
    expect((s.receivedChunks, s.receivedBytes), (11, data.length));
    expect(s.resumeInfo().nextOffset, data.length);
    expect(await s.verify(), isTrue);
    expect(s.state, TransferState.verified);
    await s.commit();
    expect(s.state, TransferState.committed);
    expect(store.committed, isTrue);
    expect(store.bytes, data);
  });

  test('chunks may arrive out of order; duplicates and bad chunks are refused without breaking the session', () async {
    final store = MemoryChunkStore();
    final s = TransferSession(store);
    await s.begin(await sender.manifest());
    final chunks = await sender.chunks().toList();
    for (final c in chunks.reversed) {
      expect((await s.receive(c)).ok, isTrue);
    }
    final dup = await s.receive(chunks[4]);
    expect((dup.status, dup.ok), (ChunkStatus.duplicate, true));

    final s2 = TransferSession(MemoryChunkStore());
    await s2.begin(await sender.manifest());
    final c = chunks[2];
    expect(
      (await s2.receive(Chunk(index: 99, offset: 99 * 1024, bytes: c.bytes, sha256: c.sha256))).status,
      ChunkStatus.badIndex,
    );
    expect(
      (await s2.receive(Chunk(index: -1, offset: -1024, bytes: c.bytes, sha256: c.sha256))).status,
      ChunkStatus.badIndex,
    );
    expect(
      (await s2.receive(Chunk(index: 2, offset: 5, bytes: c.bytes, sha256: c.sha256))).status,
      ChunkStatus.badIndex,
    );
    expect(
      (await s2.receive(Chunk(index: 2, offset: 2048, bytes: c.bytes.sublist(1), sha256: c.sha256))).status,
      ChunkStatus.badSize,
    );
    final tampered = Uint8List.fromList(c.bytes)..[7] ^= 1;
    final bad = await s2.receive(Chunk(index: 2, offset: 2048, bytes: tampered, sha256: c.sha256));
    expect((bad.status, bad.ok), (ChunkStatus.badChecksum, false));
    expect(s2.receivedChunks, 0);
    expect((await s2.receive(c)).ok, isTrue); // the sender simply resends
    expect(s2.state, TransferState.receiving);
  });

  test('incomplete content cannot be verified: failed, staged data dropped', () async {
    final store = MemoryChunkStore();
    final s = TransferSession(store);
    await s.begin(await sender.manifest());
    await s.receive((await sender.chunks().first));
    expect(await s.verify(), isFalse);
    expect(s.state, TransferState.failed);
    expect(store.discarded, isTrue);
    expect(s.commit, throwsA(isA<TransferStateError>()));
  });

  test('whole-content sha256 mismatch after all chunks fails verification', () async {
    final m = await sender.manifest();
    final wrong = TransferManifest(
      id: m.id,
      name: m.name,
      totalBytes: m.totalBytes,
      chunkSize: 1024,
      sha256: sha256Hex([1]),
    );
    final cp = MemoryCheckpointStore();
    final s = TransferSession(MemoryChunkStore(), checkpoints: cp);
    await s.begin(wrong);
    await for (final c in sender.chunks()) {
      await s.receive(c);
    }
    expect(await s.verify(), isFalse);
    expect(s.state, TransferState.failed);
    expect(cp.data, isEmpty);
  });

  test('resume: a new session continues from the checkpoint over the same staging store', () async {
    final store = MemoryChunkStore();
    final cp = MemoryCheckpointStore();
    final m = await sender.manifest(withSha: true);
    var s = TransferSession(store, checkpoints: cp, checkpointEvery: 4);
    await s.begin(m);
    final chunks = await sender.chunks().toList();
    for (final c in chunks.take(6)) {
      await s.receive(c);
    }
    // Connection drops here; 4 chunks were checkpointed automatically, 2 more are saved on abort.
    await s.abort(keepForResume: true);
    expect(s.state, TransferState.aborted);
    expect(store.discarded, isFalse);

    s = TransferSession(store, checkpoints: cp);
    final info = await s.begin(m);
    expect(info.nextOffset, 6 * 1024);
    expect(info.missing, [6, 7, 8, 9, 10]);
    // The sender restarts from the offset the receiver reports.
    await for (final c in sender.chunks(fromOffset: info.nextOffset)) {
      await s.receive(c);
    }
    expect(await s.verify(), isTrue);
    await s.commit();
    expect(store.bytes, data);
    expect(cp.data, isEmpty);
  });

  test('resume with holes: only the missing chunks are requested', () async {
    final store = MemoryChunkStore();
    final cp = MemoryCheckpointStore();
    final m = await sender.manifest();
    var s = TransferSession(store, checkpoints: cp, checkpointEvery: 1000);
    await s.begin(m);
    final chunks = await sender.chunks().toList();
    for (final i in [0, 1, 5, 10]) {
      await s.receive(chunks[i]);
    }
    await s.saveCheckpoint();
    s = TransferSession(store, checkpoints: cp);
    final info = await s.begin(m);
    expect(info.nextOffset, 2 * 1024);
    expect(info.missing, [2, 3, 4, 6, 7, 8, 9]);
    await for (final c in sender.chunks(only: info.missing)) {
      await s.receive(c);
    }
    expect(await s.verify(), isTrue);
  });

  test('unusable checkpoints are ignored', () async {
    final m = await sender.manifest();
    final chunks = await sender.chunks().toList();

    Future<ResumeInfo> resumeWith(String? saved, {MemoryChunkStore? store}) async {
      final cp = MemoryCheckpointStore();
      if (saved != null) cp.data['t1'] = saved;
      final s = TransferSession(store ?? MemoryChunkStore(), checkpoints: cp);
      return s.begin(m);
    }

    String cpJson({int total = 0, int chunk = 1024, Object? sha, List<int>? bits}) => jsonEncode({
      'totalBytes': total == 0 ? data.length : total,
      'chunkSize': chunk,
      'sha256': sha,
      'received': base64Encode(bits ?? [1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
    });

    expect((await resumeWith('garbage')).missing, hasLength(11));
    expect((await resumeWith(cpJson(total: 5))).missing, hasLength(11)); // other content
    expect((await resumeWith(cpJson(chunk: 512))).missing, hasLength(11));
    expect((await resumeWith(cpJson(sha: 'abc'))).missing, hasLength(11));
    expect((await resumeWith(cpJson(bits: [1, 0]))).missing, hasLength(11)); // wrong size
    // Bitmap claims two chunks but the staging file is empty: start over.
    expect((await resumeWith(cpJson())).missing, hasLength(11));
    // Staging holds the data: accepted.
    final staged = MemoryChunkStore()..bytes;
    await staged.writeAt(0, data.sublist(0, 2048));
    expect((await resumeWith(cpJson(), store: staged)).missing, hasLength(9));
    // An empty bitmap is fine as well.
    expect((await resumeWith(cpJson(bits: List.filled(11, 0)), store: staged)).missing, hasLength(11));
    expect(chunks, hasLength(11));
  });

  test('state machine guards', () async {
    final s = TransferSession(MemoryChunkStore());
    final m = await sender.manifest();
    final c = (await sender.chunks().first);
    expect(() => s.receive(c), throwsA(isA<TransferStateError>()));
    expect(s.verify, throwsA(isA<TransferStateError>()));
    expect(s.commit, throwsA(isA<TransferStateError>()));
    expect(s.resumeInfo, throwsA(isA<TransferStateError>()));
    expect((s.receivedBytes, s.complete, s.manifest), (0, false, null));
    expect(
      () => s.begin(const TransferManifest(id: 'x', name: 'x', totalBytes: 10, chunkSize: 0)),
      throwsA(isA<ArgumentError>()),
    );
    // A rejected manifest does not poison the session? It was not accepted, state stays idle.
    expect(s.state, TransferState.idle);
    await s.begin(m);
    expect(() => s.begin(m), throwsA(isA<TransferStateError>()));
    await s.saveCheckpoint(); // without a checkpoint store: no-op
    await s.abort();
    expect(s.state, TransferState.aborted);
    await s.saveCheckpoint(); // not receiving: no-op

    final done = TransferSession(MemoryChunkStore());
    await done.begin(await ChunkSender(MemorySource(Uint8List(0)), id: 'e', name: 'e').manifest());
    expect(await done.verify(), isTrue); // empty content is complete
    await done.commit();
    expect(() => done.abort(), throwsA(isA<TransferStateError>()));
    expect(TransferStateError('x', TransferState.idle).toString(), contains('idle'));
  });

  test('abort without keepForResume clears the checkpoint', () async {
    final cp = MemoryCheckpointStore();
    final store = MemoryChunkStore();
    final s = TransferSession(store, checkpoints: cp, checkpointEvery: 1);
    await s.begin(await sender.manifest());
    await s.receive(await sender.chunks().first);
    expect(cp.data, isNotEmpty);
    await s.abort();
    expect(cp.data, isEmpty);
    expect(store.discarded, isTrue);
  });

  test('an .oxbak survives the whole channel', () async {
    final db = openDb();
    addTearDown(db.close);
    final ids = await seedSource(db);
    await seedState(db, ids);
    final bytes = await exportBytes(db);
    final tx = ChunkSender(MemorySource(bytes), id: 'bk', name: 'x.oxbak', chunkSize: 4096);
    final store = MemoryChunkStore();
    final rx = TransferSession(store);
    await rx.begin(await tx.manifest(withSha: true));
    await for (final c in tx.chunks()) {
      await rx.receive(c);
    }
    expect(await rx.verify(), isTrue);
    await rx.commit();
    final r = await readerOf(store.bytes);
    expect((await r.verify()).ok, isTrue);
  });

  test('memory stores behave', () async {
    final s = MemoryChunkStore();
    await s.writeAt(5, [1, 2]);
    expect(await s.length(), 7);
    expect(await s.read(5, 10), [1, 2]);
    expect(await s.read(50, 10), isEmpty);
    await s.truncate(6);
    expect(await s.length(), 6);
    await s.truncate(60);
    expect(await s.length(), 6);
    final src = MemorySource(Uint8List.fromList([1, 2, 3]));
    expect(await src.read(5, 1), isEmpty);
    expect(await src.read(1, 99), [2, 3]);
    expect(() => src.read(-1, 1), throwsRangeError);
    final sink = MemorySink();
    await sink.add([1, 2]);
    await sink.add(Uint8List.fromList([3]));
    expect(sink.length, 3);
    await sink.close();
    expect(() => sink.add([1]), throwsStateError);
  });
}
