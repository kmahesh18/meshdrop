import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:basic_utils/basic_utils.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:meshdrop/core/logging/app_logger.dart';
import 'package:meshdrop/core/security/secret_store.dart';
import 'package:meshdrop/shared/models/peer_models.dart';
import 'package:uuid/uuid.dart';

/// Generates, persists, and loads the local device's cryptographic identity
/// (UUID v4, ECDSA P-256 keypair, self-signed X.509 certificate, and SHA-256
/// DER fingerprint), and provides SAS derivation for mutual pairing.
class DeviceIdentityService {
  DeviceIdentityService({
    required this._secretStore,
    this._fallbackSecretStore,
  });

  static final _log = AppLogger.of('Identity');

  static const String _keyDeviceId = 'meshdrop_device_id';
  static const String _keyCertPem = 'meshdrop_cert_pem';
  static const String _keyPrivateKeyPem = 'meshdrop_private_key_pem';

  final SecretStore _secretStore;
  final SecretStore? _fallbackSecretStore;

  /// Loads an existing persistent identity or creates a new one on first run.
  Future<LocalDeviceIdentity> loadOrCreate({
    required String displayName,
    DevicePlatform? platform,
    DeviceType? deviceType,
  }) async {
    final existingId = await _readSecret(_keyDeviceId);
    final existingCert = await _readSecret(_keyCertPem);
    final existingKey = await _readSecret(_keyPrivateKeyPem);

    if (existingId != null &&
        existingId.isNotEmpty &&
        existingCert != null &&
        existingCert.isNotEmpty &&
        existingKey != null &&
        existingKey.isNotEmpty) {
      final fingerprint = computeCertPemFingerprint(existingCert);
      _log.info('Loaded persistent device identity ($existingId).');
      return LocalDeviceIdentity(
        deviceId: existingId,
        displayName: displayName,
        platform: platform ?? DevicePlatform.current,
        deviceType: deviceType ?? DeviceType.current,
        certPem: existingCert,
        privateKeyPem: existingKey,
        fingerprint: fingerprint,
      );
    }

    _log.info('Generating new ECDSA P-256 device identity and X.509 cert...');
    final deviceId = const Uuid().v4();
    final keyPair = CryptoUtils.generateEcKeyPair(curve: 'prime256v1');
    final privateKey = keyPair.privateKey as ECPrivateKey;
    final publicKey = keyPair.publicKey as ECPublicKey;

    final dn = <String, String>{'CN': 'meshdrop-$deviceId', 'O': 'MeshDrop'};

    final csrPem = X509Utils.generateEccCsrPem(dn, privateKey, publicKey);
    final certPem = X509Utils.generateSelfSignedCertificate(
      privateKey,
      csrPem,
      3650, // 10 years validity
      sans: const ['localhost', '127.0.0.1'],
    );
    final privateKeyPem = CryptoUtils.encodeEcPrivateKeyToPem(privateKey);
    final fingerprint = computeCertPemFingerprint(certPem);

    await _writeSecret(_keyDeviceId, deviceId);
    await _writeSecret(_keyCertPem, certPem);
    await _writeSecret(_keyPrivateKeyPem, privateKeyPem);

    _log.info('Created persistent device identity ($deviceId).');
    return LocalDeviceIdentity(
      deviceId: deviceId,
      displayName: displayName,
      platform: platform ?? DevicePlatform.current,
      deviceType: deviceType ?? DeviceType.current,
      certPem: certPem,
      privateKeyPem: privateKeyPem,
      fingerprint: fingerprint,
    );
  }

  /// Creates a `dart:io` [SecurityContext] for `HttpServer.bindSecure`.
  static SecurityContext buildServerSecurityContext(
    LocalDeviceIdentity identity,
  ) {
    final context = SecurityContext();
    context.useCertificateChainBytes(utf8.encode(identity.certPem));
    context.usePrivateKeyBytes(utf8.encode(identity.privateKeyPem));
    return context;
  }

  /// Computes lowercase 64-char hex SHA-256 digest of DER bytes.
  static String computeDerFingerprint(List<int> derBytes) {
    return crypto.sha256.convert(derBytes).toString().toLowerCase();
  }

  /// Computes lowercase 64-char hex SHA-256 digest from a PEM-encoded X.509 cert.
  static String computeCertPemFingerprint(String certPem) {
    final cleaned = certPem
        .split('\n')
        .where((line) => !line.trim().startsWith('-----'))
        .map((line) => line.trim())
        .join();
    final der = base64Decode(cleaned);
    return computeDerFingerprint(der);
  }

  /// Generates a cryptographically secure random hex nonce.
  static String generateNonce({int bytes = 16}) {
    final rng = Random.secure();
    final raw = Uint8List.fromList(
      List<int>.generate(bytes, (_) => rng.nextInt(256)),
    );
    return raw.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  /// Computes the deterministic 6-digit Short Authentication String (SAS)
  /// bound to both peers' TLS certificate fingerprints and exchanged nonces.
  static String computeSasCode({
    required String fingerprintA,
    required String fingerprintB,
    required String clientNonce,
    required String serverNonce,
  }) {
    final sorted = <String>[
      fingerprintA.toLowerCase(),
      fingerprintB.toLowerCase(),
    ]..sort();
    final material =
        'meshdrop-pair-v1|${sorted[0]}|${sorted[1]}|$clientNonce|$serverNonce';
    final digest = crypto.sha256.convert(utf8.encode(material)).bytes;
    final codeInt =
        ((digest[0] << 24) | (digest[1] << 16) | (digest[2] << 8) | digest[3]) &
        0x7FFFFFFF;
    return (codeInt % 1000000).toString().padLeft(6, '0');
  }

  /// Computes lowercase hex SHA-256 of raw request body bytes.
  static String computeBodySha256(List<int> bodyBytes) {
    return crypto.sha256.convert(bodyBytes).toString().toLowerCase();
  }

  /// Canonical string signed for authenticated peer HTTP requests.
  static String buildAuthSignatureMaterial({
    required String method,
    required String path,
    required String timestampMs,
    required String nonce,
    required String bodySha256,
  }) {
    return 'meshdrop-auth-v1|${method.toUpperCase()}|$path|$timestampMs|$nonce|$bodySha256';
  }

  /// Signs [payload] using this device's persistent ECDSA P-256 private key
  /// (SHA-256/ECDSA) and returns a DER-encoded base64 signature.
  static String signPayload(LocalDeviceIdentity identity, String payload) {
    final privateKey = CryptoUtils.ecPrivateKeyFromPem(identity.privateKeyPem);
    final signature = CryptoUtils.ecSign(
      privateKey,
      Uint8List.fromList(utf8.encode(payload)),
      algorithmName: 'SHA-256/ECDSA',
    );
    return CryptoUtils.ecSignatureToBase64(signature);
  }

  /// Verifies a base64 DER ECDSA-SHA256 [signatureBase64] over [payload]
  /// using the public key embedded in [certPem], and checks that [certPem]
  /// matches [expectedFingerprint].
  static bool verifyPayloadWithCertPem({
    required String certPem,
    required String expectedFingerprint,
    required String payload,
    required String signatureBase64,
  }) {
    try {
      if (computeCertPemFingerprint(certPem) !=
          expectedFingerprint.toLowerCase()) {
        return false;
      }
      final cert = X509Utils.x509CertificateFromPem(certPem);
      final spkiHex = cert.tbsCertificate?.subjectPublicKeyInfo.bytes;
      if (spkiHex == null || spkiHex.isEmpty) return false;

      final spkiBytes = _hexToBytes(spkiHex);
      final publicKey = CryptoUtils.ecPublicKeyFromDerBytes(spkiBytes);
      return CryptoUtils.ecVerifyBase64(
        publicKey,
        Uint8List.fromList(utf8.encode(payload)),
        signatureBase64,
        algorithm: 'SHA-256/ECDSA',
      );
    } catch (_) {
      return false;
    }
  }

  static Uint8List _hexToBytes(String hexStr) {
    final clean = hexStr.replaceAll(RegExp(r'[^0-9a-fA-F]'), '');
    final out = Uint8List(clean.length ~/ 2);
    for (var i = 0; i < out.length; i++) {
      out[i] = int.parse(clean.substring(i * 2, i * 2 + 2), radix: 16);
    }
    return out;
  }

  Future<String?> _readSecret(String key) async {
    try {
      return await _secretStore.read(key);
    } catch (e) {
      if (_fallbackSecretStore != null) {
        _log.warning(
          'Primary secret store unavailable for read; using fallback store.',
        );
        return _fallbackSecretStore.read(key);
      }
      rethrow;
    }
  }

  Future<void> _writeSecret(String key, String value) async {
    try {
      await _secretStore.write(key, value);
    } catch (e) {
      if (_fallbackSecretStore != null) {
        _log.warning(
          'Primary secret store unavailable for write; using fallback store.',
        );
        await _fallbackSecretStore.write(key, value);
        return;
      }
      rethrow;
    }
  }
}
