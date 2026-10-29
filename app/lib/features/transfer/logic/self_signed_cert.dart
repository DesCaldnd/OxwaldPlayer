import 'dart:io';
import 'dart:isolate';

import 'package:basic_utils/basic_utils.dart';
import 'package:oxwald_transfer/oxwald_transfer.dart' show sha256Hex;

/// A freshly generated self-signed certificate + key, kept in memory only.
class SelfSignedIdentity {
  const SelfSignedIdentity({required this.certPem, required this.keyPem, required this.sha256});

  final String certPem;
  final String keyPem;

  /// Hex SHA-256 of the DER certificate (the pin put into the QR code).
  final String sha256;

  /// TLS context for `HttpServer.bindSecure`.
  SecurityContext serverContext() => SecurityContext()
    ..useCertificateChainBytes(certPem.codeUnits)
    ..usePrivateKeyBytes(keyPem.codeUnits);
}

/// Generates an RSA-2048 identity synchronously (seconds on a phone: prefer [generateSelfSignedIdentity]).
SelfSignedIdentity generateSelfSignedIdentitySync({List<String> ips = const [], int keyBits = 2048}) {
  final pair = CryptoUtils.generateRSAKeyPair(keySize: keyBits);
  final priv = pair.privateKey as RSAPrivateKey;
  final pub = pair.publicKey as RSAPublicKey;
  final csr = X509Utils.generateRsaCsrPem({'CN': 'OxwaldPlayer', 'O': 'OxwaldPlayer'}, priv, pub);
  final cert = X509Utils.generateSelfSignedCertificate(priv, csr, 2, sans: ips.isEmpty ? null : ips);
  final der = CryptoUtils.getBytesFromPEMString(cert);
  return SelfSignedIdentity(certPem: cert, keyPem: CryptoUtils.encodeRSAPrivateKeyToPem(priv), sha256: sha256Hex(der));
}

/// Same, off the UI isolate.
Future<SelfSignedIdentity> generateSelfSignedIdentity({List<String> ips = const []}) =>
    Isolate.run(() => generateSelfSignedIdentitySync(ips: ips));
