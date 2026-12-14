import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:meshdrop/core/capabilities/capability_registry.dart';
import 'package:meshdrop/core/constants/protocol_constants.dart';
import 'package:meshdrop/core/logging/app_logger.dart';
import 'package:meshdrop/core/networking/discovery/udp_discovery_service.dart';
import 'package:meshdrop/core/networking/pinned_http_client.dart';
import 'package:meshdrop/core/security/device_identity_service.dart';
import 'package:meshdrop/core/storage/app_database.dart';
import 'package:meshdrop/shared/models/companion_models.dart';
import 'package:meshdrop/shared/models/peer_models.dart';

/// Result summary of an incremental peer-to-peer sync exchange.
class SyncExchangeSummary {
  const SyncExchangeSummary({
    required this.applied,
    required this.conflicts,
    required this.sent,
  });

  final int applied;
  final int conflicts;
  final int sent;
}

/// Phase 8: Offline-first peer-to-peer incremental synchronization engine.
///
/// Uses MeshDrop's existing pinned TLS + ECDSA-SHA256 signed HTTP protocol
/// (`POST /api/v1/sync/exchange`), gated strictly by per-peer
/// `productivity_sync_v1` authorization.
class OfflineSyncService {
  OfflineSyncService({
    required AppDatabase database,
    required UdpDiscoveryService discoveryService,
    required this._getLocalIdentity,
    this._onRemindersSynced,
  }) : _db = database,
       _discovery = discoveryService;

  static final _log = AppLogger.of('OfflineSync');

  final AppDatabase _db;
  final UdpDiscoveryService _discovery;
  final LocalDeviceIdentity Function() _getLocalIdentity;
  final Future<void> Function()? _onRemindersSynced;

  final Map<String, DateTime> _seenNonces = <String, DateTime>{};
  final Map<String, int> _retryBackoffSeconds = <String, int>{};
  final Map<String, DateTime> _nextRetryAfter = <String, DateTime>{};
  final Set<String> _previouslyOnlinePeers = <String>{};

  StreamSubscription<DiscoveryState>? _discoverySub;
  Timer? _periodicTimer;
  bool _running = false;
  bool _syncInFlight = false;

  Future<void> start() async {
    if (_running) return;
    _running = true;

    _discoverySub = _discovery.stateStream.listen((state) {
      final onlineIds = state.peers.map((p) => p.deviceId).toSet();
      final newlyOnline = onlineIds.difference(_previouslyOnlinePeers);
      _previouslyOnlinePeers
        ..clear()
        ..addAll(onlineIds);
      if (newlyOnline.isNotEmpty) {
        unawaited(syncAllPeers(respectBackoff: false));
      }
    });

    _periodicTimer = Timer.periodic(const Duration(seconds: 45), (_) {
      unawaited(syncAllPeers(respectBackoff: true));
    });
  }

  Future<void> stop() async {
    _running = false;
    await _discoverySub?.cancel();
    _discoverySub = null;
    _periodicTimer?.cancel();
    _periodicTimer = null;
  }

  Future<void> dispose() => stop();

  Future<void> syncAllPeers({bool respectBackoff = false}) async {
    if (_syncInFlight) return;
    _syncInFlight = true;
    try {
      final trusted = await _db.getTrustedDevices();
      final discovered = _discovery.currentState.peers;
      final now = DateTime.now();

      for (final peer in trusted) {
        final allowed = await _db.isPeerPermissionEnabled(
          peer.deviceId,
          CapabilityRegistry.productivitySyncV1,
        );
        if (!allowed) continue;

        if (respectBackoff) {
          final nextRetry = _nextRetryAfter[peer.deviceId];
          if (nextRetry != null && now.isBefore(nextRetry)) continue;
        }

        final live = discovered
            .where((d) => d.deviceId == peer.deviceId)
            .firstOrNull;
        final addr = live?.address ?? peer.lastAddress;
        final port = live?.port ?? peer.lastPort;
        if (addr == null || port == null) continue;

        try {
          await syncWithPeer(peer: peer, address: addr, port: port);
          _retryBackoffSeconds.remove(peer.deviceId);
          _nextRetryAfter.remove(peer.deviceId);
        } catch (e) {
          final nextSec = ((_retryBackoffSeconds[peer.deviceId] ?? 15) * 2)
              .clamp(15, 300);
          _retryBackoffSeconds[peer.deviceId] = nextSec;
          _nextRetryAfter[peer.deviceId] = DateTime.now().add(
            Duration(seconds: nextSec),
          );
          _log.fine('Sync with ${peer.displayName} deferred (${nextSec}s): $e');
        }
      }
    } finally {
      _syncInFlight = false;
    }
  }

  Future<SyncExchangeSummary> syncWithPeer({
    required TrustedPeer peer,
    required String address,
    required int port,
  }) async {
    final peerState = await _db.getSyncPeerState(peer.deviceId);
    final sinceMs = peerState?.lastSentAtMs ?? 0;
    final lastReceivedMs = peerState?.lastReceivedAtMs ?? 0;

    final outgoing = await collectRecordsUpdatedSince(sinceMs);
    final body = jsonEncode({
      'protocolVersion': ProtocolConstants.protocolVersion,
      'sinceMs': lastReceivedMs,
      'records': outgoing,
    });
    final bodyBytes = utf8.encode(body);

    final local = _getLocalIdentity();
    final handle = PinnedHttpClientFactory.createPinned(
      expectedFingerprint: peer.certFingerprint,
    );
    try {
      final uri = Uri(
        scheme: 'https',
        host: address,
        port: port,
        path: '/api/v1/sync/exchange',
      );
      final req = await handle.client
          .postUrl(uri)
          .timeout(ProtocolConstants.connectTimeout);
      req.headers.contentType = ContentType.json;

      final ts = DateTime.now().toUtc().millisecondsSinceEpoch.toString();
      final nonce = DeviceIdentityService.generateNonce();
      final bodySha = DeviceIdentityService.computeBodySha256(bodyBytes);
      final material = DeviceIdentityService.buildAuthSignatureMaterial(
        method: 'POST',
        path: '/api/v1/sync/exchange',
        timestampMs: ts,
        nonce: nonce,
        bodySha256: bodySha,
      );
      final sig = DeviceIdentityService.signPayload(local, material);
      req.headers.set(ProtocolConstants.authDeviceIdHeader, local.deviceId);
      req.headers.set(ProtocolConstants.authTimestampHeader, ts);
      req.headers.set(ProtocolConstants.authNonceHeader, nonce);
      req.headers.set(ProtocolConstants.authSignatureHeader, sig);
      req.add(bodyBytes);

      final res = await req.close().timeout(ProtocolConstants.connectTimeout);
      if (handle.getMismatchException() != null) {
        throw handle.getMismatchException()!;
      }
      final rawBody = await utf8.decodeStream(res);
      if (res.statusCode == HttpStatus.forbidden) {
        await _db.upsertSyncPeerState(
          peerDeviceId: peer.deviceId,
          lastSentAtMs: sinceMs,
          lastReceivedAtMs: lastReceivedMs,
          lastStatus: 'permission_denied',
        );
        return const SyncExchangeSummary(applied: 0, conflicts: 0, sent: 0);
      }
      if (res.statusCode != HttpStatus.ok) {
        throw HttpException('Sync exchange failed (${res.statusCode})');
      }

      final payload = jsonDecode(rawBody) as Map<String, dynamic>;
      final incoming = ((payload['records'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .toList();
      final result = await applyRemoteRecords(
        peerDeviceId: peer.deviceId,
        records: incoming,
      );

      final maxSentMs = outgoing.fold<int>(
        sinceMs,
        (prev, r) => ((r['updatedAtMs'] as num?)?.toInt() ?? 0) > prev
            ? (r['updatedAtMs'] as num).toInt()
            : prev,
      );
      final maxRecvMs = incoming.fold<int>(
        lastReceivedMs,
        (prev, r) => ((r['updatedAtMs'] as num?)?.toInt() ?? 0) > prev
            ? (r['updatedAtMs'] as num).toInt()
            : prev,
      );

      await _db.upsertSyncPeerState(
        peerDeviceId: peer.deviceId,
        lastSentAtMs: maxSentMs,
        lastReceivedAtMs: maxRecvMs,
        lastStatus: result.$2 > 0
            ? 'synced (${result.$2} conflict${result.$2 == 1 ? '' : 's'})'
            : 'synced',
      );

      if (result.$1 > 0 && _onRemindersSynced != null) {
        await _onRemindersSynced();
      }
      return SyncExchangeSummary(
        applied: result.$1,
        conflicts: result.$2,
        sent: outgoing.length,
      );
    } finally {
      handle.close(force: true);
    }
  }

  Future<void> handleSyncExchangeRequest(HttpRequest request) async {
    final bodyBytes = await _readBodyBytes(request);
    final peer = await _authenticateRequest(request, bodyBytes);
    if (peer == null) return;

    final allowed = await _db.isPeerPermissionEnabled(
      peer.deviceId,
      CapabilityRegistry.productivitySyncV1,
    );
    if (!allowed) {
      await _writeJson(request.response, HttpStatus.forbidden, {
        'error': 'permission_denied',
        'message': 'Offline productivity sync is disabled for this peer.',
      });
      return;
    }

    final payload = jsonDecode(utf8.decode(bodyBytes)) as Map<String, dynamic>;
    final peerSinceMs = (payload['sinceMs'] as num?)?.toInt() ?? 0;
    final incoming = ((payload['records'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();

    final outgoing = await collectRecordsUpdatedSince(peerSinceMs);
    final applied = await applyRemoteRecords(
      peerDeviceId: peer.deviceId,
      records: incoming,
    );

    if (applied.$1 > 0 && _onRemindersSynced != null) {
      await _onRemindersSynced();
    }

    final prev = await _db.getSyncPeerState(peer.deviceId);
    final maxRecvMs = incoming.fold<int>(
      prev?.lastReceivedAtMs ?? 0,
      (p, r) => ((r['updatedAtMs'] as num?)?.toInt() ?? 0) > p
          ? (r['updatedAtMs'] as num).toInt()
          : p,
    );
    final maxSentMs = outgoing.fold<int>(
      prev?.lastSentAtMs ?? 0,
      (p, r) => ((r['updatedAtMs'] as num?)?.toInt() ?? 0) > p
          ? (r['updatedAtMs'] as num).toInt()
          : p,
    );

    await _db.upsertSyncPeerState(
      peerDeviceId: peer.deviceId,
      lastSentAtMs: maxSentMs,
      lastReceivedAtMs: maxRecvMs,
      lastStatus: applied.$2 > 0
          ? 'synced (${applied.$2} conflict${applied.$2 == 1 ? '' : 's'})'
          : 'synced',
    );

    await _writeJson(request.response, HttpStatus.ok, {
      'protocolVersion': ProtocolConstants.protocolVersion,
      'applied': applied.$1,
      'conflicts': applied.$2,
      'records': outgoing,
    });
  }

  Future<List<Map<String, dynamic>>> collectRecordsUpdatedSince(
    int sinceMs,
  ) async {
    final records = <Map<String, dynamic>>[];

    for (final t in await _db.getAllTasks(includeDeleted: true)) {
      final ms = t.updatedAt.toUtc().millisecondsSinceEpoch;
      if (ms >= sinceMs) {
        records.add({
          'entityType': 'task',
          'entityId': t.id,
          'version': t.version,
          'updatedAtMs': ms,
          'data': t.toJson(),
        });
      }
    }
    for (final g in await _db.getAllGoals(includeDeleted: true)) {
      final ms = g.updatedAt.toUtc().millisecondsSinceEpoch;
      if (ms >= sinceMs) {
        records.add({
          'entityType': 'goal',
          'entityId': g.id,
          'version': g.version,
          'updatedAtMs': ms,
          'data': g.toJson(),
        });
      }
    }
    for (final h in await _db.getAllHabits(includeDeleted: true)) {
      final ms = h.updatedAt.toUtc().millisecondsSinceEpoch;
      if (ms >= sinceMs) {
        records.add({
          'entityType': 'habit',
          'entityId': h.id,
          'version': h.version,
          'updatedAtMs': ms,
          'data': h.toJson(),
        });
      }
    }
    for (final n in await _db.getAllNotes(includeDeleted: true)) {
      final ms = n.updatedAt.toUtc().millisecondsSinceEpoch;
      if (ms >= sinceMs) {
        records.add({
          'entityType': 'note',
          'entityId': n.id,
          'version': n.version,
          'updatedAtMs': ms,
          'data': n.toJson(),
        });
      }
    }
    for (final c in await _db.getAllCountdowns(includeDeleted: true)) {
      final ms = c.updatedAt.toUtc().millisecondsSinceEpoch;
      if (ms >= sinceMs) {
        records.add({
          'entityType': 'countdown',
          'entityId': c.id,
          'version': c.version,
          'updatedAtMs': ms,
          'data': c.toJson(),
        });
      }
    }
    for (final r in await _db.getAllReminders(includeDeleted: true)) {
      if (r.deviceOnly) continue;
      final ms = r.updatedAt.toUtc().millisecondsSinceEpoch;
      if (ms >= sinceMs) {
        records.add({
          'entityType': 'reminder',
          'entityId': r.id,
          'version': r.version,
          'updatedAtMs': ms,
          'data': r.toJson(),
        });
      }
    }
    return records;
  }

  Future<(int, int)> applyRemoteRecords({
    required String peerDeviceId,
    required List<Map<String, dynamic>> records,
  }) async {
    var applied = 0;
    var conflicts = 0;

    for (final rec in records) {
      final type = rec['entityType']?.toString() ?? '';
      final data = rec['data'];
      if (data is! Map<String, dynamic>) continue;

      switch (type) {
        case 'task':
          final remote = TaskItem.fromJson(data);
          final local = await _db.getTaskById(remote.id);
          final outcome = await _resolveAndApply(
            peerDeviceId: peerDeviceId,
            entityType: 'task',
            entityId: remote.id,
            localVersion: local?.version,
            localUpdatedMs: local?.updatedAt.toUtc().millisecondsSinceEpoch,
            localJson: local == null ? null : jsonEncode(local.toJson()),
            remoteVersion: remote.version,
            remoteUpdatedMs: remote.updatedAt.toUtc().millisecondsSinceEpoch,
            remoteJson: jsonEncode(remote.toJson()),
            applyRemote: () => _db.upsertTask(remote, recordOutbox: false),
          );
          if (outcome.$1) applied++;
          if (outcome.$2) conflicts++;
        case 'goal':
          final remote = GoalItem.fromJson(data);
          final local = await _db.getGoalById(remote.id);
          final outcome = await _resolveAndApply(
            peerDeviceId: peerDeviceId,
            entityType: 'goal',
            entityId: remote.id,
            localVersion: local?.version,
            localUpdatedMs: local?.updatedAt.toUtc().millisecondsSinceEpoch,
            localJson: local == null ? null : jsonEncode(local.toJson()),
            remoteVersion: remote.version,
            remoteUpdatedMs: remote.updatedAt.toUtc().millisecondsSinceEpoch,
            remoteJson: jsonEncode(remote.toJson()),
            applyRemote: () => _db.upsertGoal(remote, recordOutbox: false),
          );
          if (outcome.$1) applied++;
          if (outcome.$2) conflicts++;
        case 'habit':
          final remote = HabitItem.fromJson(data);
          final local = await _db.getHabitById(remote.id);
          if (local != null) {
            final mergedDates = <String>{
              ...local.completedDatesIso,
              ...remote.completedDatesIso,
            }.toList()..sort();
            final winner = remote.updatedAt.isAfter(local.updatedAt)
                ? remote
                : local;
            final merged = winner.copyWith(
              completedDatesIso: mergedDates,
              version: (local.version > remote.version
                  ? local.version
                  : remote.version),
            );
            if (jsonEncode(merged.toJson()) != jsonEncode(local.toJson())) {
              await _db.upsertHabit(merged, recordOutbox: false);
              applied++;
            }
          } else {
            await _db.upsertHabit(remote, recordOutbox: false);
            applied++;
          }
        case 'note':
          final remote = NoteItem.fromJson(data);
          final local = await _db.getNoteById(remote.id);
          final outcome = await _resolveAndApply(
            peerDeviceId: peerDeviceId,
            entityType: 'note',
            entityId: remote.id,
            localVersion: local?.version,
            localUpdatedMs: local?.updatedAt.toUtc().millisecondsSinceEpoch,
            localJson: local == null ? null : jsonEncode(local.toJson()),
            remoteVersion: remote.version,
            remoteUpdatedMs: remote.updatedAt.toUtc().millisecondsSinceEpoch,
            remoteJson: jsonEncode(remote.toJson()),
            applyRemote: () => _db.upsertNote(remote, recordOutbox: false),
          );
          if (outcome.$1) applied++;
          if (outcome.$2) conflicts++;
        case 'countdown':
          final remote = CountdownModel.fromJson(data);
          final local = await _db.getCountdownById(remote.id);
          final outcome = await _resolveAndApply(
            peerDeviceId: peerDeviceId,
            entityType: 'countdown',
            entityId: remote.id,
            localVersion: local?.version,
            localUpdatedMs: local?.updatedAt.toUtc().millisecondsSinceEpoch,
            localJson: local == null ? null : jsonEncode(local.toJson()),
            remoteVersion: remote.version,
            remoteUpdatedMs: remote.updatedAt.toUtc().millisecondsSinceEpoch,
            remoteJson: jsonEncode(remote.toJson()),
            applyRemote: () => _db.upsertCountdown(remote, recordOutbox: false),
          );
          if (outcome.$1) applied++;
          if (outcome.$2) conflicts++;
        case 'reminder':
          final remote = ReminderItem.fromJson(data);
          if (remote.deviceOnly) continue;
          final local = await _db.getReminderById(remote.id);
          final outcome = await _resolveAndApply(
            peerDeviceId: peerDeviceId,
            entityType: 'reminder',
            entityId: remote.id,
            localVersion: local?.version,
            localUpdatedMs: local?.updatedAt.toUtc().millisecondsSinceEpoch,
            localJson: local == null ? null : jsonEncode(local.toJson()),
            remoteVersion: remote.version,
            remoteUpdatedMs: remote.updatedAt.toUtc().millisecondsSinceEpoch,
            remoteJson: jsonEncode(remote.toJson()),
            applyRemote: () => _db.upsertReminder(remote, recordOutbox: false),
          );
          if (outcome.$1) applied++;
          if (outcome.$2) conflicts++;
      }
    }

    return (applied, conflicts);
  }

  Future<(bool, bool)> _resolveAndApply({
    required String peerDeviceId,
    required String entityType,
    required String entityId,
    required int? localVersion,
    required int? localUpdatedMs,
    required String? localJson,
    required int remoteVersion,
    required int remoteUpdatedMs,
    required String remoteJson,
    required Future<void> Function() applyRemote,
  }) async {
    if (localVersion == null || localUpdatedMs == null || localJson == null) {
      await applyRemote();
      return (true, false);
    }
    if (localJson == remoteJson) {
      return (false, false);
    }

    if (localVersion == remoteVersion) {
      await _db.recordSyncConflict(
        entityType: entityType,
        entityId: entityId,
        peerDeviceId: peerDeviceId,
        localJson: localJson,
        remoteJson: remoteJson,
      );
      if (remoteUpdatedMs > localUpdatedMs) {
        await applyRemote();
        return (true, true);
      }
      return (false, true);
    }

    if (remoteVersion > localVersion) {
      await applyRemote();
      return (true, false);
    }

    return (false, false);
  }

  Future<void> resolveConflict(
    SyncConflictItem conflict, {
    required bool keepRemote,
  }) async {
    final chosen = jsonDecode(
      keepRemote ? conflict.remoteJson : conflict.localJson,
    ) as Map<String, dynamic>;
    final now = DateTime.now();
    switch (conflict.entityType) {
      case 'task':
        final t = TaskItem.fromJson(chosen);
        await _db.upsertTask(
          t.copyWith(updatedAt: now, version: t.version + 1),
        );
      case 'goal':
        final g = GoalItem.fromJson(chosen);
        await _db.upsertGoal(
          g.copyWith(updatedAt: now, version: g.version + 1),
        );
      case 'note':
        final n = NoteItem.fromJson(chosen);
        await _db.upsertNote(
          n.copyWith(updatedAt: now, version: n.version + 1),
        );
      case 'countdown':
        final c = CountdownModel.fromJson(chosen);
        await _db.upsertCountdown(
          CountdownModel(
            id: c.id,
            title: c.title,
            targetAt: c.targetAt,
            updatedAt: now,
            version: c.version + 1,
            deletedAt: c.deletedAt,
          ),
        );
      case 'reminder':
        final r = ReminderItem.fromJson(chosen);
        await _db.upsertReminder(
          r.copyWith(updatedAt: now, version: r.version + 1),
        );
    }
    await _db.markConflictResolved(conflict.id);
  }

  Future<List<int>> _readBodyBytes(HttpRequest request) async {
    final chunks = <int>[];
    await for (final chunk in request) {
      chunks.addAll(chunk);
      if (chunks.length > 2 * 1024 * 1024) {
        throw const FormatException('Sync payload exceeds 2 MiB limit.');
      }
    }
    return chunks;
  }

  Future<TrustedPeer?> _authenticateRequest(
    HttpRequest request,
    List<int> bodyBytes,
  ) async {
    final deviceId = request.headers.value(
      ProtocolConstants.authDeviceIdHeader,
    );
    final tsRaw = request.headers.value(ProtocolConstants.authTimestampHeader);
    final nonce = request.headers.value(ProtocolConstants.authNonceHeader);
    final sig = request.headers.value(ProtocolConstants.authSignatureHeader);

    if (deviceId == null ||
        tsRaw == null ||
        nonce == null ||
        nonce.length < 16 ||
        sig == null) {
      await _writeJson(request.response, HttpStatus.forbidden, {
        'error': 'missing_signature',
      });
      return null;
    }

    final tsMs = int.tryParse(tsRaw);
    if (tsMs == null) {
      await _writeJson(request.response, HttpStatus.forbidden, {
        'error': 'invalid_timestamp',
      });
      return null;
    }
    final reqTime = DateTime.fromMillisecondsSinceEpoch(tsMs, isUtc: true);
    final nowUtc = DateTime.now().toUtc();
    if (nowUtc.difference(reqTime).abs() >
        ProtocolConstants.maxRequestClockSkew) {
      await _writeJson(request.response, HttpStatus.forbidden, {
        'error': 'timestamp_skew',
      });
      return null;
    }
    final cutoff = nowUtc.subtract(ProtocolConstants.maxRequestClockSkew);
    _seenNonces.removeWhere((_, seen) => seen.isBefore(cutoff));
    final nonceKey = '$deviceId:$nonce';
    if (_seenNonces.containsKey(nonceKey)) {
      await _writeJson(request.response, HttpStatus.forbidden, {
        'error': 'replayed_nonce',
      });
      return null;
    }

    final peer = await _db.getTrustedDevice(deviceId);
    if (peer == null || peer.certPem == null) {
      await _writeJson(request.response, HttpStatus.forbidden, {
        'error': 'untrusted_peer',
      });
      return null;
    }

    final bodySha = DeviceIdentityService.computeBodySha256(bodyBytes);
    final material = DeviceIdentityService.buildAuthSignatureMaterial(
      method: request.method,
      path: request.uri.path,
      timestampMs: tsRaw,
      nonce: nonce,
      bodySha256: bodySha,
    );
    final valid = DeviceIdentityService.verifyPayloadWithCertPem(
      certPem: peer.certPem!,
      expectedFingerprint: peer.certFingerprint,
      payload: material,
      signatureBase64: sig,
    );
    if (!valid) {
      await _writeJson(request.response, HttpStatus.forbidden, {
        'error': 'invalid_signature',
      });
      return null;
    }
    _seenNonces[nonceKey] = nowUtc;
    return peer;
  }

  Future<void> _writeJson(
    HttpResponse response,
    int statusCode,
    Map<String, dynamic> body,
  ) async {
    response.statusCode = statusCode;
    response.headers.contentType = ContentType.json;
    response.write(jsonEncode(body));
    await response.close();
  }
}
