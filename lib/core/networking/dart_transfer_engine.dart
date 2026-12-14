import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:convert/convert.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:meshdrop/core/constants/protocol_constants.dart';
import 'package:meshdrop/core/errors/meshdrop_exception.dart';
import 'package:meshdrop/core/logging/app_logger.dart';
import 'package:meshdrop/core/networking/pinned_http_client.dart';
import 'package:meshdrop/core/networking/transfer_engine.dart';
import 'package:meshdrop/core/security/device_identity_service.dart';
import 'package:meshdrop/core/storage/app_database.dart';
import 'package:meshdrop/core/utils/file_utils.dart';
import 'package:meshdrop/shared/models/peer_models.dart';
import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

/// Parsed HTTP authentication headers verified cryptographically by the server.
class SignedRequestAuth {
  const SignedRequestAuth({
    required this.deviceId,
    required this.timestampMs,
    required this.nonce,
    required this.signatureBase64,
    required this.method,
    required this.path,
    required this.rawBodyBytes,
  });

  final String? deviceId;
  final String? timestampMs;
  final String? nonce;
  final String? signatureBase64;
  final String method;
  final String path;
  final List<int> rawBodyBytes;
}

class _IncomingTransferState {
  _IncomingTransferState({
    required this.transferId,
    required this.sessionToken,
    required this.senderDeviceId,
    required this.senderDisplayName,
    required this.saveDirectory,
    required this.files,
    required this.startedAt,
  });

  final String transferId;
  final String sessionToken;
  final String senderDeviceId;
  final String senderDisplayName;
  final String saveDirectory;
  final Map<String, TransferFileItem> files;
  final Map<String, String> tempPaths = <String, String>{};
  final Map<String, String> computedHashes = <String, String>{};
  final Map<String, int> receivedBytesPerFile = <String, int>{};
  final DateTime startedAt;
  final Completer<bool> approvalCompleter = Completer<bool>();
  bool accepted = false;
  bool cancelled = false;
}

class _OutgoingTransferControl {
  bool cancelled = false;
  PinnedClientHandle? activeClient;
  String? peerAddress;
  int? peerPort;
  String? peerFingerprint;
  String? sessionToken;
}

/// Pure-Dart implementation of [TransferEngine] using streamed HTTPS I/O,
/// bounded memory, ECDSA request signing, incremental SHA-256 verification,
/// and atomic file writes.
class DartTransferEngine implements TransferEngine {
  DartTransferEngine({
    required this._database,
    required this._getLocalIdentity,
    required this._getSaveDirectory,
    required this._isReceiveEnabled,
  });

  static final _log = AppLogger.of('TransferEngine');

  final AppDatabase _database;
  final LocalDeviceIdentity Function() _getLocalIdentity;
  final String Function() _getSaveDirectory;
  final bool Function() _isReceiveEnabled;

  final Map<String, TransferSession> _sessions = <String, TransferSession>{};
  final Map<String, _IncomingTransferState> _incoming =
      <String, _IncomingTransferState>{};
  final Map<String, _OutgoingTransferControl> _outgoing =
      <String, _OutgoingTransferControl>{};

  /// Bounded anti-replay cache of recently verified request nonces.
  final Map<String, DateTime> _seenNonces = <String, DateTime>{};

  final StreamController<List<TransferSession>> _activeController =
      StreamController<List<TransferSession>>.broadcast();
  final StreamController<IncomingTransferOffer> _offerController =
      StreamController<IncomingTransferOffer>.broadcast();
  final StreamController<IncomingTextMessage> _textController =
      StreamController<IncomingTextMessage>.broadcast();

  @override
  Stream<List<TransferSession>> get activeTransfersStream =>
      _activeController.stream;

  @override
  List<TransferSession> get activeTransfers =>
      _sessions.values.toList()
        ..sort((a, b) => b.startedAt.compareTo(a.startedAt));

  @override
  Stream<IncomingTransferOffer> get incomingOffersStream =>
      _offerController.stream;

  @override
  Stream<IncomingTextMessage> get incomingTextStream => _textController.stream;

  /// Attaches ECDSA P-256 request authentication headers to [req].
  static void _attachSignedHeaders({
    required HttpClientRequest req,
    required LocalDeviceIdentity local,
    required String method,
    required String path,
    required List<int> bodyBytes,
  }) {
    final timestampMs = DateTime.now()
        .toUtc()
        .millisecondsSinceEpoch
        .toString();
    final nonce = DeviceIdentityService.generateNonce();
    final bodySha256 = DeviceIdentityService.computeBodySha256(bodyBytes);
    final material = DeviceIdentityService.buildAuthSignatureMaterial(
      method: method,
      path: path,
      timestampMs: timestampMs,
      nonce: nonce,
      bodySha256: bodySha256,
    );
    final signature = DeviceIdentityService.signPayload(local, material);

    req.headers.set(ProtocolConstants.authDeviceIdHeader, local.deviceId);
    req.headers.set(ProtocolConstants.authTimestampHeader, timestampMs);
    req.headers.set(ProtocolConstants.authNonceHeader, nonce);
    req.headers.set(ProtocolConstants.authSignatureHeader, signature);
  }

  /// Cryptographically verifies a signed incoming request from a trusted peer.
  ///
  /// Returns the verified [TrustedPeer] or `null` if authentication fails.
  Future<TrustedPeer?> _verifySignedPeerRequest({
    required SignedRequestAuth auth,
    required String claimedDeviceId,
    required String claimedFingerprint,
  }) async {
    final deviceId = auth.deviceId ?? '';
    final timestampRaw = auth.timestampMs ?? '';
    final nonce = auth.nonce ?? '';
    final signature = auth.signatureBase64 ?? '';

    if (deviceId.isEmpty ||
        deviceId != claimedDeviceId ||
        timestampRaw.isEmpty ||
        nonce.length < 16 ||
        signature.isEmpty) {
      return null;
    }

    // 1. Validate timestamp within ±5 minute replay window.
    final tsMs = int.tryParse(timestampRaw);
    if (tsMs == null) return null;
    final reqTime = DateTime.fromMillisecondsSinceEpoch(tsMs, isUtc: true);
    final nowUtc = DateTime.now().toUtc();
    if (nowUtc.difference(reqTime).abs() >
        ProtocolConstants.maxRequestClockSkew) {
      _log.warning('Rejected signed request outside clock skew window.');
      return null;
    }

    // 2. Check anti-replay nonce cache.
    _pruneExpiredNonces(nowUtc);
    final nonceKey = '$deviceId:$nonce';
    if (_seenNonces.containsKey(nonceKey)) {
      _log.warning('Rejected replayed nonce from $deviceId.');
      return null;
    }

    // 3. Look up trusted peer and require stored X.509 certificate PEM.
    final trusted = await _database.getTrustedDevice(deviceId);
    if (trusted == null ||
        trusted.certFingerprint != claimedFingerprint.toLowerCase() ||
        trusted.certPem == null ||
        trusted.certPem!.isEmpty) {
      return null;
    }

    // 4. Verify ECDSA P-256 signature bound to the pinned peer certificate.
    final bodySha256 = DeviceIdentityService.computeBodySha256(
      auth.rawBodyBytes,
    );
    final material = DeviceIdentityService.buildAuthSignatureMaterial(
      method: auth.method,
      path: auth.path,
      timestampMs: timestampRaw,
      nonce: nonce,
      bodySha256: bodySha256,
    );
    final valid = DeviceIdentityService.verifyPayloadWithCertPem(
      certPem: trusted.certPem!,
      expectedFingerprint: trusted.certFingerprint,
      payload: material,
      signatureBase64: signature,
    );
    if (!valid) {
      _log.warning(
        'Rejected request with invalid ECDSA signature from $deviceId.',
      );
      return null;
    }

    _seenNonces[nonceKey] = nowUtc;
    return trusted;
  }

  void _pruneExpiredNonces(DateTime nowUtc) {
    final cutoff = nowUtc.subtract(ProtocolConstants.maxRequestClockSkew);
    _seenNonces.removeWhere((_, seenAt) => seenAt.isBefore(cutoff));
  }

  // ---------------------------------------------------------------------------
  // Outgoing File Transfers
  // ---------------------------------------------------------------------------

  @override
  Future<TransferSession> sendFiles({
    required TrustedPeer peer,
    required String peerAddress,
    required int peerPort,
    required List<String> filePaths,
  }) async {
    if (filePaths.isEmpty) {
      throw const StorageException('No files selected for transfer.');
    }
    if (filePaths.length > ProtocolConstants.maxFilesPerOffer) {
      throw const StorageException(
        'Too many files in a single transfer (max ${ProtocolConstants.maxFilesPerOffer}).',
      );
    }

    final local = _getLocalIdentity();
    final transferId = const Uuid().v4();
    final items = <TransferFileItem>[];

    for (final path in filePaths) {
      final file = File(path);
      if (!await file.exists()) {
        throw StorageException('Selected file does not exist: $path');
      }
      final stat = await file.stat();
      final safeName = FileUtils.sanitizeFilename(p.basename(path));
      items.add(
        TransferFileItem(
          fileId: const Uuid().v4(),
          name: safeName,
          sizeBytes: stat.size,
          mimeType: lookupMimeType(path) ?? 'application/octet-stream',
          localPath: path,
          status: TransferStatus.pendingApproval,
        ),
      );
    }

    final startedAt = DateTime.now();
    var session = TransferSession(
      transferId: transferId,
      direction: TransferDirection.send,
      peerDeviceId: peer.deviceId,
      peerDisplayName: peer.displayName,
      files: items,
      status: TransferStatus.pendingApproval,
      startedAt: startedAt,
    );
    _updateSession(session);

    final control = _OutgoingTransferControl()
      ..peerAddress = peerAddress
      ..peerPort = peerPort
      ..peerFingerprint = peer.certFingerprint;
    _outgoing[transferId] = control;

    try {
      // 1. Send cryptographically signed transfer offer over pinned TLS.
      final sessionToken = await _sendOffer(
        peer: peer,
        peerAddress: peerAddress,
        peerPort: peerPort,
        local: local,
        transferId: transferId,
        items: items,
        control: control,
      );
      control.sessionToken = sessionToken;

      if (control.cancelled) {
        throw const TransferCancelledException();
      }

      session = session.copyWith(status: TransferStatus.transferring);
      _updateSession(session);

      // 2. Stream each file sequentially with bounded memory & incremental SHA-256.
      var cumulativeBytes = 0;
      final transferStart = DateTime.now();
      final updatedItems = List<TransferFileItem>.from(items);

      for (var i = 0; i < updatedItems.length; i++) {
        if (control.cancelled) {
          throw const TransferCancelledException();
        }
        final item = updatedItems[i];
        updatedItems[i] = item.copyWith(status: TransferStatus.transferring);
        session = session.copyWith(
          files: List<TransferFileItem>.from(updatedItems),
        );
        _updateSession(session);

        final digestHex = await _streamSingleFile(
          peer: peer,
          peerAddress: peerAddress,
          peerPort: peerPort,
          transferId: transferId,
          sessionToken: sessionToken,
          item: item,
          control: control,
          onChunkSent: (fileBytesSent) {
            final totalSent = cumulativeBytes + fileBytesSent;
            final elapsedSec =
                DateTime.now().difference(transferStart).inMilliseconds /
                1000.0;
            final speed = elapsedSec > 0.05 ? totalSent / elapsedSec : 0.0;
            updatedItems[i] = updatedItems[i].copyWith(
              bytesTransferred: fileBytesSent,
            );
            session = session.copyWith(
              files: List<TransferFileItem>.from(updatedItems),
              bytesTransferred: totalSent,
              bytesPerSecond: speed,
            );
            _updateSession(session);
          },
        );

        // 3. Verify SHA-256 on receiver before finalizing.
        await _verifyRemoteFile(
          peer: peer,
          peerAddress: peerAddress,
          peerPort: peerPort,
          transferId: transferId,
          fileId: item.fileId,
          sessionToken: sessionToken,
          sha256Hex: digestHex,
          control: control,
        );

        cumulativeBytes += item.sizeBytes;
        updatedItems[i] = updatedItems[i].copyWith(
          bytesTransferred: item.sizeBytes,
          sha256: digestHex,
          status: TransferStatus.completed,
        );
        session = session.copyWith(
          files: List<TransferFileItem>.from(updatedItems),
          bytesTransferred: cumulativeBytes,
        );
        _updateSession(session);
      }

      session = session.copyWith(
        status: TransferStatus.completed,
        completedAt: DateTime.now(),
        bytesPerSecond: 0,
      );
      _updateSession(session);
      await _database.saveTransferSession(session);
      await _database.updateTrustedDeviceEndpoint(
        peer.deviceId,
        peerAddress,
        peerPort,
      );
      return session;
    } on TransferRejectedException catch (e) {
      session = session.copyWith(
        status: TransferStatus.rejected,
        completedAt: DateTime.now(),
        bytesPerSecond: 0,
        errorMessage: e.message,
      );
      _updateSession(session);
      await _database.saveTransferSession(session);
      rethrow;
    } on TransferCancelledException catch (e) {
      session = session.copyWith(
        status: TransferStatus.cancelled,
        completedAt: DateTime.now(),
        bytesPerSecond: 0,
        errorMessage: e.message,
      );
      _updateSession(session);
      await _database.saveTransferSession(session);
      rethrow;
    } catch (e) {
      final isCancelled = control.cancelled;
      session = session.copyWith(
        status: isCancelled ? TransferStatus.cancelled : TransferStatus.failed,
        completedAt: DateTime.now(),
        bytesPerSecond: 0,
        errorMessage: e.toString(),
      );
      _updateSession(session);
      await _database.saveTransferSession(session);
      if (isCancelled) {
        throw const TransferCancelledException();
      }
      rethrow;
    } finally {
      control.activeClient?.close(force: true);
      _outgoing.remove(transferId);
    }
  }

  Future<String> _sendOffer({
    required TrustedPeer peer,
    required String peerAddress,
    required int peerPort,
    required LocalDeviceIdentity local,
    required String transferId,
    required List<TransferFileItem> items,
    required _OutgoingTransferControl control,
  }) async {
    final handle = PinnedHttpClientFactory.createPinned(
      expectedFingerprint: peer.certFingerprint,
      connectionTimeout: ProtocolConstants.transferApprovalTimeout,
    );
    control.activeClient = handle;
    try {
      const path = '/api/v1/transfers/offer';
      final uri = Uri(
        scheme: 'https',
        host: peerAddress,
        port: peerPort,
        path: path,
      );
      final bodyBytes = utf8.encode(
        jsonEncode(<String, dynamic>{
          'protocolVersion': ProtocolConstants.protocolVersion,
          'transferId': transferId,
          'senderDeviceId': local.deviceId,
          'senderDisplayName': local.displayName,
          'senderFingerprint': local.fingerprint,
          'files': items
              .map(
                (f) => <String, dynamic>{
                  'fileId': f.fileId,
                  'name': f.name,
                  'sizeBytes': f.sizeBytes,
                  'mimeType': f.mimeType,
                },
              )
              .toList(),
        }),
      );

      final req = await handle.client.postUrl(uri);
      req.headers.contentType = ContentType.json;
      _attachSignedHeaders(
        req: req,
        local: local,
        method: 'POST',
        path: path,
        bodyBytes: bodyBytes,
      );
      req.add(bodyBytes);

      final res = await req.close().timeout(
        ProtocolConstants.transferApprovalTimeout,
      );
      final mismatch = handle.getMismatchException();
      if (mismatch != null) throw mismatch;

      final bodyText = await utf8.decodeStream(res);
      if (res.statusCode == HttpStatus.forbidden) {
        throw const UntrustedPeerException();
      }
      if (res.statusCode == HttpStatus.serviceUnavailable) {
        throw const TransferRejectedException(
          'Receiver has paused incoming transfers.',
        );
      }
      if (res.statusCode != HttpStatus.ok) {
        throw NetworkTransportException(
          'Transfer offer failed (HTTP ${res.statusCode}).',
        );
      }

      final data = jsonDecode(bodyText) as Map<String, dynamic>;
      if (data['accepted'] != true) {
        throw const TransferRejectedException();
      }
      final token = data['sessionToken'] as String? ?? '';
      if (token.isEmpty) {
        throw const NetworkTransportException(
          'Missing transfer session token.',
        );
      }
      return token;
    } on MeshDropException {
      rethrow;
    } catch (e) {
      final mismatch = handle.getMismatchException();
      if (mismatch != null) throw mismatch;
      if (control.cancelled) throw const TransferCancelledException();
      throw NetworkTransportException(
        'Could not send transfer offer.',
        cause: e,
      );
    } finally {
      handle.close(force: true);
      if (identical(control.activeClient, handle)) {
        control.activeClient = null;
      }
    }
  }

  Future<String> _streamSingleFile({
    required TrustedPeer peer,
    required String peerAddress,
    required int peerPort,
    required String transferId,
    required String sessionToken,
    required TransferFileItem item,
    required _OutgoingTransferControl control,
    required void Function(int bytesSent) onChunkSent,
  }) async {
    final handle = PinnedHttpClientFactory.createPinned(
      expectedFingerprint: peer.certFingerprint,
    );
    control.activeClient = handle;
    try {
      final uri = Uri(
        scheme: 'https',
        host: peerAddress,
        port: peerPort,
        path: '/api/v1/transfers/$transferId/files/${item.fileId}',
      );
      final req = await handle.client.putUrl(uri);
      req.headers.contentType = ContentType.binary;
      req.headers.set(ProtocolConstants.transferTokenHeader, sessionToken);
      req.contentLength = item.sizeBytes;
      req.bufferOutput = false;

      final digestSink = AccumulatorSink<crypto.Digest>();
      final shaSink = crypto.sha256.startChunkedConversion(digestSink);

      final file = File(item.localPath!);
      var bytesSent = 0;
      var lastEmitMs = 0;

      await for (final chunk in file.openRead()) {
        if (control.cancelled) {
          req.abort();
          throw const TransferCancelledException();
        }
        shaSink.add(chunk);
        req.add(chunk);
        await req.flush();
        bytesSent += chunk.length;

        final nowMs = DateTime.now().millisecondsSinceEpoch;
        if (nowMs - lastEmitMs >= 100 || bytesSent >= item.sizeBytes) {
          lastEmitMs = nowMs;
          onChunkSent(bytesSent);
        }
      }

      shaSink.close();
      final res = await req.close().timeout(
        ProtocolConstants.streamStallTimeout,
      );
      final mismatch = handle.getMismatchException();
      if (mismatch != null) throw mismatch;

      await utf8.decodeStream(res);
      if (res.statusCode != HttpStatus.ok) {
        if (control.cancelled || res.statusCode == HttpStatus.gone) {
          throw const TransferCancelledException();
        }
        throw NetworkTransportException(
          'File upload failed (HTTP ${res.statusCode}).',
        );
      }

      return digestSink.events.single.toString().toLowerCase();
    } on MeshDropException {
      rethrow;
    } catch (e) {
      final mismatch = handle.getMismatchException();
      if (mismatch != null) throw mismatch;
      if (control.cancelled) throw const TransferCancelledException();
      throw NetworkTransportException('File stream interrupted.', cause: e);
    } finally {
      handle.close(force: true);
      if (identical(control.activeClient, handle)) {
        control.activeClient = null;
      }
    }
  }

  Future<void> _verifyRemoteFile({
    required TrustedPeer peer,
    required String peerAddress,
    required int peerPort,
    required String transferId,
    required String fileId,
    required String sessionToken,
    required String sha256Hex,
    required _OutgoingTransferControl control,
  }) async {
    final handle = PinnedHttpClientFactory.createPinned(
      expectedFingerprint: peer.certFingerprint,
    );
    control.activeClient = handle;
    try {
      final uri = Uri(
        scheme: 'https',
        host: peerAddress,
        port: peerPort,
        path: '/api/v1/transfers/$transferId/files/$fileId/verify',
      );
      final req = await handle.client.postUrl(uri);
      req.headers.contentType = ContentType.json;
      req.headers.set(ProtocolConstants.transferTokenHeader, sessionToken);
      req.write(jsonEncode(<String, dynamic>{'sha256': sha256Hex}));

      final res = await req.close().timeout(ProtocolConstants.connectTimeout);
      final mismatch = handle.getMismatchException();
      if (mismatch != null) throw mismatch;

      await utf8.decodeStream(res);
      if (res.statusCode == HttpStatus.unprocessableEntity) {
        throw const IntegrityVerificationException(
          'Receiver reported SHA-256 integrity mismatch.',
        );
      }
      if (res.statusCode != HttpStatus.ok) {
        throw NetworkTransportException(
          'File verification failed (HTTP ${res.statusCode}).',
        );
      }
    } on MeshDropException {
      rethrow;
    } catch (e) {
      final mismatch = handle.getMismatchException();
      if (mismatch != null) throw mismatch;
      throw NetworkTransportException(
        'Failed to verify file integrity.',
        cause: e,
      );
    } finally {
      handle.close(force: true);
      if (identical(control.activeClient, handle)) {
        control.activeClient = null;
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Outgoing Text Sharing
  // ---------------------------------------------------------------------------

  @override
  Future<void> sendText({
    required TrustedPeer peer,
    required String peerAddress,
    required int peerPort,
    required String text,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      throw const StorageException('Text message cannot be empty.');
    }
    if (utf8.encode(trimmed).length >
        ProtocolConstants.maxTextBodyBytes - 1024) {
      throw const StorageException('Text message exceeds maximum size limit.');
    }

    final local = _getLocalIdentity();
    final handle = PinnedHttpClientFactory.createPinned(
      expectedFingerprint: peer.certFingerprint,
    );
    try {
      const path = '/api/v1/text';
      final uri = Uri(
        scheme: 'https',
        host: peerAddress,
        port: peerPort,
        path: path,
      );
      final bodyBytes = utf8.encode(
        jsonEncode(<String, dynamic>{
          'protocolVersion': ProtocolConstants.protocolVersion,
          'messageId': const Uuid().v4(),
          'senderDeviceId': local.deviceId,
          'senderDisplayName': local.displayName,
          'senderFingerprint': local.fingerprint,
          'text': trimmed,
        }),
      );

      final req = await handle.client.postUrl(uri);
      req.headers.contentType = ContentType.json;
      _attachSignedHeaders(
        req: req,
        local: local,
        method: 'POST',
        path: path,
        bodyBytes: bodyBytes,
      );
      req.add(bodyBytes);

      final res = await req.close().timeout(ProtocolConstants.connectTimeout);
      final mismatch = handle.getMismatchException();
      if (mismatch != null) throw mismatch;
      await utf8.decodeStream(res);

      if (res.statusCode == HttpStatus.forbidden) {
        throw const UntrustedPeerException();
      }
      if (res.statusCode != HttpStatus.ok) {
        throw NetworkTransportException(
          'Sending text failed (HTTP ${res.statusCode}).',
        );
      }
    } on MeshDropException {
      rethrow;
    } catch (e) {
      final mismatch = handle.getMismatchException();
      if (mismatch != null) throw mismatch;
      throw NetworkTransportException('Could not send text message.', cause: e);
    } finally {
      handle.close(force: true);
    }
  }

  // ---------------------------------------------------------------------------
  // Incoming Server Handlers (called by MeshDropServer)
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>> handleIncomingOffer(
    Map<String, dynamic> body,
    SignedRequestAuth auth,
  ) async {
    if (!_isReceiveEnabled()) {
      return <String, dynamic>{
        'statusCode': HttpStatus.serviceUnavailable,
        'error': 'receive_disabled',
      };
    }

    final senderDeviceId = body['senderDeviceId'] as String? ?? '';
    final senderFingerprint = (body['senderFingerprint'] as String? ?? '')
        .toLowerCase();
    final trusted = await _verifySignedPeerRequest(
      auth: auth,
      claimedDeviceId: senderDeviceId,
      claimedFingerprint: senderFingerprint,
    );
    if (trusted == null) {
      return <String, dynamic>{
        'statusCode': HttpStatus.forbidden,
        'error': 'untrusted_peer',
      };
    }

    final transferId = body['transferId'] as String? ?? const Uuid().v4();
    final rawFiles = body['files'];
    if (rawFiles is! List ||
        rawFiles.isEmpty ||
        rawFiles.length > ProtocolConstants.maxFilesPerOffer) {
      return <String, dynamic>{
        'statusCode': HttpStatus.badRequest,
        'error': 'invalid_request',
      };
    }

    final filesMap = <String, TransferFileItem>{};
    for (final entry in rawFiles) {
      if (entry is! Map<String, dynamic>) continue;
      final fileId = entry['fileId'] as String? ?? const Uuid().v4();
      final rawName = entry['name'] as String? ?? 'unnamed_file';
      final sizeBytes = entry['sizeBytes'] as int? ?? -1;
      if (sizeBytes < 0) continue;
      filesMap[fileId] = TransferFileItem(
        fileId: fileId,
        name: FileUtils.sanitizeFilename(rawName),
        sizeBytes: sizeBytes,
        mimeType: entry['mimeType'] as String?,
        status: TransferStatus.pendingApproval,
      );
    }
    if (filesMap.isEmpty) {
      return <String, dynamic>{
        'statusCode': HttpStatus.badRequest,
        'error': 'invalid_request',
      };
    }

    final saveDir = _getSaveDirectory();
    final sessionToken = DeviceIdentityService.generateNonce(bytes: 24);
    final incomingState = _IncomingTransferState(
      transferId: transferId,
      sessionToken: sessionToken,
      senderDeviceId: trusted.deviceId,
      senderDisplayName: trusted.displayName,
      saveDirectory: saveDir,
      files: filesMap,
      startedAt: DateTime.now(),
    );
    _incoming[transferId] = incomingState;

    final session = TransferSession(
      transferId: transferId,
      direction: TransferDirection.receive,
      peerDeviceId: trusted.deviceId,
      peerDisplayName: trusted.displayName,
      files: filesMap.values.toList(),
      status: TransferStatus.pendingApproval,
      startedAt: incomingState.startedAt,
      saveDirectory: saveDir,
    );
    _updateSession(session);

    if (!_offerController.isClosed) {
      _offerController.add(
        IncomingTransferOffer(
          transferId: transferId,
          senderDeviceId: trusted.deviceId,
          senderDisplayName: trusted.displayName,
          files: filesMap.values.toList(),
          saveDirectory: saveDir,
        ),
      );
    }

    final accepted = await incomingState.approvalCompleter.future.timeout(
      ProtocolConstants.transferApprovalTimeout,
      onTimeout: () => false,
    );

    if (!accepted || incomingState.cancelled) {
      _incoming.remove(transferId);
      final rejected = session.copyWith(
        status: incomingState.cancelled
            ? TransferStatus.cancelled
            : TransferStatus.rejected,
        completedAt: DateTime.now(),
      );
      _updateSession(rejected);
      await _database.saveTransferSession(rejected);
      return <String, dynamic>{
        'statusCode': HttpStatus.ok,
        'transferId': transferId,
        'accepted': false,
        'reason': 'declined_by_user',
      };
    }

    incomingState.accepted = true;
    _updateSession(session.copyWith(status: TransferStatus.transferring));
    return <String, dynamic>{
      'statusCode': HttpStatus.ok,
      'transferId': transferId,
      'accepted': true,
      'sessionToken': sessionToken,
    };
  }

  Future<Map<String, dynamic>> handleIncomingFileStream({
    required String transferId,
    required String fileId,
    required String? token,
    required Stream<List<int>> bodyStream,
  }) async {
    final state = _incoming[transferId];
    if (state == null || !state.accepted) {
      return <String, dynamic>{
        'statusCode': HttpStatus.notFound,
        'error': 'transfer_not_found',
      };
    }
    if (state.cancelled) {
      return <String, dynamic>{
        'statusCode': HttpStatus.gone,
        'error': 'cancelled',
      };
    }
    if (token == null || token != state.sessionToken) {
      return <String, dynamic>{
        'statusCode': HttpStatus.forbidden,
        'error': 'invalid_token',
      };
    }

    final item = state.files[fileId];
    if (item == null) {
      return <String, dynamic>{
        'statusCode': HttpStatus.notFound,
        'error': 'file_not_found',
      };
    }

    final saveDir = Directory(state.saveDirectory);
    if (!await saveDir.exists()) {
      await saveDir.create(recursive: true);
    }

    final safeTmpName =
        '.meshdrop-part-${FileUtils.sanitizeFilename(transferId)}-${FileUtils.sanitizeFilename(fileId)}.tmp';
    final tmpPath = p.join(saveDir.path, safeTmpName);
    state.tempPaths[fileId] = tmpPath;

    final tmpFile = File(tmpPath);
    final sink = tmpFile.openWrite();
    final digestSink = AccumulatorSink<crypto.Digest>();
    final shaSink = crypto.sha256.startChunkedConversion(digestSink);

    var received = 0;
    var lastEmitMs = 0;
    try {
      await for (final chunk in bodyStream.timeout(
        ProtocolConstants.streamStallTimeout,
      )) {
        if (state.cancelled) {
          throw const TransferCancelledException();
        }
        if (received + chunk.length > item.sizeBytes) {
          throw const IntegrityVerificationException(
            'Incoming file exceeded declared size.',
          );
        }
        sink.add(chunk);
        shaSink.add(chunk);
        received += chunk.length;
        state.receivedBytesPerFile[fileId] = received;

        final nowMs = DateTime.now().millisecondsSinceEpoch;
        if (nowMs - lastEmitMs >= 100 || received >= item.sizeBytes) {
          lastEmitMs = nowMs;
          _emitIncomingProgress(state);
        }
      }
      await sink.flush();
      await sink.close();
      shaSink.close();

      if (received != item.sizeBytes) {
        await _safeDeleteFile(tmpPath);
        await _failIncomingTransfer(
          state,
          'Incomplete file stream ($received/${item.sizeBytes} bytes).',
        );
        return <String, dynamic>{
          'statusCode': HttpStatus.unprocessableEntity,
          'error': 'integrity_mismatch',
        };
      }

      final digestHex = digestSink.events.single.toString().toLowerCase();
      state.computedHashes[fileId] = digestHex;
      return <String, dynamic>{
        'statusCode': HttpStatus.ok,
        'fileId': fileId,
        'bytesReceived': received,
        'sha256': digestHex,
      };
    } catch (e) {
      try {
        await sink.close();
      } catch (_) {}
      await _safeDeleteFile(tmpPath);
      if (state.cancelled) {
        return <String, dynamic>{
          'statusCode': HttpStatus.gone,
          'error': 'cancelled',
        };
      }
      await _failIncomingTransfer(state, e.toString());
      return <String, dynamic>{
        'statusCode': HttpStatus.internalServerError,
        'error': 'storage_error',
      };
    }
  }

  Future<Map<String, dynamic>> handleIncomingFileVerify({
    required String transferId,
    required String fileId,
    required String? token,
    required String expectedSha256,
  }) async {
    final state = _incoming[transferId];
    if (state == null || token != state.sessionToken) {
      return <String, dynamic>{
        'statusCode': HttpStatus.forbidden,
        'error': 'invalid_token',
      };
    }

    final item = state.files[fileId];
    final tmpPath = state.tempPaths[fileId];
    final computed = state.computedHashes[fileId];
    if (item == null || tmpPath == null || computed == null) {
      return <String, dynamic>{
        'statusCode': HttpStatus.notFound,
        'error': 'file_not_found',
      };
    }

    if (computed != expectedSha256.toLowerCase()) {
      await _safeDeleteFile(tmpPath);
      state.tempPaths.remove(fileId);
      await _failIncomingTransfer(
        state,
        'SHA-256 verification failed for ${item.name}.',
      );
      return <String, dynamic>{
        'statusCode': HttpStatus.unprocessableEntity,
        'error': 'integrity_mismatch',
      };
    }

    final finalPath = await FileUtils.resolveUniquePath(
      state.saveDirectory,
      item.name,
    );
    await File(tmpPath).rename(finalPath);
    state.tempPaths.remove(fileId);
    state.files[fileId] = item.copyWith(
      savedPath: finalPath,
      sha256: computed,
      bytesTransferred: item.sizeBytes,
      status: TransferStatus.completed,
    );

    final allComplete = state.files.values.every(
      (f) => f.status == TransferStatus.completed,
    );
    final totalReceived = state.files.values.fold<int>(
      0,
      (sum, f) => sum + f.bytesTransferred,
    );
    final updated = _sessions[transferId]!.copyWith(
      files: state.files.values.toList(),
      bytesTransferred: totalReceived,
      status: allComplete
          ? TransferStatus.completed
          : TransferStatus.transferring,
      completedAt: allComplete ? DateTime.now() : null,
      bytesPerSecond: allComplete ? 0 : _sessions[transferId]!.bytesPerSecond,
    );
    _updateSession(updated);

    if (allComplete) {
      _incoming.remove(transferId);
      await _database.saveTransferSession(updated);
    }

    return <String, dynamic>{
      'statusCode': HttpStatus.ok,
      'fileId': fileId,
      'status': 'verified',
      'savedName': p.basename(finalPath),
    };
  }

  Future<Map<String, dynamic>> handleIncomingCancel({
    required String transferId,
    required String? token,
  }) async {
    final state = _incoming[transferId];
    if (state == null || (token != null && token != state.sessionToken)) {
      return <String, dynamic>{
        'statusCode': HttpStatus.ok,
        'status': 'ignored',
      };
    }
    await _cancelIncomingState(state);
    return <String, dynamic>{
      'statusCode': HttpStatus.ok,
      'status': 'cancelled',
    };
  }

  Future<Map<String, dynamic>> handleIncomingText(
    Map<String, dynamic> body,
    SignedRequestAuth auth,
  ) async {
    final senderDeviceId = body['senderDeviceId'] as String? ?? '';
    final senderFingerprint = (body['senderFingerprint'] as String? ?? '')
        .toLowerCase();
    final trusted = await _verifySignedPeerRequest(
      auth: auth,
      claimedDeviceId: senderDeviceId,
      claimedFingerprint: senderFingerprint,
    );
    if (trusted == null) {
      return <String, dynamic>{
        'statusCode': HttpStatus.forbidden,
        'error': 'untrusted_peer',
      };
    }

    final text = body['text'];
    if (text is! String || text.trim().isEmpty) {
      return <String, dynamic>{
        'statusCode': HttpStatus.badRequest,
        'error': 'invalid_request',
      };
    }

    final message = IncomingTextMessage(
      messageId: body['messageId'] as String? ?? const Uuid().v4(),
      senderDeviceId: trusted.deviceId,
      senderDisplayName: trusted.displayName,
      text: text,
      receivedAt: DateTime.now(),
    );
    if (!_textController.isClosed) {
      _textController.add(message);
    }
    _log.info('Received secure text snippet from ${trusted.displayName}.');
    return <String, dynamic>{'statusCode': HttpStatus.ok, 'status': 'received'};
  }

  // ---------------------------------------------------------------------------
  // User Decisions & Cancellation
  // ---------------------------------------------------------------------------

  @override
  void respondToOffer(String transferId, {required bool accept}) {
    final state = _incoming[transferId];
    if (state != null && !state.approvalCompleter.isCompleted) {
      state.approvalCompleter.complete(accept);
    }
  }

  @override
  Future<void> cancelTransfer(String transferId) async {
    final out = _outgoing[transferId];
    if (out != null) {
      out.cancelled = true;
      out.activeClient?.close(force: true);
      if (out.peerAddress != null &&
          out.peerPort != null &&
          out.peerFingerprint != null &&
          out.sessionToken != null) {
        await _notifyRemoteCancel(
          address: out.peerAddress!,
          port: out.peerPort!,
          fingerprint: out.peerFingerprint!,
          transferId: transferId,
          token: out.sessionToken!,
        );
      }
      return;
    }

    final inc = _incoming[transferId];
    if (inc != null) {
      await _cancelIncomingState(inc);
    }
  }

  Future<void> _notifyRemoteCancel({
    required String address,
    required int port,
    required String fingerprint,
    required String transferId,
    required String token,
  }) async {
    final handle = PinnedHttpClientFactory.createPinned(
      expectedFingerprint: fingerprint,
      connectionTimeout: const Duration(seconds: 3),
    );
    try {
      final uri = Uri(
        scheme: 'https',
        host: address,
        port: port,
        path: '/api/v1/transfers/$transferId/cancel',
      );
      final req = await handle.client.postUrl(uri);
      req.headers.set(ProtocolConstants.transferTokenHeader, token);
      final res = await req.close().timeout(const Duration(seconds: 3));
      await res.drain<void>();
    } catch (_) {
      // Best-effort remote notification.
    } finally {
      handle.close(force: true);
    }
  }

  Future<void> _cancelIncomingState(_IncomingTransferState state) async {
    state.cancelled = true;
    if (!state.approvalCompleter.isCompleted) {
      state.approvalCompleter.complete(false);
    }
    for (final tmpPath in state.tempPaths.values.toList()) {
      await _safeDeleteFile(tmpPath);
    }
    state.tempPaths.clear();
    _incoming.remove(state.transferId);

    final existing = _sessions[state.transferId];
    if (existing != null && !existing.status.isTerminal) {
      final updated = existing.copyWith(
        status: TransferStatus.cancelled,
        completedAt: DateTime.now(),
        bytesPerSecond: 0,
      );
      _updateSession(updated);
      await _database.saveTransferSession(updated);
    }
  }

  Future<void> _failIncomingTransfer(
    _IncomingTransferState state,
    String reason,
  ) async {
    for (final tmpPath in state.tempPaths.values.toList()) {
      await _safeDeleteFile(tmpPath);
    }
    state.tempPaths.clear();
    _incoming.remove(state.transferId);

    final existing = _sessions[state.transferId];
    if (existing != null && !existing.status.isTerminal) {
      final updated = existing.copyWith(
        status: TransferStatus.failed,
        completedAt: DateTime.now(),
        bytesPerSecond: 0,
        errorMessage: reason,
      );
      _updateSession(updated);
      await _database.saveTransferSession(updated);
    }
  }

  void _emitIncomingProgress(_IncomingTransferState state) {
    final totalReceived = state.receivedBytesPerFile.values.fold<int>(
      0,
      (sum, v) => sum + v,
    );
    final elapsedSec =
        DateTime.now().difference(state.startedAt).inMilliseconds / 1000.0;
    final speed = elapsedSec > 0.05 ? totalReceived / elapsedSec : 0.0;

    final updatedFiles = state.files.values
        .map(
          (f) => f.copyWith(
            bytesTransferred:
                state.receivedBytesPerFile[f.fileId] ?? f.bytesTransferred,
            status: f.status == TransferStatus.completed
                ? TransferStatus.completed
                : TransferStatus.transferring,
          ),
        )
        .toList();

    final existing = _sessions[state.transferId];
    if (existing != null) {
      _updateSession(
        existing.copyWith(
          files: updatedFiles,
          bytesTransferred: totalReceived,
          bytesPerSecond: speed,
        ),
      );
    }
  }

  void _updateSession(TransferSession session) {
    _sessions[session.transferId] = session;
    if (!_activeController.isClosed) {
      _activeController.add(activeTransfers);
    }
  }

  Future<void> _safeDeleteFile(String path) async {
    try {
      final f = File(path);
      if (await f.exists()) {
        await f.delete();
      }
    } catch (_) {
      // Ignore cleanup errors.
    }
  }

  @override
  Future<void> dispose() async {
    for (final id in _outgoing.keys.toList()) {
      await cancelTransfer(id);
    }
    for (final id in _incoming.keys.toList()) {
      await cancelTransfer(id);
    }
    await _activeController.close();
    await _offerController.close();
    await _textController.close();
  }
}
