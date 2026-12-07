// SPDX-License-Identifier: Apache-2.0
// Adapted for Player from the OxwaldIBook OxwaldPass integration.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

const _readerChannel = MethodChannel('com.oxwald.player/passkey');

enum PlayerCredentialIssue {
  cancelled,
  unavailable,
  notConfigured,
  invalidRequest,
  emptyAssertion,
  invalidUserHandle,
  credentialMismatch,
  notAuthenticated,
  timedOut,
  syncUnavailable,
  domData,
  domNotAllowed,
  domInvalidState,
  domUnknown,
  providerFailure,
}

final class PlayerCredentialException implements Exception {
  const PlayerCredentialException(this.issue);

  final PlayerCredentialIssue issue;
}

class PlayerCredentials {
  PlayerCredentials({required String relyingPartyId, MethodChannel channel = _readerChannel})
    : _relyingPartyId = relyingPartyId,
      _channel = channel;

  final String _relyingPartyId;
  final MethodChannel _channel;
  static final _base64Url = RegExp(r'^[A-Za-z0-9_-]+={0,2}$');

  bool get supported => Platform.isAndroid;

  Future<Map<String, dynamic>> assertion(Map<String, dynamic> publicKey, {required bool immediatelyAvailable}) async {
    final challenge = publicKey['challenge'];
    if (_relyingPartyId.isEmpty ||
        publicKey['rpId'] != _relyingPartyId ||
        publicKey['userVerification'] != 'required' ||
        challenge is! String ||
        challenge.length > 4096 ||
        !_base64Url.hasMatch(challenge)) {
      throw const PlayerCredentialException(PlayerCredentialIssue.invalidRequest);
    }
    final String? encoded;
    try {
      base64Url.decode(base64Url.normalize(challenge));
      encoded = await _channel.invokeMethod<String>('authenticatePasskey', {
        'options': jsonEncode(publicKey),
        'immediate': immediatelyAvailable,
      });
    } on PlatformException catch (error) {
      throw PlayerCredentialException(switch (error.code) {
        'cancelled' => PlayerCredentialIssue.cancelled,
        'unavailable' => PlayerCredentialIssue.unavailable,
        'dom_security' => PlayerCredentialIssue.notConfigured,
        'invalid_request' => PlayerCredentialIssue.invalidRequest,
        'empty_assertion' => PlayerCredentialIssue.emptyAssertion,
        'not_authenticated' => PlayerCredentialIssue.notAuthenticated,
        'dom_timeout' => PlayerCredentialIssue.timedOut,
        'sync_unavailable' => PlayerCredentialIssue.syncUnavailable,
        'dom_data' => PlayerCredentialIssue.domData,
        'dom_not_allowed' => PlayerCredentialIssue.domNotAllowed,
        'dom_invalid_state' => PlayerCredentialIssue.domInvalidState,
        'dom_unknown' => PlayerCredentialIssue.domUnknown,
        _ => PlayerCredentialIssue.providerFailure,
      });
    } on MissingPluginException {
      throw const PlayerCredentialException(PlayerCredentialIssue.unavailable);
    } on FormatException {
      throw const PlayerCredentialException(PlayerCredentialIssue.invalidRequest);
    }
    try {
      final result = encoded == null ? null : jsonDecode(encoded);
      if (result is! Map<String, dynamic> ||
          result['type'] != 'public-key' ||
          !_present(result['id']) ||
          !_present(result['rawId'])) {
        throw const PlayerCredentialException(PlayerCredentialIssue.emptyAssertion);
      }
      final response = result['response'];
      if (response is! Map<String, dynamic> ||
          !_present(response['clientDataJSON']) ||
          !_present(response['authenticatorData']) ||
          !_present(response['signature'])) {
        throw const PlayerCredentialException(PlayerCredentialIssue.emptyAssertion);
      }
      final handle = response['userHandle'];
      if (handle == null || handle == '') response.remove('userHandle');
      return result;
    } on FormatException {
      throw const PlayerCredentialException(PlayerCredentialIssue.emptyAssertion);
    }
  }

  static bool _present(Object? field) => field is String && field.isNotEmpty;

  Future<void> cancel() async {
    try {
      await _channel.invokeMethod<void>('cancelPasskey');
    } on MissingPluginException {
      // The associated Android activity may already have closed.
    }
  }
}
