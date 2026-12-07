import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/integration/ecosystem/player_updates.dart';
import 'package:oxwald_proto/oxwald_proto.dart';

void main() {
  test('verified updates must match the Player package channel, digest and monotonic build', () async {
    final algorithm = Ed25519();
    final key = await algorithm.newKeyPair();
    final digest = sha256.convert(utf8.encode('artifact'));
    final signature = await algorithm.sign(digest.bytes, keyPair: key);
    final publicKey = base64Encode((await key.extractPublicKey()).bytes);
    final release = AppRelease(
      appId: 'oxwald.player',
      platform: DevicePlatform.DEVICE_PLATFORM_ANDROID,
      version: '1.2.3',
      buildNumber: Int64(80),
      downloadUrl: 'https://github.com/DesCaldnd/OxwaldPlayer/releases/download/v1.2.3/OxwaldPlayer-android.apk',
      signatureEd25519: signature.bytes,
      sha256: digest.toString(),
    );
    expect(await verifyPlayerRelease(release, installedBuild: 79, publicKey: publicKey), isTrue);
    expect(await verifyPlayerRelease(release, installedBuild: 80, publicKey: publicKey), isFalse);
    final untrustedSource = release.deepCopy()..downloadUrl = 'https://example.test/OxwaldPlayer-android.apk';
    expect(await verifyPlayerRelease(untrustedSource, installedBuild: 79, publicKey: publicKey), isFalse);
    final badHash = release.deepCopy()..sha256 = sha256.convert(utf8.encode('different artifact')).toString();
    expect(await verifyPlayerRelease(badHash, installedBuild: 79, publicKey: publicKey), isFalse);
    final package = release.deepCopy()..appId = 'oxwald.ibook';
    expect(await verifyPlayerRelease(package, installedBuild: 79, publicKey: publicKey), isFalse);
  });
}
