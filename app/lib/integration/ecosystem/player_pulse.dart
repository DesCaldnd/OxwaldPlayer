import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:grpc/grpc.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_pulse/oxwald_pulse.dart';
import 'package:path_provider/path_provider.dart';

import 'pass_account.dart';
import 'player_identity.dart';

class PlayerPulse {
  PlayerPulse(this.account, this.db, Stream<PlayEvent> plays) {
    _plays = plays.listen((event) => unawaited(record(event)));
    account.addListener(_identityChanged);
  }

  final PlayerAccount account;
  final OxwaldDatabase db;
  late final StreamSubscription<PlayEvent> _plays;
  Future<OxwaldPulseClient>? _client;
  (String, String)? _session;
  bool _closed = false;
  bool _wasOnline = false;

  void _identityChanged() {
    final userId = account.userId;
    final deviceId = account.deviceId;
    final session = userId == null || deviceId == null ? null : (userId, deviceId);
    if (_session != session) {
      final previous = _client;
      _session = session;
      _client = null;
      if (previous != null) unawaited(_disposeClient(previous));
    }
    final reconnect = account.isOnline && !_wasOnline;
    _wasOnline = account.isOnline;
    if (session != null && reconnect) unawaited(_flush(session));
  }

  Future<void> _flush((String, String) session) async {
    final pending = _client ??= _open(session.$1, session.$2);
    try {
      final client = await pending;
      if (!_closed && _session == session) await client.flush();
    } on Exception {
      if (identical(_client, pending)) _client = null;
    } on StateError {
      // Account changed while the upload was queued.
    }
  }

  Future<void> record(PlayEvent event) async {
    final session = _session;
    if (session == null || _closed || event.playedMs <= 0) return;
    try {
      final client = await (_client ??= _open(session.$1, session.$2));
      if (_session != session || _closed) return;
      final track = await db.tracksDao.byId(event.trackId);
      if (_session != session || _closed) return;
      final book = event.source == PlaySource.book || track?.kind == TrackKind.book;
      final timestamp = DateTime.fromMillisecondsSinceEpoch(event.endedAt, isUtc: true);
      await client.record(
        metricKey: 'player.listen_sec',
        kind: MetricKind.METRIC_KIND_DURATION_SEC,
        numValue: event.playedMs / Duration.millisecondsPerSecond,
        tags: {'type': book ? 'audiobook' : 'music'},
        occurredAt: timestamp,
      );
      if (event.counted && !book) {
        await client.record(
          metricKey: 'player.tracks_played',
          kind: MetricKind.METRIC_KIND_COUNT,
          numValue: 1,
          occurredAt: timestamp,
        );
        final artist = track?.artist.trim() ?? '';
        if (artist.isNotEmpty) {
          await client.record(
            metricKey: 'player.top_artist',
            kind: MetricKind.METRIC_KIND_LABEL,
            strValue: String.fromCharCodes(artist.runes.take(256)),
            occurredAt: timestamp,
          );
        }
      }
    } on Exception {
      // An unavailable or full telemetry queue cannot interrupt playback.
    } on StateError {
      // An in-flight enqueue may overlap account sign-out.
    }
  }

  Future<OxwaldPulseClient> _open(String userId, String deviceId) async {
    final root = await getApplicationSupportDirectory();
    final group = sha256.convert(utf8.encode('${account.issuer}|$userId|$deviceId'));
    final directory = await Directory('${root.path}/pulse/$group').create(recursive: true);
    return OxwaldPulseClient(
      appId: playerAppId,
      deviceId: deviceId,
      queueStore: FilePulseQueueStore(File('${directory.path}/events.jsonl')),
      policy: FlushPolicy(isNetworkAvailable: () => account.isOnline && _session == (userId, deviceId)),
      transport: _PlayerPulseTransport(PulseIngestServiceClient(account.channel), () async {
        final options = await account.authenticatedOptions();
        if (_session != (userId, deviceId)) throw StateError('Pulse session ended');
        return options;
      }),
    );
  }

  Future<void> _disposeClient(Future<OxwaldPulseClient> client) async {
    try {
      await (await client).dispose();
    } on Exception {
      // A client that could not open has no queued data to close.
    }
  }

  void dispose() {
    _closed = true;
    account.removeListener(_identityChanged);
    unawaited(_plays.cancel());
    final client = _client;
    if (client != null) unawaited(_disposeClient(client));
  }
}

class _PlayerPulseTransport implements PulseTransport {
  const _PlayerPulseTransport(this.client, this.authorize);

  final PulseIngestServiceClient client;
  final Future<CallOptions> Function() authorize;

  @override
  Future<IngestBatchResponse> ingestBatch(List<PulseEvent> events) async =>
      client.ingestBatch(IngestBatchRequest(events: events), options: await authorize());
}
