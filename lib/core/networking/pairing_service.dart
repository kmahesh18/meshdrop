import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:meshdrop/core/constants/protocol_constants.dart';
import 'package:meshdrop/core/errors/meshdrop_exception.dart';
import 'package:meshdrop/core/logging/app_logger.dart';
import 'package:meshdrop/core/networking/pinned_http_client.dart';
import 'package:meshdrop/core/security/device_identity_service.dart';
import 'package:meshdrop/core/storage/app_database.dart';
import 'package:meshdrop/shared/models/peer_models.dart';
import 'package:uuid/uuid.dart';

class _IncomingPairingSession {
  _IncomingPairingSession({
    required this.sessionId,
    required this.peerDeviceId,
    required this.peerDisplayName,
    required this.peerPlatform,
    required this.peerDeviceType,
    required this.peerFingerprint,
    required this.peerCertPem,
    required this.peerAddress,
    required this.peerPort,
    required this.serverNonce,
    required this.sasCode,
  });

  final String sessionId;
  final String peerDeviceId;
  final String peerDisplayName;
  final DevicePlatform peerPlatform;
  final DeviceType peerDeviceType;
  final String peerFingerprint;
  final String peerCertPem;
  final String peerAddress;
  final int peerPort;
  final String serverNonce;
  final String sasCode;
  final Completer<bool> localDecision = Completer<bool>();
}

/// Manages TLS-bound 6-digit SAS mutual device pairing, ECDSA private-key
/// proof of possession, and trust revocation.
class PairingService {
  PairingService({required this._database, required this._getLocalIdentity});

  static final _log = AppLogger.of('Pairing');

  final AppDatabase _database;
  final LocalDeviceIdentity Function() _getLocalIdentity;

  final Map<String, _IncomingPairingSession> _incomingSessions =
      <String, _IncomingPairingSession>{};
  final Map<String, Completer<bool>> _outgoingDecisions =
      <String, Completer<bool>>{};

  final StreamController<PairingPrompt> _promptController =
      StreamController<PairingPrompt>.broadcast();

  /// Emits incoming and outgoing pairing verification prompts for the UI.
  Stream<PairingPrompt> get pairingPromptsStream => _promptController.stream;

  static String _pairConfirmMaterial({
    required String sessionId,
    required String serverNonce,
    required String deviceId,
    required bool accepted,
  }) {
    return 'meshdrop-pair-confirm-v1|$sessionId|$serverNonce|$deviceId|$accepted';
  }

  /// Initiates mutual SAS pairing with a discovered peer.
  ///
  /// 1. Sends `POST /api/v1/pair/request` over HTTPS with this device's X.509
  ///    certificate PEM and verifies the responder's live TLS certificate
  ///    fingerprint matches [peer.fingerprint] and its returned `certPem`.
  /// 2. Computes the 6-digit SAS bound to both fingerprints and both nonces.
  /// 3. Emits a [PairingPrompt] to the local UI and waits for explicit user
  ///    confirmation via [respondToPairing].
  /// 4. Signs `POST /api/v1/pair/confirm` with this device's ECDSA P-256
  ///    private key so the responder cryptographically verifies private key
  ///    possession before persisting trust.
  /// 5. Persists the peer (including `certPem`) only if BOTH sides confirm.
  Future<TrustedPeer> initiatePairing(DiscoveredPeer peer) async {
    final local = _getLocalIdentity();
    final clientNonce = DeviceIdentityService.generateNonce();
    final requestHandle = PinnedHttpClientFactory.createPinned(
      expectedFingerprint: peer.fingerprint,
    );

    late final String sessionId;
    late final String serverNonce;
    late final String observedServerFp;
    late final String responderCertPem;

    try {
      final uri = Uri(
        scheme: 'https',
        host: peer.address,
        port: peer.port,
        path: '/api/v1/pair/request',
      );
      final req = await requestHandle.client.postUrl(uri);
      req.headers.contentType = ContentType.json;
      req.write(
        jsonEncode(<String, dynamic>{
          'protocolVersion': ProtocolConstants.protocolVersion,
          'deviceId': local.deviceId,
          'displayName': local.displayName,
          'platform': local.platform.name,
          'deviceType': local.deviceType.name,
          'fingerprint': local.fingerprint,
          'certPem': local.certPem,
          'port': peer.port,
          'clientNonce': clientNonce,
        }),
      );

      final res = await req.close().timeout(ProtocolConstants.connectTimeout);
      final mismatch = requestHandle.getMismatchException();
      if (mismatch != null) throw mismatch;

      observedServerFp = requestHandle.getObservedFingerprint() ?? '';
      if (observedServerFp != peer.fingerprint.toLowerCase()) {
        throw PeerIdentityMismatchException(
          expectedFingerprint: peer.fingerprint,
          actualFingerprint: observedServerFp,
        );
      }

      final bodyText = await utf8.decodeStream(res);
      if (res.statusCode != HttpStatus.ok) {
        throw PairingException(
          'Peer rejected pairing request (HTTP ${res.statusCode}).',
        );
      }

      final data = jsonDecode(bodyText) as Map<String, dynamic>;
      sessionId = data['sessionId'] as String? ?? '';
      serverNonce = data['serverNonce'] as String? ?? '';
      final reportedFp = (data['fingerprint'] as String? ?? '').toLowerCase();
      responderCertPem = data['certPem'] as String? ?? '';

      if (sessionId.isEmpty ||
          serverNonce.isEmpty ||
          reportedFp != observedServerFp ||
          responderCertPem.isEmpty ||
          DeviceIdentityService.computeCertPemFingerprint(responderCertPem) !=
              observedServerFp) {
        throw const PairingException('Invalid pairing handshake response.');
      }
    } on MeshDropException {
      rethrow;
    } catch (e) {
      final mismatch = requestHandle.getMismatchException();
      if (mismatch != null) throw mismatch;
      throw PairingException(
        'Failed to contact ${peer.displayName} for pairing.',
        cause: e,
      );
    } finally {
      requestHandle.close(force: true);
    }

    final sasCode = DeviceIdentityService.computeSasCode(
      fingerprintA: local.fingerprint,
      fingerprintB: observedServerFp,
      clientNonce: clientNonce,
      serverNonce: serverNonce,
    );

    final decisionCompleter = Completer<bool>();
    _outgoingDecisions[sessionId] = decisionCompleter;

    if (!_promptController.isClosed) {
      _promptController.add(
        PairingPrompt(
          sessionId: sessionId,
          peerDeviceId: peer.deviceId,
          peerDisplayName: peer.displayName,
          peerPlatform: peer.platform,
          peerFingerprint: observedServerFp,
          sasCode: sasCode,
          isIncoming: false,
        ),
      );
    }

    bool localAccepted;
    try {
      localAccepted = await decisionCompleter.future.timeout(
        ProtocolConstants.pairingDecisionTimeout,
        onTimeout: () => false,
      );
    } finally {
      _outgoingDecisions.remove(sessionId);
    }

    // Prove possession of our ECDSA P-256 private key over the session nonce.
    final confirmSignature = DeviceIdentityService.signPayload(
      local,
      _pairConfirmMaterial(
        sessionId: sessionId,
        serverNonce: serverNonce,
        deviceId: local.deviceId,
        accepted: localAccepted,
      ),
    );

    final confirmHandle = PinnedHttpClientFactory.createPinned(
      expectedFingerprint: observedServerFp,
      connectionTimeout: ProtocolConstants.pairingDecisionTimeout,
    );
    try {
      final uri = Uri(
        scheme: 'https',
        host: peer.address,
        port: peer.port,
        path: '/api/v1/pair/confirm',
      );
      final req = await confirmHandle.client.postUrl(uri);
      req.headers.contentType = ContentType.json;
      req.write(
        jsonEncode(<String, dynamic>{
          'sessionId': sessionId,
          'deviceId': local.deviceId,
          'accepted': localAccepted,
          'signature': confirmSignature,
        }),
      );

      final res = await req.close().timeout(
        ProtocolConstants.pairingDecisionTimeout,
      );
      final mismatch = confirmHandle.getMismatchException();
      if (mismatch != null) throw mismatch;

      if (!localAccepted) {
        throw const PairingException(
          'Pairing cancelled locally.',
          code: 'pairing_rejected',
        );
      }

      final bodyText = await utf8.decodeStream(res);
      if (res.statusCode != HttpStatus.ok) {
        throw PairingException(
          'Pairing confirmation failed (HTTP ${res.statusCode}).',
        );
      }

      final data = jsonDecode(bodyText) as Map<String, dynamic>;
      if (data['status'] != 'paired') {
        throw const PairingException(
          'Remote device declined pairing.',
          code: 'pairing_rejected',
        );
      }

      final trusted = TrustedPeer(
        deviceId: peer.deviceId,
        displayName: peer.displayName,
        platform: peer.platform,
        deviceType: peer.deviceType,
        certFingerprint: observedServerFp,
        certPem: responderCertPem,
        pairedAt: DateTime.now(),
        lastAddress: peer.address,
        lastPort: peer.port,
        lastSeenAt: DateTime.now(),
      );
      await _database.upsertTrustedDevice(trusted);
      _log.info(
        'Successfully paired with ${peer.displayName} (${peer.deviceId}).',
      );
      return trusted;
    } on MeshDropException {
      rethrow;
    } catch (e) {
      final mismatch = confirmHandle.getMismatchException();
      if (mismatch != null) throw mismatch;
      throw PairingException('Pairing confirmation failed.', cause: e);
    } finally {
      confirmHandle.close(force: true);
    }
  }

  /// Called by [MeshDropServer] when a remote peer sends `POST /api/v1/pair/request`.
  Map<String, dynamic> handleIncomingPairRequest(
    Map<String, dynamic> body,
    String remoteAddress,
  ) {
    final local = _getLocalIdentity();
    final peerDeviceId = body['deviceId'] as String? ?? '';
    final peerDisplayName = (body['displayName'] as String? ?? '').trim();
    final peerFingerprint = (body['fingerprint'] as String? ?? '')
        .toLowerCase();
    final peerCertPem = body['certPem'] as String? ?? '';
    final clientNonce = body['clientNonce'] as String? ?? '';
    final peerPort =
        body['port'] as int? ?? ProtocolConstants.defaultServerPort;

    if (peerDeviceId.isEmpty ||
        peerDisplayName.isEmpty ||
        peerFingerprint.length != 64 ||
        peerCertPem.isEmpty ||
        clientNonce.isEmpty) {
      throw const PairingException('Malformed incoming pairing request.');
    }

    // Bind the supplied X.509 certificate PEM strictly to the claimed fingerprint.
    if (DeviceIdentityService.computeCertPemFingerprint(peerCertPem) !=
        peerFingerprint) {
      throw const PairingException(
        'Incoming pairing certificate does not match fingerprint.',
      );
    }

    final sessionId = const Uuid().v4();
    final serverNonce = DeviceIdentityService.generateNonce();
    final sasCode = DeviceIdentityService.computeSasCode(
      fingerprintA: local.fingerprint,
      fingerprintB: peerFingerprint,
      clientNonce: clientNonce,
      serverNonce: serverNonce,
    );

    final session = _IncomingPairingSession(
      sessionId: sessionId,
      peerDeviceId: peerDeviceId,
      peerDisplayName: peerDisplayName,
      peerPlatform: DevicePlatform.fromWire(body['platform'] as String?),
      peerDeviceType: DeviceType.fromWire(body['deviceType'] as String?),
      peerFingerprint: peerFingerprint,
      peerCertPem: peerCertPem,
      peerAddress: remoteAddress,
      peerPort: peerPort,
      serverNonce: serverNonce,
      sasCode: sasCode,
    );
    _incomingSessions[sessionId] = session;

    // Auto-expire unconfirmed sessions.
    Timer(ProtocolConstants.pairingDecisionTimeout, () {
      final pending = _incomingSessions.remove(sessionId);
      if (pending != null && !pending.localDecision.isCompleted) {
        pending.localDecision.complete(false);
      }
    });

    if (!_promptController.isClosed) {
      _promptController.add(
        PairingPrompt(
          sessionId: sessionId,
          peerDeviceId: peerDeviceId,
          peerDisplayName: peerDisplayName,
          peerPlatform: session.peerPlatform,
          peerFingerprint: peerFingerprint,
          sasCode: sasCode,
          isIncoming: true,
        ),
      );
    }

    return <String, dynamic>{
      'sessionId': sessionId,
      'deviceId': local.deviceId,
      'displayName': local.displayName,
      'platform': local.platform.name,
      'deviceType': local.deviceType.name,
      'fingerprint': local.fingerprint,
      'certPem': local.certPem,
      'serverNonce': serverNonce,
    };
  }

  /// Called by [MeshDropServer] when a remote peer sends `POST /api/v1/pair/confirm`.
  Future<Map<String, dynamic>> handleIncomingPairConfirm(
    Map<String, dynamic> body,
  ) async {
    final sessionId = body['sessionId'] as String? ?? '';
    final acceptedByInitiator = body['accepted'] == true;
    final signature = body['signature'] as String? ?? '';
    final session = _incomingSessions[sessionId];
    if (session == null) {
      return <String, dynamic>{'status': 'expired'};
    }

    // Cryptographically verify that the initiator possesses the private key
    // corresponding to the X.509 certificate presented during /pair/request.
    final validSignature = DeviceIdentityService.verifyPayloadWithCertPem(
      certPem: session.peerCertPem,
      expectedFingerprint: session.peerFingerprint,
      payload: _pairConfirmMaterial(
        sessionId: session.sessionId,
        serverNonce: session.serverNonce,
        deviceId: session.peerDeviceId,
        accepted: acceptedByInitiator,
      ),
      signatureBase64: signature,
    );
    if (!validSignature) {
      _incomingSessions.remove(sessionId);
      if (!session.localDecision.isCompleted) {
        session.localDecision.complete(false);
      }
      _log.warning(
        'Rejected pairing confirmation with invalid ECDSA signature for ${session.peerDeviceId}.',
      );
      return <String, dynamic>{'status': 'invalid_signature'};
    }

    if (!acceptedByInitiator) {
      _incomingSessions.remove(sessionId);
      if (!session.localDecision.isCompleted) {
        session.localDecision.complete(false);
      }
      return <String, dynamic>{'status': 'rejected'};
    }

    final acceptedLocally = await session.localDecision.future.timeout(
      ProtocolConstants.pairingDecisionTimeout,
      onTimeout: () => false,
    );
    _incomingSessions.remove(sessionId);

    if (!acceptedLocally) {
      return <String, dynamic>{'status': 'rejected'};
    }

    final trusted = TrustedPeer(
      deviceId: session.peerDeviceId,
      displayName: session.peerDisplayName,
      platform: session.peerPlatform,
      deviceType: session.peerDeviceType,
      certFingerprint: session.peerFingerprint,
      certPem: session.peerCertPem,
      pairedAt: DateTime.now(),
      lastAddress: session.peerAddress,
      lastPort: session.peerPort,
      lastSeenAt: DateTime.now(),
    );
    await _database.upsertTrustedDevice(trusted);
    _log.info(
      'Accepted pairing with ${trusted.displayName} (${trusted.deviceId}).',
    );

    return <String, dynamic>{'status': 'paired'};
  }

  /// Resolves an active incoming or outgoing pairing prompt from the UI.
  void respondToPairing(String sessionId, {required bool accept}) {
    final incoming = _incomingSessions[sessionId];
    if (incoming != null && !incoming.localDecision.isCompleted) {
      incoming.localDecision.complete(accept);
      return;
    }
    final outgoing = _outgoingDecisions[sessionId];
    if (outgoing != null && !outgoing.isCompleted) {
      outgoing.complete(accept);
    }
  }

  /// Revokes trust for a paired device.
  Future<void> revokeTrust(String deviceId) async {
    await _database.removeTrustedDevice(deviceId);
    _log.info('Revoked trust for device $deviceId.');
  }

  Future<void> dispose() async {
    for (final session in _incomingSessions.values) {
      if (!session.localDecision.isCompleted) {
        session.localDecision.complete(false);
      }
    }
    _incomingSessions.clear();
    for (final completer in _outgoingDecisions.values) {
      if (!completer.isCompleted) completer.complete(false);
    }
    _outgoingDecisions.clear();
    await _promptController.close();
  }
}
