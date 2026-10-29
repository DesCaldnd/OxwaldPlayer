import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:oxwald_transfer/oxwald_transfer.dart';

import 'pairing_payload.dart';
import 'transfer_server.dart' show TransferHeaders;

/// Failure kinds of [TransferClient]; [retryable] ones are retried with backoff.
enum ClientErrorKind { auth, certificate, network, protocol, interrupted }

class TransferClientException implements Exception {
  const TransferClientException(this.kind, this.message);

  final ClientErrorKind kind;
  final String message;

  bool get retryable => kind == ClientErrorKind.network;

  @override
  String toString() => 'TransferClientException(${kind.name}): $message';
}

typedef Delay = Future<void> Function(Duration d);

/// Receiver side of channel A. The [HttpClient] trusts no root certificate; `badCertificateCallback` accepts exactly
/// the certificate whose SHA-256 equals the one from the QR code (pinning).
class TransferClient {
  TransferClient(
    this.payload, {
    HttpClient? httpClient,
    this.requestTimeout = const Duration(seconds: 20),
    this.connectTimeout = const Duration(seconds: 4),
  }) {
    _http =
        httpClient ??
        (HttpClient(context: SecurityContext(withTrustedRoots: false))
          ..connectionTimeout = connectTimeout
          ..badCertificateCallback = _acceptPinned);
  }

  final PairingPayload payload;
  final Duration requestTimeout;
  final Duration connectTimeout;

  late final HttpClient _http;
  bool _pinRejected = false;
  String? _host;
  String? _sessionId;

  bool _acceptPinned(X509Certificate cert, String host, int port) {
    final ok = _constantTimeEq(sha256Hex(cert.der), payload.certSha256);
    if (!ok) _pinRejected = true;
    return ok;
  }

  static bool _constantTimeEq(String a, String b) {
    var d = a.length ^ b.length;
    for (var i = 0; i < a.length && i < b.length; i++) {
      d |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return d == 0;
  }

  /// Host that answered the last successful request.
  String? get host => _host;

  Future<HttpClientResponse> _send(String method, String host, String path, {List<int>? body}) async {
    final req = await _http.openUrl(method, Uri(scheme: 'https', host: host, port: payload.port, path: path)).timeout(
      requestTimeout + connectTimeout,
    );
    req.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${payload.token}');
    if (_sessionId != null) req.headers.set(TransferHeaders.session, _sessionId!);
    if (body != null) {
      req.headers.contentType = ContentType.json;
      req.add(body);
    }
    return (await req.close()).timeout(requestTimeout);
  }

  Future<Uint8List> _readAll(HttpClientResponse r) async {
    final b = BytesBuilder(copy: false);
    await for (final part in r.timeout(requestTimeout)) {
      b.add(part);
    }
    return b.takeBytes();
  }

  Future<T> _guard<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on TransferClientException {
      rethrow;
    } on HandshakeException catch (e) {
      if (_pinRejected) {
        throw const TransferClientException(ClientErrorKind.certificate, 'certificate does not match the QR code');
      }
      throw TransferClientException(ClientErrorKind.network, 'TLS: ${e.message}');
    } on TlsException catch (e) {
      if (_pinRejected) {
        throw const TransferClientException(ClientErrorKind.certificate, 'certificate does not match the QR code');
      }
      throw TransferClientException(ClientErrorKind.network, 'TLS: ${e.message}');
    } on Object catch (e) {
      throw TransferClientException(ClientErrorKind.network, '$e');
    }
  }

  void _checkStatus(HttpClientResponse r) {
    final s = r.statusCode;
    if (s == HttpStatus.unauthorized || s == HttpStatus.forbidden || s == HttpStatus.gone) {
      throw TransferClientException(ClientErrorKind.auth, 'refused: $s');
    }
    if (s >= 500) throw TransferClientException(ClientErrorKind.network, 'server error $s');
    if (s >= 400) throw TransferClientException(ClientErrorKind.protocol, 'unexpected status $s');
  }

  /// Tries every address of the QR code and returns the manifest; remembers the session.
  Future<TransferManifest> connect() async {
    TransferClientException? last;
    for (final ip in payload.ips) {
      try {
        return await _guard(() async {
          final r = await _send('GET', ip, '/manifest');
          _checkStatus(r);
          final bytes = await _readAll(r);
          final sid = r.headers.value(TransferHeaders.session);
          if (sid == null) throw const TransferClientException(ClientErrorKind.protocol, 'no session');
          try {
            final j = (jsonDecode(utf8.decode(bytes)) as Map).cast<String, Object?>();
            final m = TransferManifest.fromJson(j);
            _sessionId = sid;
            _host = ip;
            return m;
          } on Object {
            throw const TransferClientException(ClientErrorKind.protocol, 'bad manifest');
          }
        });
      } on TransferClientException catch (e) {
        last = e;
        if (!e.retryable) rethrow;
      }
    }
    throw last ?? const TransferClientException(ClientErrorKind.network, 'no address');
  }

  Future<Chunk> fetchChunk(int index) => _guard(() async {
    final r = await _send('GET', _need(), '/chunk/$index');
    _checkStatus(r);
    final bytes = await _readAll(r);
    final sha = r.headers.value(TransferHeaders.chunkSha256);
    final off = int.tryParse(r.headers.value(TransferHeaders.chunkOffset) ?? '');
    final idx = int.tryParse(r.headers.value(TransferHeaders.chunkIndex) ?? '');
    if (sha == null || off == null || idx == null) {
      throw const TransferClientException(ClientErrorKind.protocol, 'chunk headers missing');
    }
    return Chunk(index: idx, offset: off, bytes: bytes, sha256: sha);
  });

  /// Tells the sender it may stop; [ok] false reports a failed transfer.
  Future<void> done({bool ok = true}) => _guard(() async {
    final r = await _send('POST', _need(), '/done', body: utf8.encode(jsonEncode({'ok': ok})));
    await _readAll(r);
    _checkStatus(r);
  });

  String _need() => _host ?? (throw StateError('connect() first'));

  void close() => _http.close(force: true);
}

/// Drives [TransferSession] from a [TransferClient]: fetch every missing chunk, retry with backoff on network errors
/// (a changed Wi-Fi, a sleeping phone), re-handshake and resume from [ResumeInfo], then verify.
class TransferReceiver {
  TransferReceiver(
    this.client,
    this.session, {
    this.maxAttempts = 6,
    this.baseDelay = const Duration(milliseconds: 500),
    this.maxDelay = const Duration(seconds: 8),
    Delay? delay,
    this.onProgress,
    this.isCancelled,
  }) : _delay = delay ?? Future<void>.delayed;

  final TransferClient client;
  final TransferSession session;
  final int maxAttempts;
  final Duration baseDelay;
  final Duration maxDelay;
  final void Function(int receivedBytes, int totalBytes)? onProgress;
  final bool Function()? isCancelled;
  final Delay _delay;

  /// Number of retries performed (diagnostics / tests).
  int retries = 0;

  Duration _backoff(int attempt) {
    final ms = baseDelay.inMilliseconds * (1 << (attempt - 1));
    return Duration(milliseconds: ms > maxDelay.inMilliseconds ? maxDelay.inMilliseconds : ms);
  }

  /// Downloads everything and verifies. Returns when [TransferSession.state] is `verified`.
  /// Throws [TransferClientException] (checkpoint saved, resumable by calling [run] again with the same session).
  Future<void> run() async {
    final manifest = await _withRetry(client.connect);
    final resume = session.state == TransferState.idle ? await session.begin(manifest) : session.resumeInfo();
    final total = manifest.totalBytes;
    onProgress?.call(session.receivedBytes, total);
    for (final index in resume.missing) {
      var attempt = 0;
      while (true) {
        if (isCancelled?.call() ?? false) {
          await session.abort(keepForResume: true);
          throw const TransferClientException(ClientErrorKind.interrupted, 'cancelled');
        }
        try {
          final ack = await session.receive(await client.fetchChunk(index));
          if (ack.ok) break;
          throw TransferClientException(ClientErrorKind.network, 'chunk $index rejected: ${ack.status.name}');
        } on TransferClientException catch (e) {
          if (isCancelled?.call() ?? false) continue;
          if (!e.retryable || ++attempt >= maxAttempts) {
            await session.saveCheckpoint();
            rethrow;
          }
          retries++;
          await _delay(_backoff(attempt));
        }
      }
      onProgress?.call(session.receivedBytes, total);
    }
    if (!await session.verify()) {
      await _quietDone(ok: false);
      throw const TransferClientException(ClientErrorKind.protocol, 'verification failed');
    }
  }

  /// Commits the verified content and tells the sender.
  Future<void> finish() async {
    await session.commit();
    await _quietDone(ok: true);
  }

  Future<void> _quietDone({required bool ok}) async {
    try {
      await client.done(ok: ok);
    } on Object {
      // The sender may already be gone; the data is safe.
    }
  }

  Future<T> _withRetry<T>(Future<T> Function() f) async {
    var attempt = 0;
    while (true) {
      try {
        return await f();
      } on TransferClientException catch (e) {
        if (!e.retryable || ++attempt >= maxAttempts) rethrow;
        retries++;
        await _delay(_backoff(attempt));
      }
    }
  }
}
