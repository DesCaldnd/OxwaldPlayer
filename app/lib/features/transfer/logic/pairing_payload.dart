import 'dart:convert';
import 'dart:math';

/// Current QR payload version.
const pairingVersion = 1;

/// What the QR code carries: where the sender listens and how to authenticate it.
class PairingPayload {
  const PairingPayload({required this.ips, required this.port, required this.token, required this.certSha256});

  /// Decodes a scanned string; throws [FormatException] for anything that is not a valid payload.
  factory PairingPayload.decode(String text) {
    final Object? j;
    try {
      j = jsonDecode(text);
    } on FormatException {
      throw const FormatException('not JSON');
    }
    if (j is! Map) throw const FormatException('not an object');
    if (j['v'] != pairingVersion) throw FormatException('unsupported version ${j['v']}');
    final ips = j['ip'];
    final port = j['port'];
    final token = j['token'];
    final cert = j['certSha256'];
    if (ips is! List || ips.isEmpty || ips.any((e) => e is! String || !_isIpv4(e))) {
      throw const FormatException('bad ip list');
    }
    if (port is! int || port < 1 || port > 65535) throw const FormatException('bad port');
    if (token is! String || !_hex.hasMatch(token) || token.length != 32) throw const FormatException('bad token');
    if (cert is! String || !_hex.hasMatch(cert) || cert.length != 64) throw const FormatException('bad fingerprint');
    return PairingPayload(
      ips: List.unmodifiable(ips.cast<String>()),
      port: port,
      token: token.toLowerCase(),
      certSha256: cert.toLowerCase(),
    );
  }

  final List<String> ips;
  final int port;

  /// One-time 128-bit token, 32 hex chars.
  final String token;

  /// Hex SHA-256 of the sender certificate (DER): the receiver trusts only this certificate.
  final String certSha256;

  String encode() =>
      jsonEncode({'v': pairingVersion, 'ip': ips, 'port': port, 'token': token, 'certSha256': certSha256});

  static final _hex = RegExp(r'^[0-9a-fA-F]+$');

  static bool _isIpv4(String s) {
    final p = s.split('.');
    return p.length == 4 && p.every((x) => RegExp(r'^\d{1,3}$').hasMatch(x) && int.parse(x) <= 255);
  }
}

/// 128 random bits as 32 hex chars.
String newToken([Random? random]) {
  final r = random ?? Random.secure();
  return List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
}
