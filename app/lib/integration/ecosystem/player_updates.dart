import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';
import 'package:oxwald_proto/oxwald_proto.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../../features/updates/update_checker.dart';
import 'pass_account.dart';
import 'player_identity.dart';

const _updateChannel = MethodChannel('com.oxwald.player/update');
const _releaseKey = String.fromEnvironment('OXWALD_PLAYER_RELEASE_ED25519');
const _signer = String.fromEnvironment('OXWALD_PLAYER_APK_CERT_SHA256');
const _maxBytes = 256 * 1024 * 1024;
const _transferTimeout = Duration(seconds: 30);
const _android = DevicePlatform.DEVICE_PLATFORM_ANDROID;
final _hexDigest = RegExp(r'^[0-9a-f]{64}$');
final _revision = RegExp(r'^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$');

class PlayerUpdates {
  PlayerUpdates(this.account, this.kv) : _service = AppsServiceClient(account.channel);

  final PlayerAccount account;
  final UpdateKvPort kv;
  final AppsServiceClient _service;
  AppRelease? _available;
  bool _installing = false;

  Future<UpdateCheckResult> check({bool force = false}) async {
    if (!Platform.isAndroid || !account.isOnline || !_hexDigest.hasMatch(_signer) || _releaseKey.isEmpty) {
      return const UpdateCheckResult(UpdateCheckStatus.noInfo);
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!force) {
      final disabled = await kv.read(UpdateChecker.disabledKey) == '1';
      final last = int.tryParse(await kv.read('updates.pass.lastCheckMs') ?? '');
      if (disabled || (last != null && now - last < const Duration(hours: 24).inMilliseconds)) {
        final cached = _available;
        return cached == null ? const UpdateCheckResult(UpdateCheckStatus.skipped) : _result(cached);
      }
    }
    try {
      final package = await PackageInfo.fromPlatform();
      final build = int.parse(package.buildNumber);
      final response = await _service.checkUpdates(
        CheckUpdatesRequest(
          installed: [InstalledAppVersion(appId: playerAppId, platform: _android, currentBuildNumber: Int64(build))],
        ),
        options: await account.authenticatedOptions(),
      );
      await kv.write('updates.pass.lastCheckMs', '$now');
      final releases = [...response.availableUpdates]..sort((a, b) => b.buildNumber.compareTo(a.buildNumber));
      final currentVersion = SemVer.tryParse(package.version);
      for (final release in releases) {
        final version = SemVer.tryParse(release.version);
        if (version != null &&
            (currentVersion == null || version.compareTo(currentVersion) > 0) &&
            await verifyPlayerRelease(release, installedBuild: build, publicKey: _releaseKey)) {
          _available = release;
          return _result(release);
        }
      }
      _available = null;
      return UpdateCheckResult(releases.isEmpty ? UpdateCheckStatus.upToDate : UpdateCheckStatus.noInfo);
    } on Exception {
      return const UpdateCheckResult(UpdateCheckStatus.noInfo);
    }
  }

  UpdateCheckResult _result(AppRelease release) => UpdateCheckResult(
    UpdateCheckStatus.available,
    UpdateInfo(version: release.version, notes: release.changelog, apkUrl: Uri.parse(release.downloadUrl), size: 0),
  );

  Future<bool> install(Uri url) async {
    final release = _available;
    if (_installing || release == null || url.toString() != release.downloadUrl || !account.isAuthenticated) {
      return false;
    }
    _installing = true;
    try {
      final package = await PackageInfo.fromPlatform();
      if (!await verifyPlayerRelease(release, installedBuild: int.parse(package.buildNumber), publicKey: _releaseKey)) {
        return false;
      }
      final cache = await getTemporaryDirectory();
      final dir = Directory('${cache.path}/player-update');
      await dir.create(recursive: true);
      final target = File('${dir.path}/$playerApkName');
      if (!await _verifiedFile(target, release.sha256)) {
        final work = await cache.createTemp('player-update-');
        try {
          final partial = File('${work.path}/$playerApkName');
          await _download(url, partial);
          if (!await _verifiedFile(partial, release.sha256)) return false;
          await partial.rename(target.path);
        } finally {
          await work.delete(recursive: true);
        }
      }
      return await _updateChannel.invokeMethod<bool>('install', {
            'build': release.buildNumber.toInt(),
            'version': release.version,
            'signer': _signer,
          }) ??
          false;
    } on Exception {
      return false;
    } finally {
      _installing = false;
    }
  }
}

/// The release metadata and signature must both match the Player publication contract.
Future<bool> verifyPlayerRelease(AppRelease release, {required int installedBuild, required String publicKey}) async {
  if (release.appId != playerAppId ||
      release.platform != _android ||
      release.buildNumber <= Int64(installedBuild) ||
      release.buildNumber > Int64(2100000000) ||
      !_revision.hasMatch(release.version) ||
      !_hexDigest.hasMatch(release.sha256) ||
      release.signatureEd25519.length != 64 ||
      release.downloadUrl !=
          'https://github.com/DesCaldnd/OxwaldPlayer/releases/download/v${release.version}/$playerApkName') {
    return false;
  }
  final List<int> key;
  try {
    key = base64Decode(publicKey);
  } on FormatException {
    return false;
  }
  if (key.length != 32 || base64Encode(key) != publicKey) return false;
  final digest = List.generate(32, (index) => int.parse(release.sha256.substring(index * 2, index * 2 + 2), radix: 16));
  return Ed25519().verify(
    digest,
    signature: Signature(release.signatureEd25519, publicKey: SimplePublicKey(key, type: KeyPairType.ed25519)),
  );
}

Future<bool> _verifiedFile(File file, String hash) async {
  if (!await file.exists() || await file.length() > _maxBytes) return false;
  return (await sha256.bind(file.openRead()).first).toString() == hash;
}

Future<void> _download(Uri source, File target) async {
  final client = HttpClient()..connectionTimeout = _transferTimeout;
  HttpClientResponse? response;
  var uri = source;
  try {
    for (var hop = 0; hop < 4; hop++) {
      if (uri.scheme != 'https' ||
          uri.port != 443 ||
          uri.userInfo.isNotEmpty ||
          !const {
            'github.com',
            'objects.githubusercontent.com',
            'release-assets.githubusercontent.com',
          }.contains(uri.host)) {
        throw const FormatException('Untrusted APK download host');
      }
      final request = await client.getUrl(uri).timeout(_transferTimeout);
      request.followRedirects = false;
      response = await request.close().timeout(_transferTimeout);
      final redirect = response.headers.value(HttpHeaders.locationHeader);
      if (response.statusCode == 200) break;
      if (!response.isRedirect || redirect == null) throw const HttpException('APK unavailable');
      await response.drain<void>().timeout(_transferTimeout);
      uri = uri.resolve(redirect);
    }
    if (response == null || response.statusCode != 200 || response.contentLength > _maxBytes) {
      throw const HttpException('Invalid APK download');
    }
    final out = target.openWrite();
    var length = 0;
    try {
      await out.addStream(
        response.timeout(_transferTimeout).map((chunk) {
          length += chunk.length;
          if (length > _maxBytes) throw const HttpException('APK exceeds download limit');
          return chunk;
        }),
      );
    } finally {
      await out.close();
    }
  } finally {
    client.close(force: true);
  }
}
