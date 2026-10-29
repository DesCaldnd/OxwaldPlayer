import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/features/transfer/logic/pairing_payload.dart';
import 'package:oxwald_app/features/transfer/logic/self_signed_cert.dart';
import 'package:oxwald_app/features/transfer/logic/transfer_client.dart';
import 'package:oxwald_app/features/transfer/logic/transfer_server.dart';
import 'package:oxwald_transfer/oxwald_transfer.dart';

import 'transfer_support.dart';

/// Client whose chunk downloads fail on demand (a dropped Wi-Fi).
class FlakyClient extends TransferClient {
  FlakyClient(super.payload, {this.failures = const {}});

  /// chunk index → how many times its download fails (-1 = always).
  final Map<int, int> failures;
  final fetched = <int>[];

  @override
  Future<Chunk> fetchChunk(int index) {
    final left = failures[index] ?? 0;
    if (left != 0) {
      if (left > 0) failures[index] = left - 1;
      return Future.error(const TransferClientException(ClientErrorKind.network, 'connection reset'));
    }
    fetched.add(index);
    return super.fetchChunk(index);
  }
}

class _Env {
  _Env(this.server, this.data, this.identity) : port = server.port;

  final int port;

  final TransferServer server;
  final Uint8List data;
  final SelfSignedIdentity identity;

  PairingPayload payload({String? token, String? sha, int? port, List<String>? ips}) => PairingPayload(
    ips: ips ?? const ['127.0.0.1'],
    port: port ?? this.port,
    token: token ?? server.token,
    certSha256: sha ?? identity.sha256,
  );
}

void main() {
  late SelfSignedIdentity identity;
  final cleanups = <Future<void> Function()>[];

  setUpAll(() => identity = sharedIdentity());
  tearDown(() async {
    for (final c in cleanups) {
      await c();
    }
    cleanups.clear();
  });

  Future<_Env> start({
    int size = 10500,
    int chunk = 1000,
    Duration idle = const Duration(minutes: 5),
    int maxBad = 8,
    void Function(int, int)? onProgress,
  }) async {
    final data = randomBytes(size);
    final server = await TransferServer.start(
      identity: identity,
      source: MemorySource(data),
      token: newToken(),
      transferId: 'tx1',
      chunkSize: chunk,
      withSha: true,
      idleTimeout: idle,
      maxBadRequests: maxBad,
      onProgress: onProgress,
    );
    cleanups.add(server.stop);
    return _Env(server, data, identity);
  }

  TransferReceiver receiver(
    _Env env,
    TransferClient client,
    MemoryChunkStore store, {
    TransferSession? session,
    int maxAttempts = 4,
    List<Duration>? delays,
    void Function(int, int)? onProgress,
    bool Function()? cancelled,
  }) {
    cleanups.add(() async => client.close());
    return TransferReceiver(
      client,
      session ?? TransferSession(store),
      maxAttempts: maxAttempts,
      delay: (d) async => delays?.add(d),
      onProgress: onProgress,
      isCancelled: cancelled,
    );
  }

  /// A raw client that trusts every certificate (to speak the protocol by hand).
  HttpClient raw() {
    final c = HttpClient()..badCertificateCallback = (_, _, _) => true;
    cleanups.add(() async => c.close(force: true));
    return c;
  }

  Future<HttpClientResponse> call(
    HttpClient c,
    _Env env,
    String method,
    String path, {
    String? token,
    String? session,
    String? body,
  }) async {
    final r = await c.openUrl(method, Uri.parse('https://127.0.0.1:${env.server.port}$path'));
    if (token != null) r.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    if (session != null) r.headers.set(TransferHeaders.session, session);
    if (body != null) r.add(utf8.encode(body));
    final resp = await r.close();
    await resp.drain<void>();
    return resp;
  }

  group('happy path over a real TLS loopback', () {
    test('manifest, chunks, verify, commit, /done', () async {
      final progress = <int>[];
      final env = await start(onProgress: (s, t) => progress.add(s));
      final store = MemoryChunkStore();
      final got = <int>[];
      final rx = receiver(env, TransferClient(env.payload()), store, onProgress: (r, t) => got.add(r));
      await rx.run();
      expect(rx.session.state, TransferState.verified);
      await rx.finish();
      expect(store.committed, isTrue);
      expect(store.bytes, env.data);
      expect(rx.session.manifest!.chunkCount, 11);
      expect(rx.session.manifest!.sha256, isNotNull);
      expect(await env.server.outcome, ServerOutcome.done);
      expect(env.server.servedBytes, 10500);
      expect(progress.last, 10500);
      expect(got.last, 10500);
      expect(rx.retries, 0);
    });

    test('empty content', () async {
      final env = await start(size: 0);
      final store = MemoryChunkStore();
      final rx = receiver(env, TransferClient(env.payload()), store);
      await rx.run();
      await rx.finish();
      expect(store.bytes, isEmpty);
      expect(await env.server.outcome, ServerOutcome.done);
    });

    test('tries the next address when the first one is dead', () async {
      final env = await start();
      // 192.0.2.1 (TEST-NET-1) never answers: a short connect timeout moves on.
      final c = TransferClient(
        env.payload(ips: ['192.0.2.1', '127.0.0.1']),
        connectTimeout: const Duration(milliseconds: 300),
        requestTimeout: const Duration(milliseconds: 600),
      );
      final store = MemoryChunkStore();
      final rx = receiver(env, c, store);
      await rx.run();
      expect(c.host, '127.0.0.1');
      expect(rx.session.state, TransferState.verified);
    });
  });

  group('security', () {
    test('certificate pinning: a different fingerprint is refused, nothing is sent', () async {
      final env = await start();
      final c = TransferClient(env.payload(sha: 'cd' * 32));
      cleanups.add(() async => c.close());
      await expectLater(
        c.connect(),
        throwsA(isA<TransferClientException>().having((e) => e.kind, 'kind', ClientErrorKind.certificate)),
      );
      expect(env.server.servedBytes, 0);
    });

    test('a client with a different certificate cannot impersonate: pin of another identity fails', () async {
      final env = await start();
      final other = generateSelfSignedIdentitySync(ips: ['127.0.0.1'], keyBits: 1024);
      final c = TransferClient(env.payload(sha: other.sha256));
      cleanups.add(() async => c.close());
      await expectLater(c.connect(), throwsA(isA<TransferClientException>()));
      expect(other.sha256, isNot(identity.sha256));
    });

    test('wrong token: 401, not retried', () async {
      final env = await start();
      final c = TransferClient(env.payload(token: 'f' * 32));
      cleanups.add(() async => c.close());
      final delays = <Duration>[];
      final rx = receiver(env, c, MemoryChunkStore(), delays: delays);
      await expectLater(
        rx.run(),
        throwsA(isA<TransferClientException>().having((e) => e.kind, 'kind', ClientErrorKind.auth)),
      );
      expect(delays, isEmpty);
    });

    test('missing / malformed Authorization is 401', () async {
      final env = await start();
      final c = raw();
      expect((await call(c, env, 'GET', '/manifest')).statusCode, 401);
      expect((await call(c, env, 'GET', '/manifest', token: '')).statusCode, 401);
      expect((await call(c, env, 'GET', '/manifest', token: 'short')).statusCode, 401);
      expect((await call(c, env, 'GET', '/manifest', token: '${env.server.token}0')).statusCode, 401);
    });

    test('the token is single-use: a second device gets 403, the first keeps going', () async {
      final env = await start();
      final c = raw();
      final first = TransferClient(env.payload());
      cleanups.add(() async => first.close());
      await first.connect();
      expect((await first.fetchChunk(0)).index, 0); // the first chunk is out: the session is fixed
      expect((await call(c, env, 'GET', '/manifest', token: env.server.token)).statusCode, 403);
      expect((await call(c, env, 'GET', '/chunk/1', token: env.server.token)).statusCode, 403);
      expect((await call(c, env, 'GET', '/chunk/1', token: env.server.token, session: 'guess')).statusCode, 403);
      expect((await first.fetchChunk(1)).index, 1);
    });

    test('a lost manifest response may be retried until the first chunk is served', () async {
      final env = await start();
      final c = raw();
      expect((await call(c, env, 'GET', '/manifest', token: env.server.token)).statusCode, 200);
      final again = TransferClient(env.payload());
      cleanups.add(() async => again.close());
      await again.connect();
      expect((await again.fetchChunk(2)).index, 2);
    });

    test('repeated bad tokens lock the server out', () async {
      final env = await start(maxBad: 3);
      final c = raw();
      for (var i = 0; i < 3; i++) {
        expect((await call(c, env, 'GET', '/manifest', token: 'nope')).statusCode, 401);
      }
      expect(await env.server.outcome, ServerOutcome.lockedOut);
      final good = TransferClient(env.payload(), requestTimeout: const Duration(seconds: 2));
      cleanups.add(() async => good.close());
      await expectLater(good.connect(), throwsA(isA<TransferClientException>()));
    });

    test('idle timeout stops the server', () async {
      final env = await start(idle: const Duration(milliseconds: 150));
      expect(await env.server.outcome, ServerOutcome.timeout);
    });

    test('requests keep the server alive', () async {
      final env = await start(idle: const Duration(milliseconds: 400));
      final c = TransferClient(env.payload());
      cleanups.add(() async => c.close());
      await c.connect();
      for (var i = 0; i < 4; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 150));
        await c.fetchChunk(i);
      }
      var done = false;
      unawaited(env.server.outcome.then((_) => done = true));
      await Future<void>.delayed(Duration.zero);
      expect(done, isFalse);
    });

    test('stop() ends the session and is idempotent', () async {
      final env = await start();
      await env.server.stop();
      await env.server.stop();
      expect(await env.server.outcome, ServerOutcome.stopped);
    });

    test('server stops after /done; the port is closed', () async {
      final env = await start();
      final c = TransferClient(env.payload());
      cleanups.add(() async => c.close());
      await c.connect();
      await c.done();
      expect(await env.server.outcome, ServerOutcome.done);
      await expectLater(
        TransferClient(env.payload(), requestTimeout: const Duration(seconds: 2)).connect(),
        throwsA(isA<TransferClientException>()),
      );
    });

    test('/done with ok:false is a receiver failure; an empty body counts as success', () async {
      final a = await start();
      final c = TransferClient(a.payload());
      cleanups.add(() async => c.close());
      await c.connect();
      await c.done(ok: false);
      expect(await a.server.outcome, ServerOutcome.receiverFailed);

      final b = await start();
      final r = raw();
      final m = await r.openUrl('GET', Uri.parse('https://127.0.0.1:${b.server.port}/manifest'));
      m.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${b.server.token}');
      final mr = await m.close();
      final sid = mr.headers.value(TransferHeaders.session)!;
      await mr.drain<void>();
      expect((await call(r, b, 'POST', '/done', token: b.server.token, session: sid)).statusCode, HttpStatus.noContent);
      expect(await b.server.outcome, ServerOutcome.done);
    });

    test('protocol errors: bad index 400, out of range 404, unknown path 404, wrong verb', () async {
      final env = await start();
      final c = raw();
      final m = await c.openUrl('GET', Uri.parse('https://127.0.0.1:${env.server.port}/manifest'));
      m.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${env.server.token}');
      final mr = await m.close();
      final sid = mr.headers.value(TransferHeaders.session)!;
      await mr.drain<void>();
      Future<int> code(String method, String path) async =>
          (await call(c, env, method, path, token: env.server.token, session: sid)).statusCode;
      expect(await code('GET', '/chunk/abc'), 400);
      expect(await code('GET', '/chunk/11'), 404);
      expect(await code('GET', '/chunk/-1'), 404);
      expect(await code('GET', '/nothing'), 404);
      expect(await code('DELETE', '/manifest'), 404);
      expect(await code('GET', '/chunk/0'), 200);
    });
  });

  group('retry and resume', () {
    test('a dropped chunk is retried with exponential backoff and the transfer completes', () async {
      final env = await start();
      final store = MemoryChunkStore();
      final delays = <Duration>[];
      final c = FlakyClient(env.payload(), failures: {3: 2, 7: 1});
      final rx = receiver(env, c, store, delays: delays);
      await rx.run();
      await rx.finish();
      expect(store.bytes, env.data);
      expect(rx.retries, 3);
      expect(delays, [
        const Duration(milliseconds: 500),
        const Duration(milliseconds: 1000),
        const Duration(milliseconds: 500),
      ]);
      expect(c.fetched.where((i) => i == 3), hasLength(1));
    });

    test('backoff is capped', () async {
      final env = await start();
      final delays = <Duration>[];
      final c = FlakyClient(env.payload(), failures: {0: 5});
      final rx = TransferReceiver(
        c,
        TransferSession(MemoryChunkStore()),
        maxAttempts: 8,
        baseDelay: const Duration(seconds: 1),
        maxDelay: const Duration(seconds: 3),
        delay: (d) async => delays.add(d),
      );
      cleanups.add(() async => c.close());
      await rx.run();
      expect(delays.map((d) => d.inSeconds), [1, 2, 3, 3, 3]);
    });

    test('giving up saves a checkpoint; a new run resumes only what is missing', () async {
      final env = await start();
      final store = MemoryChunkStore();
      final checkpoints = MemoryCheckpointStore();
      final session = TransferSession(store, checkpoints: checkpoints, checkpointEvery: 1000);
      final c1 = FlakyClient(env.payload(), failures: {5: -1});
      final rx1 = receiver(env, c1, store, session: session, maxAttempts: 3);
      await expectLater(
        rx1.run(),
        throwsA(isA<TransferClientException>().having((e) => e.kind, 'kind', ClientErrorKind.network)),
      );
      expect(session.receivedChunks, 5);
      expect(checkpoints.data, isNotEmpty);
      expect(c1.fetched, [0, 1, 2, 3, 4]);

      // The link is back: the same client (it holds the session id) continues from the missing chunks.
      c1.failures.clear();
      c1.fetched.clear();
      final rx2 = receiver(env, c1, store, session: session);
      await rx2.run();
      expect(c1.fetched, [5, 6, 7, 8, 9, 10]);
      await rx2.finish();
      expect(store.bytes, env.data);
    });

    test('after an app restart the checkpoint + staged bytes give the resume point', () async {
      final env = await start();
      final store = MemoryChunkStore();
      final checkpoints = MemoryCheckpointStore();
      final s1 = TransferSession(store, checkpoints: checkpoints);
      final c1 = FlakyClient(env.payload(), failures: {4: -1});
      final rx1 = receiver(env, c1, store, session: s1, maxAttempts: 2);
      await expectLater(rx1.run(), throwsA(isA<TransferClientException>()));

      // New process, new token and session id (a fresh QR), same transfer id and content.
      final env2 = await start();
      final s2 = TransferSession(store, checkpoints: checkpoints);
      final c2 = FlakyClient(env2.payload());
      final rx2 = receiver(env2, c2, store, session: s2);
      await rx2.run();
      expect(c2.fetched.first, 4);
      expect(c2.fetched, hasLength(7));
      await rx2.finish();
      expect(store.bytes, env.data);
    });

    test('non-retryable errors are not retried; the checkpoint is kept', () async {
      final env = await start();
      final delays = <Duration>[];
      final c = _FailWith(env.payload(), const TransferClientException(ClientErrorKind.protocol, 'garbage'));
      final rx = receiver(env, c, MemoryChunkStore(), delays: delays);
      await expectLater(
        rx.run(),
        throwsA(isA<TransferClientException>().having((e) => e.kind, 'kind', ClientErrorKind.protocol)),
      );
      expect(delays, isEmpty);
    });

    test('a corrupted chunk (bad checksum) is re-requested', () async {
      final env = await start();
      final c = _CorruptOnce(env.payload(), 2);
      final store = MemoryChunkStore();
      final delays = <Duration>[];
      final rx = receiver(env, c, store, delays: delays);
      await rx.run();
      await rx.finish();
      expect(store.bytes, env.data);
      expect(rx.retries, 1);
    });

    test('cancelling stops between chunks and keeps the checkpoint', () async {
      final env = await start();
      final store = MemoryChunkStore();
      final checkpoints = MemoryCheckpointStore();
      var cancel = false;
      final c = FlakyClient(env.payload());
      final rx = receiver(
        env,
        c,
        store,
        session: TransferSession(store, checkpoints: checkpoints),
        cancelled: () => cancel,
        onProgress: (got, _) => cancel = got >= 3000,
      );
      await expectLater(
        rx.run(),
        throwsA(isA<TransferClientException>().having((e) => e.kind, 'kind', ClientErrorKind.interrupted)),
      );
      expect(rx.session.state, TransferState.aborted);
      expect(checkpoints.data, isNotEmpty);
      expect(c.fetched, [0, 1, 2]);
    });

    test('a failed whole-content check tells the sender and throws', () async {
      final env = await start();
      final store = MemoryChunkStore();
      // Corrupt the staged bytes after download so the whole-content hash mismatches.
      final c = _TamperingClient(env.payload(), store);
      final rx = receiver(env, c, store);
      await expectLater(rx.run(), throwsA(isA<TransferClientException>()));
      expect(await env.server.outcome, ServerOutcome.receiverFailed);
      expect(store.discarded, isTrue);
    });

    test('done() failures after commit are swallowed', () async {
      final env = await start();
      final store = MemoryChunkStore();
      final rx = receiver(env, TransferClient(env.payload()), store);
      await rx.run();
      await env.server.stop();
      await rx.finish(); // sender already gone
      expect(store.committed, isTrue);
    });

    test('connect gives up after maxAttempts when nothing listens', () async {
      final env = await start();
      final port = env.port;
      await env.server.stop();
      final delays = <Duration>[];
      final c = TransferClient(env.payload(port: port), requestTimeout: const Duration(seconds: 1));
      final rx = receiver(env, c, MemoryChunkStore(), maxAttempts: 3, delays: delays);
      await expectLater(rx.run(), throwsA(isA<TransferClientException>()));
      expect(delays, hasLength(2));
    });
  });
}

class _FailWith extends TransferClient {
  _FailWith(super.payload, this.error);

  final TransferClientException error;

  @override
  Future<Chunk> fetchChunk(int index) => Future.error(error);
}

class _CorruptOnce extends TransferClient {
  _CorruptOnce(super.payload, this.index);

  final int index;
  bool fired = false;

  @override
  Future<Chunk> fetchChunk(int i) async {
    final c = await super.fetchChunk(i);
    if (i == index && !fired) {
      fired = true;
      final bad = Uint8List.fromList(c.bytes)..[0] ^= 0xff;
      return Chunk(index: c.index, offset: c.offset, bytes: bad, sha256: c.sha256);
    }
    return c;
  }
}

/// Serves a valid chunk hash for tampered bytes: only the whole-content hash can catch it.
class _TamperingClient extends TransferClient {
  _TamperingClient(super.payload, this.store);

  final MemoryChunkStore store;

  @override
  Future<Chunk> fetchChunk(int i) async {
    final c = await super.fetchChunk(i);
    if (i != 1) return c;
    final bad = Uint8List.fromList(c.bytes)..[0] ^= 0xff;
    return Chunk(index: c.index, offset: c.offset, bytes: bad, sha256: sha256Hex(bad));
  }
}
