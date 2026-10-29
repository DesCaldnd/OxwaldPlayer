import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:oxwald_transfer/oxwald_transfer.dart';

import 'lan_addresses.dart';
import 'pairing_payload.dart' show newToken;
import 'self_signed_cert.dart';

/// Header names of the LAN protocol.
abstract final class TransferHeaders {
  static const session = 'x-session';
  static const chunkIndex = 'x-chunk-index';
  static const chunkOffset = 'x-chunk-offset';
  static const chunkSha256 = 'x-chunk-sha256';
}

/// How a served session ended.
enum ServerOutcome { done, receiverFailed, timeout, lockedOut, stopped }

/// HTTPS server of the sender (§11.2.1 channel A): `GET /manifest`, `GET /chunk/<i>`, `POST /done`.
///
/// Security: TLS with an in-memory self-signed certificate (the receiver pins its SHA-256); every request needs
/// `Authorization: Bearer <token>`; the token is consumed by the first `/manifest` (it then hands out a random
/// session id that must accompany every later request, so a second device cannot join; a lost manifest response may
/// be retried until the first chunk is served); only loopback / private IPv4 peers are served; too many bad
/// requests lock the server; it stops after `/done`, [idleTimeout] without a valid request, or [stop].
class TransferServer {
  TransferServer._(
    this._server,
    this._sender,
    this._manifest,
    this.token,
    this._idleTimeout,
    this._maxBadRequests,
    this._progress,
  );

  /// Binds on all IPv4 interfaces (peers are filtered), random port.
  static Future<TransferServer> start({
    required SelfSignedIdentity identity,
    required ByteSource source,
    required String token,
    required String transferId,
    String name = 'backup.oxbak',
    int chunkSize = defaultChunkSize,
    bool withSha = false,
    Duration idleTimeout = const Duration(minutes: 10),
    int maxBadRequests = 8,
    InternetAddress? bindAddress,
    void Function(int servedBytes, int totalBytes)? onProgress,
  }) async {
    final sender = ChunkSender(source, id: transferId, name: name, chunkSize: chunkSize);
    final manifest = await sender.manifest(withSha: withSha);
    final server = await HttpServer.bindSecure(bindAddress ?? InternetAddress.anyIPv4, 0, identity.serverContext());
    final s = TransferServer._(server, sender, manifest, token, idleTimeout, maxBadRequests, onProgress);
    s._listen();
    s._touch();
    return s;
  }

  final HttpServer _server;
  final ChunkSender _sender;
  final TransferManifest _manifest;
  final String token;
  final Duration _idleTimeout;
  final int _maxBadRequests;
  final void Function(int servedBytes, int totalBytes)? _progress;

  final _outcome = Completer<ServerOutcome>();
  Timer? _idle;
  String? _sessionId;
  final _served = <int>{};
  int _servedBytes = 0;
  int _bad = 0;
  bool _stopped = false;

  int get port => _server.port;
  TransferManifest get manifest => _manifest;
  Future<ServerOutcome> get outcome => _outcome.future;
  int get servedBytes => _servedBytes;

  void _listen() {
    _server.listen(
      (req) async {
        try {
          await _handle(req);
        } on Object {
          try {
            req.response.statusCode = HttpStatus.internalServerError;
            await req.response.close();
          } on Object {
            // Connection is gone.
          }
        }
      },
      onError: (Object _) {}, // failed TLS handshakes of strangers
      cancelOnError: false,
    );
  }

  void _touch() {
    _idle?.cancel();
    _idle = Timer(_idleTimeout, () => _finish(ServerOutcome.timeout));
  }

  Future<void> _reply(HttpRequest req, int status, [String? text]) async {
    req.response.statusCode = status;
    if (text != null) req.response.write(text);
    await req.response.close();
  }

  bool _tokenOk(String? header) {
    if (header == null || !header.startsWith('Bearer ')) return false;
    final given = utf8.encode(header.substring(7).trim().toLowerCase());
    final want = utf8.encode(token);
    var diff = given.length ^ want.length;
    for (var i = 0; i < want.length; i++) {
      diff |= (i < given.length ? given[i] : 0) ^ want[i];
    }
    return diff == 0;
  }

  Future<void> _bad401(HttpRequest req) async {
    await _reply(req, HttpStatus.unauthorized);
    if (++_bad >= _maxBadRequests) await _finish(ServerOutcome.lockedOut);
  }

  Future<void> _handle(HttpRequest req) async {
    if (_stopped) return _reply(req, HttpStatus.gone);
    if (!isLanPeer(req.connectionInfo!.remoteAddress)) return _reply(req, HttpStatus.forbidden);
    if (!_tokenOk(req.headers.value(HttpHeaders.authorizationHeader))) return _bad401(req);

    final path = req.uri.path;
    final given = req.headers.value(TransferHeaders.session);
    if (req.method == 'GET' && path == '/manifest') {
      // First use of the token (or a retry before any chunk was served) opens the session.
      if (_sessionId != null && !(given == _sessionId || _served.isEmpty)) return _reply(req, HttpStatus.forbidden);
      if (_sessionId == null || given != _sessionId) _sessionId = newToken();
      _touch();
      req.response.headers
        ..set(TransferHeaders.session, _sessionId!)
        ..contentType = ContentType.json;
      req.response.write(jsonEncode(_manifest.toJson()));
      return req.response.close();
    }
    if (_sessionId == null || given != _sessionId) return _reply(req, HttpStatus.forbidden);
    _touch();

    if (req.method == 'GET' && path.startsWith('/chunk/')) {
      final i = int.tryParse(path.substring(7));
      if (i == null) return _reply(req, HttpStatus.badRequest);
      if (i < 0 || i >= _manifest.chunkCount) return _reply(req, HttpStatus.notFound);
      final c = await _sender.chunks(only: [i]).first;
      req.response.headers
        ..set(TransferHeaders.chunkIndex, '${c.index}')
        ..set(TransferHeaders.chunkOffset, '${c.offset}')
        ..set(TransferHeaders.chunkSha256, c.sha256)
        ..contentType = ContentType.binary;
      req.response.contentLength = c.bytes.length;
      req.response.add(c.bytes);
      await req.response.close();
      if (_served.add(i)) {
        _servedBytes += c.bytes.length;
        _progress?.call(_servedBytes, _manifest.totalBytes);
      }
      return;
    }
    if (req.method == 'POST' && path == '/done') {
      final body = await utf8.decoder.bind(req).join();
      var ok = true;
      try {
        final j = jsonDecode(body);
        if (j is Map && j['ok'] == false) ok = false;
      } on FormatException {
        // An empty body means success.
      }
      await _reply(req, HttpStatus.noContent);
      await _finish(ok ? ServerOutcome.done : ServerOutcome.receiverFailed);
      return;
    }
    return _reply(req, HttpStatus.notFound);
  }

  Future<void> _finish(ServerOutcome o) async {
    if (_stopped) return;
    _stopped = true;
    _idle?.cancel();
    if (!_outcome.isCompleted) _outcome.complete(o);
    try {
      await _server.close().timeout(const Duration(seconds: 2));
    } on TimeoutException {
      // Keep-alive connections of the receiver: drop them.
    }
    unawaited(_server.close(force: true));
  }

  /// Stops serving (idempotent).
  Future<void> stop() => _finish(ServerOutcome.stopped);
}
