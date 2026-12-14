import 'dart:io';

import 'package:meshdrop/core/constants/protocol_constants.dart';
import 'package:meshdrop/core/errors/meshdrop_exception.dart';
import 'package:meshdrop/core/security/device_identity_service.dart';

/// Tracks the observed peer TLS certificate fingerprint for a single scoped
/// `HttpClient` session.
class PinnedClientHandle {
  PinnedClientHandle({
    required this.client,
    required this.getObservedFingerprint,
    required this.getMismatchException,
  });

  final HttpClient client;
  final String? Function() getObservedFingerprint;
  final PeerIdentityMismatchException? Function() getMismatchException;

  void close({bool force = false}) => client.close(force: force);
}

/// Creates scoped `HttpClient` instances with strict per-peer SHA-256
/// certificate fingerprint verification.
///
/// Security guarantee: MeshDrop NEVER disables TLS certificate validation
/// globally. Every self-signed peer certificate is explicitly checked against
/// its SHA-256 DER digest.
class PinnedHttpClientFactory {
  PinnedHttpClientFactory._();

  /// Creates an `HttpClient` strictly pinned to [expectedFingerprint].
  ///
  /// If the peer presents any certificate whose SHA-256 DER digest differs
  /// from [expectedFingerprint], the TLS handshake is aborted and
  /// [PinnedClientHandle.getMismatchException] captures the exact
  /// [PeerIdentityMismatchException].
  static PinnedClientHandle createPinned({
    required String expectedFingerprint,
    Duration connectionTimeout = ProtocolConstants.connectTimeout,
  }) {
    final normalizedExpected = expectedFingerprint.toLowerCase();
    String? observed;
    PeerIdentityMismatchException? mismatch;

    final client = HttpClient()..connectionTimeout = connectionTimeout;
    client.badCertificateCallback =
        (X509Certificate cert, String host, int port) {
          final actual = DeviceIdentityService.computeDerFingerprint(cert.der);
          observed = actual;
          if (actual == normalizedExpected) {
            return true;
          }
          mismatch = PeerIdentityMismatchException(
            expectedFingerprint: normalizedExpected,
            actualFingerprint: actual,
          );
          return false;
        };

    return PinnedClientHandle(
      client: client,
      getObservedFingerprint: () => observed,
      getMismatchException: () => mismatch,
    );
  }

  /// Creates an `HttpClient` for an untrusted `/api/v1/info` probe or initial
  /// pairing request.
  ///
  /// Captures the exact SHA-256 DER fingerprint of the presented certificate so
  /// the caller can bind it to the pairing SAS or verify it against the
  /// response payload. If [optionalExpectedFingerprint] is provided, mismatch
  /// is immediately rejected.
  static PinnedClientHandle createProbe({
    String? optionalExpectedFingerprint,
    Duration connectionTimeout = ProtocolConstants.connectTimeout,
  }) {
    final normalizedExpected = optionalExpectedFingerprint?.toLowerCase();
    String? observed;
    PeerIdentityMismatchException? mismatch;

    final client = HttpClient()..connectionTimeout = connectionTimeout;
    client.badCertificateCallback =
        (X509Certificate cert, String host, int port) {
          final actual = DeviceIdentityService.computeDerFingerprint(cert.der);
          observed = actual;
          if (normalizedExpected != null && actual != normalizedExpected) {
            mismatch = PeerIdentityMismatchException(
              expectedFingerprint: normalizedExpected,
              actualFingerprint: actual,
            );
            return false;
          }
          return true;
        };

    return PinnedClientHandle(
      client: client,
      getObservedFingerprint: () => observed,
      getMismatchException: () => mismatch,
    );
  }
}
