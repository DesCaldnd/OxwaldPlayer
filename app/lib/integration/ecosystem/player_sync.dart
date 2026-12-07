import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:grpc/grpc.dart';
import 'package:oxwald_auth/oxwald_auth.dart' show SecureStorage;
import 'package:oxwald_vault/oxwald_vault.dart';

import 'pass_account.dart';
import 'player_identity.dart';
import 'sync_data.dart';

typedef PlayerSyncBlob = ({Map<String, dynamic> data, int version});

abstract interface class PlayerSyncVault {
  Future<bool> exists();
  Future<PlayerSyncBlob?> read();
  Future<void> write(PlayerSyncData data, int version);
}

/// The transmission and database commits are separate. On a conflict, fetch and merge
/// again, preserving records for files that are still absent on this device.
class PlayerSyncEngine {
  const PlayerSyncEngine(this.store);

  final PlayerSyncStore store;

  Future<bool> synchronize(PlayerSyncVault vault, {bool Function()? active}) async {
    final isActive = active ?? () => true;
    for (var attempt = 0; attempt < 4; attempt++) {
      final remote = await vault.read();
      if (!isActive()) return false;
      final before = remote == null ? const PlayerSyncData() : PlayerSyncData.fromJson(remote.data);
      final local = await store.read();
      if (!isActive()) return false;
      final merged = local.merge(before);
      try {
        if (remote == null || jsonEncode(merged.toJson()) != jsonEncode(before.toJson())) {
          await vault.write(merged, remote?.version ?? 0);
        }
      } on VaultVersionConflictException {
        if (attempt == 3) rethrow;
        continue;
      }
      return isActive() ? store.apply(merged) : false;
    }
    throw StateError('Vault conflict retry exhausted');
  }
}

class _SdkSyncVault implements PlayerSyncVault {
  _SdkSyncVault(String recoveryKey, ClientChannel channel, CallOptions options)
    : _client = OxwaldVaultClient(
        appId: playerAppId,
        masterKey: _parseRecoveryKey(recoveryKey),
        kdfSalt: VaultKeyManager().generateSalt(),
        transport: GrpcVaultTransport(VaultServiceClient(channel), callOptionsProvider: () => options),
      );

  static const _slot = 'player-listening-v1';
  final OxwaldVaultClient _client;

  @override
  Future<bool> exists() async => await _client.getMeta(_slot) != null;

  @override
  Future<PlayerSyncBlob?> read() async {
    try {
      final result = await _client.getJson(_slot);
      return (data: result.data, version: result.version);
    } on VaultNotFoundException {
      return null;
    }
  }

  @override
  Future<void> write(PlayerSyncData data, int version) async {
    await _client.putJson(_slot, data.toJson(), expectedVersion: version);
  }
}

enum PlayerSyncState { idle, running, synced, waitingForFiles, keyRequired, failed }

/// Pulls on sign-in, reconnect and completed media scans. Also snapshots periodically while
/// the app is open. The key stays in secure storage. New devices use the user's recovery key.
class PlayerSyncController extends ChangeNotifier {
  PlayerSyncController({
    required this.account,
    required this.engine,
    SecureStorage storage = const PlayerSecureStorage(),
  }) : _storage = storage {
    account.addListener(_authenticationChanged);
  }

  final PlayerAccount account;
  final PlayerSyncEngine engine;
  final SecureStorage _storage;
  Future<void>? _pending;
  Timer? _timer;
  String? _identity;
  String? _recoveryKey;
  bool _online = false;
  bool _disposed = false;
  PlayerSyncState _state = PlayerSyncState.idle;

  PlayerSyncState get state => _state;
  String? get recoveryKey => _recoveryKey;

  void setForeground(bool foreground) {
    _timer?.cancel();
    _timer = null;
    if (!foreground || _disposed) return;
    _timer = Timer.periodic(const Duration(minutes: 15), (_) => unawaited(synchronize()));
    unawaited(synchronize());
  }

  void _authenticationChanged() {
    final identity = account.userId;
    if (_identity != identity) {
      _identity = identity;
      _recoveryKey = null;
      _set(PlayerSyncState.idle);
    }
    final online = account.isOnline;
    final connected = online && !_online;
    _online = online;
    if (connected) unawaited(synchronize());
  }

  Future<void> synchronize({String? key, bool force = false}) async {
    final pending = _pending;
    if (pending != null) {
      if (key == null && !force) return pending;
      await pending;
    }
    final userId = account.userId;
    if (userId == null || !account.isOnline || _disposed) return;
    final operation = _run(userId, key: key);
    _pending = operation;
    try {
      await operation;
    } finally {
      if (identical(_pending, operation)) _pending = null;
    }
  }

  Future<void> _run(String userId, {String? key}) async {
    bool active() => !_disposed && account.userId == userId && account.isOnline;
    _set(PlayerSyncState.running);
    final keyName = 'player.vault.v1.${sha256.convert(utf8.encode('${account.issuer}|$userId'))}';
    try {
      final options = await account.authenticatedOptions();
      if (!active()) return;
      final saved = await _storage.read(keyName);
      final supplied = key?.trim();
      var secret = supplied ?? saved;
      if (secret == null) {
        final candidate = await VaultKeyManager().generateMasterKey().extractBytes();
        final newKey = base64UrlEncode(candidate).replaceAll('=', '');
        final emptyVault = _SdkSyncVault(newKey, account.channel, options);
        if (await emptyVault.exists()) {
          if (active()) _set(PlayerSyncState.keyRequired);
          return;
        }
        if (!active()) return;
        // Persist the key first so a crash after a successful upload cannot orphan the data.
        await _storage.write(keyName, newKey);
        secret = newKey;
      }
      final vault = _SdkSyncVault(secret, account.channel, options);
      if (supplied != null) {
        if (await vault.read() == null) throw const FormatException('No existing encrypted Player data');
        if (!active()) return;
        await _storage.write(keyName, supplied);
      }
      if (!active()) return;
      final waiting = await engine.synchronize(vault, active: active);
      if (!active()) return;
      _recoveryKey = secret;
      _set(waiting ? PlayerSyncState.waitingForFiles : PlayerSyncState.synced);
    } on VaultDecryptionException {
      if (active()) _set(PlayerSyncState.keyRequired);
    } on FormatException {
      if (active()) _set(key == null ? PlayerSyncState.failed : PlayerSyncState.keyRequired);
    } on Exception {
      if (active()) _set(PlayerSyncState.failed);
    }
  }

  void _set(PlayerSyncState state) {
    if (_disposed) return;
    _state = state;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    account.removeListener(_authenticationChanged);
    _timer?.cancel();
    super.dispose();
  }
}

SecretKey _parseRecoveryKey(String encoded) {
  if (!RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(encoded)) throw const FormatException('Invalid Player recovery key');
  final bytes = base64Url.decode('$encoded=');
  if (base64UrlEncode(bytes).replaceAll('=', '') != encoded) throw const FormatException('Invalid Player recovery key');
  return SecretKey(bytes);
}
