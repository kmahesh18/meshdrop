import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:meshdrop/core/ai/local_ai_service.dart';
import 'package:meshdrop/core/capabilities/capability_registry.dart';
import 'package:meshdrop/core/constants/protocol_constants.dart';
import 'package:meshdrop/core/logging/app_logger.dart';
import 'package:meshdrop/core/networking/dart_transfer_engine.dart';
import 'package:meshdrop/core/networking/ecosystem_sync_service.dart';
import 'package:meshdrop/core/networking/pairing_service.dart';
import 'package:meshdrop/core/security/device_identity_service.dart';
import 'package:meshdrop/core/sync/offline_sync_service.dart';
import 'package:meshdrop/shared/models/peer_models.dart';

/// Embedded HTTPS server (`HttpServer.bindSecure`) handling MeshDrop Protocol v1
/// endpoints for info probes, mutual SAS pairing, streamed file transfers,
/// secure text sharing, telemetry/wellbeing/health, offline sync, and peer AI.
class MeshDropServer {
  MeshDropServer({
    required this._getLocalIdentity,
    required this._pairingService,
    required this._transferEngine,
    this._ecosystemService,
    this._offlineSyncService,
    this._localAiService,
  });

  static final _log = AppLogger.of('Server');

  final LocalDeviceIdentity Function() _getLocalIdentity;
  final PairingService _pairingService;
  final DartTransferEngine _transferEngine;
  EcosystemSyncService? _ecosystemService;
  OfflineSyncService? _offlineSyncService;
  LocalAiService? _localAiService;

  /// Attaches [EcosystemSyncService] after circular bootstrap construction.
  void attachEcosystemService(EcosystemSyncService service) {
    _ecosystemService = service;
  }

  /// Attaches [OfflineSyncService] for Phase 8 incremental peer sync.
  void attachOfflineSyncService(OfflineSyncService service) {
    _offlineSyncService = service;
  }

  /// Attaches [LocalAiService] for Phase 9 authorized peer-assisted inference.
  void attachLocalAiService(LocalAiService service) {
    _localAiService = service;
  }

  HttpServer? _server;
  int? _boundPort;

  bool get isRunning => _server != null;
  int? get boundPort => _boundPort;

  /// Binds the TLS server on [port] (or ephemeral port 0 in tests).
  Future<int> start({required int port, InternetAddress? bindAddress}) async {
    if (_server != null) return _boundPort!;
    final identity = _getLocalIdentity();
    final context = DeviceIdentityService.buildServerSecurityContext(identity);

    final server = await HttpServer.bindSecure(
      bindAddress ?? InternetAddress.anyIPv4,
      port,
      context,
      shared: false,
    );
    _server = server;
    _boundPort = server.port;
    _log.info('Embedded HTTPS server listening on port $_boundPort');

    server.listen(
      _handleRequest,
      onError: (Object err) {
        _log.warning('HTTPS server error: $err');
      },
    );
    return _boundPort!;
  }

  Future<void> stop() async {
    final s = _server;
    _server = null;
    _boundPort = null;
    if (s != null) {
      await s.close(force: true);
      _log.info('Embedded HTTPS server stopped.');
    }
  }

  Future<void> _handleRequest(HttpRequest req) async {
    try {
      final path = req.uri.path;
      final method = req.method;

      if (method == 'GET' && path == '/api/v1/info') {
        final identity = _getLocalIdentity();
        await _sendJson(req, HttpStatus.ok, <String, dynamic>{
          'protocolVersion': ProtocolConstants.protocolVersion,
          'deviceId': identity.deviceId,
          'displayName': identity.displayName,
          'platform': identity.platform.name,
          'deviceType': identity.deviceType.name,
          'port': _boundPort ?? ProtocolConstants.defaultServerPort,
          'fingerprint': identity.fingerprint,
          'capabilities': CapabilityRegistry.localSupportedCapabilities(),
        });
        return;
      }

      if (method == 'GET' &&
          (path == '/api/v1/telemetry' ||
              path == '/api/v1/wellbeing' ||
              path == '/api/v1/health')) {
        final eco = _ecosystemService;
        if (eco == null) {
          await _sendJson(req, HttpStatus.serviceUnavailable, <String, dynamic>{
            'error': 'service_unavailable',
          });
          return;
        }
        final auth = _extractSignedAuth(req, const <int>[]);
        final result = switch (path) {
          '/api/v1/telemetry' => await eco.handleIncomingTelemetryRequest(auth),
          '/api/v1/wellbeing' => await eco.handleIncomingWellbeingRequest(auth),
          _ => await eco.handleIncomingHealthRequest(auth),
        };
        final status = result.remove('statusCode') as int? ?? HttpStatus.ok;
        await _sendJson(req, status, result);
        return;
      }

      if (method == 'POST' && path == '/api/v1/sync/exchange') {
        final sync = _offlineSyncService;
        if (sync == null) {
          await _sendJson(req, HttpStatus.serviceUnavailable, <String, dynamic>{
            'error': 'service_unavailable',
          });
          return;
        }
        await sync.handleSyncExchangeRequest(req);
        return;
      }

      if (method == 'POST' && path == '/api/v1/ai/complete') {
        final ai = _localAiService;
        if (ai == null) {
          await _sendJson(req, HttpStatus.serviceUnavailable, <String, dynamic>{
            'error': 'service_unavailable',
          });
          return;
        }
        await ai.handlePeerAiRequest(req);
        return;
      }

      if (method == 'POST' && path == '/api/v1/pair/request') {
        final (_, body) = await _readJsonBodyWithRaw(
          req,
          ProtocolConstants.maxControlBodyBytes,
        );
        final remoteIp =
            req.connectionInfo?.remoteAddress.address ?? '127.0.0.1';
        final response = _pairingService.handleIncomingPairRequest(
          body,
          remoteIp,
        );
        await _sendJson(req, HttpStatus.ok, response);
        return;
      }

      if (method == 'POST' && path == '/api/v1/pair/confirm') {
        final (_, body) = await _readJsonBodyWithRaw(
          req,
          ProtocolConstants.maxControlBodyBytes,
        );
        final response = await _pairingService.handleIncomingPairConfirm(body);
        await _sendJson(req, HttpStatus.ok, response);
        return;
      }

      if (method == 'POST' && path == '/api/v1/transfers/offer') {
        final (rawBytes, body) = await _readJsonBodyWithRaw(
          req,
          ProtocolConstants.maxControlBodyBytes,
        );
        final auth = _extractSignedAuth(req, rawBytes);
        final result = await _transferEngine.handleIncomingOffer(body, auth);
        final status = result.remove('statusCode') as int? ?? HttpStatus.ok;
        await _sendJson(req, status, result);
        return;
      }

      if (method == 'POST' && path == '/api/v1/text') {
        final (rawBytes, body) = await _readJsonBodyWithRaw(
          req,
          ProtocolConstants.maxTextBodyBytes,
        );
        final auth = _extractSignedAuth(req, rawBytes);
        final result = await _transferEngine.handleIncomingText(body, auth);
        final status = result.remove('statusCode') as int? ?? HttpStatus.ok;
        await _sendJson(req, status, result);
        return;
      }

      // Dynamic transfer routes:
      // PUT  /api/v1/transfers/{transferId}/files/{fileId}
      // POST /api/v1/transfers/{transferId}/files/{fileId}/verify
      // POST /api/v1/transfers/{transferId}/cancel
      final segments = req.uri.pathSegments;
      if (segments.length >= 4 &&
          segments[0] == 'api' &&
          segments[1] == 'v1' &&
          segments[2] == 'transfers') {
        final transferId = segments[3];
        final token = req.headers.value(ProtocolConstants.transferTokenHeader);

        if (method == 'POST' &&
            segments.length == 5 &&
            segments[4] == 'cancel') {
          final result = await _transferEngine.handleIncomingCancel(
            transferId: transferId,
            token: token,
          );
          final status = result.remove('statusCode') as int? ?? HttpStatus.ok;
          await _sendJson(req, status, result);
          return;
        }

        if (method == 'PUT' && segments.length == 6 && segments[4] == 'files') {
          final fileId = segments[5];
          final result = await _transferEngine.handleIncomingFileStream(
            transferId: transferId,
            fileId: fileId,
            token: token,
            bodyStream: req,
          );
          final status = result.remove('statusCode') as int? ?? HttpStatus.ok;
          await _sendJson(req, status, result);
          return;
        }

        if (method == 'POST' &&
            segments.length == 7 &&
            segments[4] == 'files' &&
            segments[6] == 'verify') {
          final fileId = segments[5];
          final (_, body) = await _readJsonBodyWithRaw(
            req,
            ProtocolConstants.maxControlBodyBytes,
          );
          final sha256Hex = body['sha256'] as String? ?? '';
          final result = await _transferEngine.handleIncomingFileVerify(
            transferId: transferId,
            fileId: fileId,
            token: token,
            expectedSha256: sha256Hex,
          );
          final status = result.remove('statusCode') as int? ?? HttpStatus.ok;
          await _sendJson(req, status, result);
          return;
        }
      }

      await _sendJson(req, HttpStatus.notFound, <String, dynamic>{
        'error': 'not_found',
        'message': 'Unknown MeshDrop Protocol v1 endpoint.',
      });
    } catch (e) {
      _log.warning('Error handling ${req.method} ${req.uri.path}: $e');
      try {
        await _sendJson(req, HttpStatus.badRequest, <String, dynamic>{
          'error': 'invalid_request',
          'message': e.toString(),
        });
      } catch (_) {
        // Connection already closed.
      }
    }
  }

  SignedRequestAuth _extractSignedAuth(
    HttpRequest req,
    List<int> rawBodyBytes,
  ) {
    return SignedRequestAuth(
      deviceId: req.headers.value(ProtocolConstants.authDeviceIdHeader),
      timestampMs: req.headers.value(ProtocolConstants.authTimestampHeader),
      nonce: req.headers.value(ProtocolConstants.authNonceHeader),
      signatureBase64: req.headers.value(ProtocolConstants.authSignatureHeader),
      method: req.method,
      path: req.uri.path,
      rawBodyBytes: rawBodyBytes,
    );
  }

  Future<(List<int>, Map<String, dynamic>)> _readJsonBodyWithRaw(
    HttpRequest req,
    int maxBytes,
  ) async {
    final buffer = <int>[];
    await for (final chunk in req) {
      if (buffer.length + chunk.length > maxBytes) {
        throw const FormatException(
          'Request body exceeds maximum allowed size.',
        );
      }
      buffer.addAll(chunk);
    }
    final decoded = jsonDecode(utf8.decode(buffer));
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Expected JSON object body.');
    }
    return (buffer, decoded);
  }

  Future<void> _sendJson(
    HttpRequest req,
    int statusCode,
    Map<String, dynamic> payload,
  ) async {
    req.response.statusCode = statusCode;
    req.response.headers.contentType = ContentType.json;
    req.response.write(jsonEncode(payload));
    await req.response.close();
  }
}
