import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oxwald_app/integration/ecosystem/pass_account.dart';
import 'package:oxwald_app/integration/ecosystem/pass_auth.dart';
import 'package:oxwald_app/integration/ecosystem/pass_credentials.dart';
import 'package:oxwald_auth/oxwald_auth.dart'
    show AndroidSsoBridge, AndroidSsoRequest, AndroidSsoResult, AuthPrincipal, DeviceKeyManager, InMemorySecureStorage;
import 'package:oxwald_proto/oxwald_proto.dart';

void main() {
  final issuer = Uri.parse('https://pass.example.test/pass');
  final now = DateTime.now().toUtc();

  test('restores a cached signed passport offline, only for the approved user and device', () async {
    final algorithm = Ed25519();
    final key = await algorithm.newKeyPair();
    final store = InMemorySecureStorage();
    final auth = PlayerPassAuth(
      issuer: issuer,
      channel: ClientChannel(issuer.host),
      storage: store,
      clock: () => now,
      client: MockClient((request) async {
        if (request.url.path == '/pass/token') throw http.ClientException('offline');
        expect(request.url.path, '/pass/.well-known/jwks.json');
        final pub = await key.extractPublicKey();
        return http.Response(
          jsonEncode({
            'keys': [
              {'kid': 'valid-kid', 'kty': 'OKP', 'crv': 'Ed25519', 'x': base64UrlEncode(pub.bytes)},
            ],
          }),
          200,
        );
      }),
    );
    final signed = OfflinePassport(
      userId: 'approved-account',
      deviceId: 'bound-device',
      email: 'approved@example.test',
      appTier: AppTier.APP_TIER_ECOSYSTEM,
      issuedAt: Timestamp.fromDateTime(now.subtract(const Duration(days: 1))),
      expiresAt: Timestamp.fromDateTime(now.add(const Duration(days: 29))),
    ).writeToBuffer();
    final signature = await algorithm.sign(signed, keyPair: key);
    final envelope = OfflinePassport(
      payload: signed,
      serverSignatureEd25519: signature.bytes,
      signingKeyId: 'valid-kid',
    );
    Future<String?> verify(String user, String device, {bool online = false, OfflinePassport? passport}) async =>
        (await auth.verifyPassport(passport ?? envelope, userId: user, deviceId: device, online: online))?.email;

    expect(await verify('approved-account', 'bound-device', online: true), 'approved@example.test');
    expect(await verify('approved-account', 'bound-device'), 'approved@example.test');
    expect(await verify('another-account', 'bound-device'), isNull);
    expect(await verify('approved-account', 'another-device'), isNull);
    final forged = envelope.deepCopy()..serverSignatureEd25519 = List<int>.filled(64, 0);
    expect(await verify('approved-account', 'bound-device', passport: forged), isNull);

    final name = 'player.pass.session.$issuer';
    await store.write(
      name,
      jsonEncode({
        'user': 'approved-account',
        'device': 'bound-device',
        'access': 'existing',
        'refresh': 'existing',
        'expires': now.toIso8601String(),
        'passport': base64Encode(envelope.writeToBuffer()),
      }),
    );
    // The failed token refresh must retain the trusted offline principal.
    final offline = PlayerAccount(auth: auth, storage: store);
    addTearDown(offline.dispose);
    await offline.restore();
    expect(offline.isAuthenticated, isTrue);
    expect(offline.userId, 'approved-account');
    expect(offline.isOnline, isFalse);
  });

  test('native login binds both device keys before releasing the account gate', () async {
    final storage = InMemorySecureStorage();
    final auth = _PassLogin(issuer, storage, 'approved-account');
    final account = PlayerAccount(auth: auth, storage: storage);
    addTearDown(account.dispose);
    await account.restore();
    expect(account.isAuthenticated, isFalse);
    await account.signInWithPassword('person@example.test', 'password');
    expect(account.isAuthenticated, isTrue);
    expect(account.deviceId, 'bound-device');
    expect(auth.bound, isTrue);
    expect((await account.authenticatedOptions()).metadata['authorization'], 'Bearer device-access');
    await account.signOut();
    expect(account.isAuthenticated, isFalse);
  });

  test('a trusted broker that returns no result falls back to device approval', () async {
    final storage = InMemorySecureStorage();
    final auth = _PassLogin(issuer, storage, 'approved-account');
    final broker = _UncompletedBroker();
    final account = PlayerAccount(auth: auth, storage: storage, bridge: broker);
    addTearDown(account.dispose);
    await account.restore();
    String? displayedCode;
    account.addListener(() => displayedCode = account.grant?.userCode ?? displayedCode);

    await account.signIn();

    expect(broker.request?.clientId, 'oxwald.player');
    expect(displayedCode, '9999');
    expect(account.isAuthenticated, isTrue);
    expect(account.error, isNull);
  });

  group('native passkey login', () {
    late _PassLogin auth;
    late _PasskeyPrompt prompt;
    late PlayerAccount account;

    setUp(() async {
      final storage = InMemorySecureStorage();
      auth = _PassLogin(issuer, storage, 'approved-account');
      prompt = _PasskeyPrompt(issuer.host);
      account = PlayerAccount(auth: auth, storage: storage, credentials: prompt);
      addTearDown(account.dispose);
      await account.restore();
    });

    test('a scoped credential can omit the account handle', () async {
      auth.allowedCredentials = [
        {'type': 'public-key', 'id': 'AQ=='},
      ];
      prompt.rawId = 'AQ';

      await account.signInWithPasskey(identifier: ' person@example.test ');

      expect(auth.passkeyIdentifier, 'person@example.test');
      expect(auth.submittedAssertion?['rawId'], 'AQ');
      expect(account.isAuthenticated, isTrue);
      expect(account.error, isNull);
    });

    test('a scoped challenge rejects a credential it did not offer', () async {
      auth.allowedCredentials = [
        {'type': 'public-key', 'id': 'AQ'},
      ];
      prompt.rawId = 'Ag';

      await account.signInWithPasskey(identifier: 'person@example.test');

      expect(auth.submittedAssertion, isNull);
      expect(account.isAuthenticated, isFalse);
      expect(account.error, contains('не подходит'));
    });

    test('a discoverable credential can select an account without a login or allowlist', () async {
      prompt.userHandle = base64UrlEncode(List<int>.filled(16, 1)).replaceAll('=', '');

      await account.signInWithPasskey(identifier: ' ');

      expect(auth.passkeyIdentifier, isNull);
      expect(auth.submittedAssertion?['response'], {'userHandle': prompt.userHandle});
      expect(account.isAuthenticated, isTrue);
      expect(account.error, isNull);
    });

    test('a discoverable credential must return an account handle', () async {
      await account.signInWithPasskey(identifier: '');

      expect(auth.submittedAssertion, isNull);
      expect(account.isAuthenticated, isFalse);
      expect(account.error, contains('идентификатор аккаунта'));
    });
  });

  test('another account cannot access or upload the current device library', () async {
    final storage = InMemorySecureStorage();
    await storage.write('player.pass.session.$issuer.library_owner', 'library-owner');
    final auth = _PassLogin(issuer, storage, 'someone-else');
    final account = PlayerAccount(auth: auth, storage: storage);
    addTearDown(account.dispose);
    await account.restore();
    await account.signInWithPassword('other@example.test', 'password');
    expect(account.isAuthenticated, isFalse);
    expect(auth.bound, isFalse);
    expect(auth.revoked, 'initial-refresh');
    expect(await storage.read('player.pass.session.$issuer'), isNull);
  });

  test('device login cannot send an approval link to an unexpected origin', () async {
    final auth = PlayerPassAuth(
      issuer: issuer,
      channel: ClientChannel(issuer.host),
      storage: InMemorySecureStorage(),
      client: MockClient(
        (request) async => http.Response(
          jsonEncode({
            'verification_uri_complete': 'https://other.example.test/pass/device?user_code=1234',
            'device_code': 'a-device-code',
            'user_code': '1234',
            'expires_in': 600,
            'interval': 5,
          }),
          200,
        ),
      ),
    );
    addTearDown(auth.close);
    addTearDown(auth.channel.shutdown);
    await expectLater(auth.authorizeDevice(), throwsA(isA<PassAuthFailure>()));
  });
}

class _PassLogin extends PlayerPassAuth {
  _PassLogin(Uri issuer, InMemorySecureStorage storage, this.user)
    : super(issuer: issuer, channel: ClientChannel(issuer.host), storage: storage);

  final String user;
  bool bound = false;
  String? revoked;
  List<Map<String, String>>? allowedCredentials;
  String? passkeyIdentifier;
  Map<String, dynamic>? submittedAssertion;

  @override
  Future<PlayerDeviceGrant> authorizeDevice() async => PlayerDeviceGrant(
    code: 'grant',
    userCode: '9999',
    url: endpoint('device'),
    expiresAt: DateTime.now().add(const Duration(minutes: 5)),
    interval: Duration.zero,
  );

  @override
  Future<void> approveDeviceWithPassword(
    PlayerDeviceGrant grant, {
    required String identifier,
    required String password,
    String? totp,
  }) async {
    expect(grant.code, 'grant');
  }

  @override
  Future<PlayerPasskeyChallenge> beginDevicePasskey(PlayerDeviceGrant grant, {String? identifier}) async {
    expect(grant.code, 'grant');
    passkeyIdentifier = identifier;
    return PlayerPasskeyChallenge('passkey-session', {
      if (allowedCredentials != null) 'allowCredentials': allowedCredentials,
    });
  }

  @override
  Future<void> approveDeviceWithPasskey(
    PlayerDeviceGrant grant,
    PlayerPasskeyChallenge challenge,
    Map<String, dynamic> assertion,
  ) async {
    expect(grant.code, 'grant');
    expect(challenge.sessionId, 'passkey-session');
    submittedAssertion = assertion;
  }

  @override
  Future<Map<String, dynamic>> poll(String code) async => {
    'access_token': 'initial-access',
    'refresh_token': 'initial-refresh',
    'expires_in': 900,
  };

  @override
  Future<AuthPrincipal> principal(String jwt, String deviceId, {required bool online}) async => AuthPrincipal(
    userId: user,
    deviceId: deviceId,
    appId: 'oxwald.player',
    appTier: AppTier.APP_TIER_ECOSYSTEM,
    email: '$user@example.test',
  );

  @override
  Future<String> getOrRegisterDevice(String token, String userId, List<int> publicKey, List<int> exchangeKey) async {
    expect(publicKey, hasLength(32));
    expect(exchangeKey, hasLength(32));
    return 'bound-device';
  }

  @override
  Future<Map<String, dynamic>> verifiedClaims(String jwt, {required bool online}) async => {
    'sub': user,
    'sid': 'signed-session',
    if (jwt == 'device-access') 'did': 'bound-device',
  };

  @override
  Future<void> bindDevice(String accessToken, String sessionId, String deviceId, DeviceKeyManager keys) async {
    expect(accessToken, 'initial-access');
    expect(sessionId, 'signed-session');
    expect(deviceId, 'bound-device');
    bound = true;
  }

  @override
  Future<Map<String, dynamic>> refresh(String refreshToken) async {
    expect(refreshToken, 'initial-refresh');
    expect(bound, isTrue);
    return {'access_token': 'device-access', 'refresh_token': 'device-refresh', 'expires_in': 900};
  }

  @override
  Future<OfflinePassport> issuePassport(String token, String deviceId) async => throw const PassAuthFailure('offline');

  @override
  Future<void> revoke(String refreshToken) async => revoked = refreshToken;
}

class _UncompletedBroker implements AndroidSsoBridge {
  AndroidSsoRequest? request;

  @override
  Future<bool> isPackageInstalled(String packageName) async => packageName == 'ru.oxwald.pass';

  @override
  Future<String?> getPackageSigningCertSha256(String packageName) async =>
      '66a3c263bc295c3194204e1917f9c8c25b22580fa791e97932d190f248cee87e';

  @override
  Future<AndroidSsoResult?> launchSsoIntent(AndroidSsoRequest request) async {
    this.request = request;
    return null;
  }
}

class _PasskeyPrompt extends PlayerCredentials {
  _PasskeyPrompt(String host) : super(relyingPartyId: host);

  String rawId = 'AQ';
  String? userHandle;

  @override
  bool get supported => true;

  @override
  Future<Map<String, dynamic>> assertion(Map<String, dynamic> publicKey, {required bool immediatelyAvailable}) async =>
      {
        'rawId': rawId,
        'response': {if (userHandle != null) 'userHandle': userHandle},
      };
}
