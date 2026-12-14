import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:meshdrop/core/capabilities/capability_registry.dart';
import 'package:meshdrop/core/constants/protocol_constants.dart';
import 'package:meshdrop/core/logging/app_logger.dart';
import 'package:meshdrop/core/networking/dart_transfer_engine.dart';
import 'package:meshdrop/core/networking/discovery/udp_discovery_service.dart';
import 'package:meshdrop/core/networking/pinned_http_client.dart';
import 'package:meshdrop/core/platform/platform_service.dart';
import 'package:meshdrop/core/security/device_identity_service.dart';
import 'package:meshdrop/core/storage/app_database.dart';
import 'package:meshdrop/core/telemetry/linux_telemetry_collector.dart';
import 'package:meshdrop/core/wellbeing/activity_merger.dart';
import 'package:meshdrop/core/wellbeing/linux_activity_tracker.dart';
import 'package:meshdrop/shared/models/ecosystem_models.dart';
import 'package:meshdrop/shared/models/peer_models.dart';

/// Combined reactive state for Phase 4 Telemetry and Phase 5 Wellbeing/Health.
class EcosystemState {
  const EcosystemState({
    this.localTelemetry,
    this.remoteTelemetry = const <String, DeviceTelemetry>{},
    this.localWellbeing,
    this.remoteWellbeing = const <String, WellbeingSnapshot>{},
    this.localHealth,
    this.remoteHealth = const <String, HealthSnapshot>{},
    this.remotePermissionDenied = const <String, Set<String>>{},
    this.lowBatteryAlerts = const <String>[],
    this.dailyStepGoal = 8000,
    this.dailyScreenGoalMinutes = 240,
    this.lastSyncedAt,
  });

  final DeviceTelemetry? localTelemetry;
  final Map<String, DeviceTelemetry> remoteTelemetry;
  final WellbeingSnapshot? localWellbeing;
  final Map<String, WellbeingSnapshot> remoteWellbeing;
  final HealthSnapshot? localHealth;
  final Map<String, HealthSnapshot> remoteHealth;
  final Map<String, Set<String>> remotePermissionDenied;
  final List<String> lowBatteryAlerts;
  final int dailyStepGoal;
  final int dailyScreenGoalMinutes;
  final DateTime? lastSyncedAt;

  /// Overlap-aware merged cross-device screen time across local + authorized peers.
  MergedCrossDeviceActivity get mergedActivity {
    final snaps = <WellbeingSnapshot>[
      if (localWellbeing != null && localWellbeing!.permissionGranted)
        localWellbeing!,
      ...remoteWellbeing.values.where((s) => s.permissionGranted),
    ];
    return ActivityIntervalMerger.mergeSnapshots(snaps);
  }

  /// Best available health snapshot (local Android phone or authorized remote phone).
  HealthSnapshot? get primaryHealth {
    if (localHealth != null && localHealth!.permissionGranted) {
      return localHealth;
    }
    for (final h in remoteHealth.values) {
      if (h.permissionGranted) return h;
    }
    return localHealth ?? remoteHealth.values.firstOrNull;
  }

  EcosystemState copyWith({
    DeviceTelemetry? localTelemetry,
    Map<String, DeviceTelemetry>? remoteTelemetry,
    WellbeingSnapshot? localWellbeing,
    Map<String, WellbeingSnapshot>? remoteWellbeing,
    HealthSnapshot? localHealth,
    Map<String, HealthSnapshot>? remoteHealth,
    Map<String, Set<String>>? remotePermissionDenied,
    List<String>? lowBatteryAlerts,
    int? dailyStepGoal,
    int? dailyScreenGoalMinutes,
    DateTime? lastSyncedAt,
  }) {
    return EcosystemState(
      localTelemetry: localTelemetry ?? this.localTelemetry,
      remoteTelemetry: remoteTelemetry ?? this.remoteTelemetry,
      localWellbeing: localWellbeing ?? this.localWellbeing,
      remoteWellbeing: remoteWellbeing ?? this.remoteWellbeing,
      localHealth: localHealth ?? this.localHealth,
      remoteHealth: remoteHealth ?? this.remoteHealth,
      remotePermissionDenied:
          remotePermissionDenied ?? this.remotePermissionDenied,
      lowBatteryAlerts: lowBatteryAlerts ?? this.lowBatteryAlerts,
      dailyStepGoal: dailyStepGoal ?? this.dailyStepGoal,
      dailyScreenGoalMinutes:
          dailyScreenGoalMinutes ?? this.dailyScreenGoalMinutes,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
    );
  }
}

/// Manages Phase 4 Device Monitoring and Phase 5 Digital Wellbeing & Health
/// collection, local Drift persistence, strict per-device permission checks,
/// and authenticated LAN HTTPS synchronization between paired peers.
class EcosystemSyncService {
  EcosystemSyncService({
    required this._database,
    required this._platformService,
    required this._discoveryService,
    required this._getLocalIdentity,
  }) {
    _linuxActivity = LinuxActivityTracker(getLocalIdentity: _getLocalIdentity);
  }

  static final _log = AppLogger.of('Ecosystem');
  static const String _prefStepGoal = 'daily_step_goal';
  static const String _prefScreenGoalMin = 'daily_screen_goal_minutes';

  final AppDatabase _database;
  final PlatformService _platformService;
  final UdpDiscoveryService _discoveryService;
  final LocalDeviceIdentity Function() _getLocalIdentity;

  final LinuxTelemetryCollector _linuxTelemetry = LinuxTelemetryCollector();
  late final LinuxActivityTracker _linuxActivity;
  final Map<String, DateTime> _seenNonces = <String, DateTime>{};

  final StreamController<EcosystemState> _stateController =
      StreamController<EcosystemState>.broadcast();

  EcosystemState _state = const EcosystemState();
  Timer? _syncTimer;
  StreamSubscription<LiveStepUpdate>? _stepSub;
  bool _running = false;
  bool _refreshInFlight = false;

  EcosystemState get currentState => _state;
  Stream<EcosystemState> get stateStream => _stateController.stream;

  Future<void> start() async {
    if (_running) return;
    _running = true;
    _linuxActivity.start();

    final stepGoalRaw = await _database.getPreference(_prefStepGoal);
    final screenGoalRaw = await _database.getPreference(_prefScreenGoalMin);
    _emit(
      _state.copyWith(
        dailyStepGoal: int.tryParse(stepGoalRaw ?? '') ?? 8000,
        dailyScreenGoalMinutes: int.tryParse(screenGoalRaw ?? '') ?? 240,
      ),
    );

    unawaited(_stepSub?.cancel());
    _stepSub = _platformService.liveStepStream.listen(_handleLiveStepUpdate);

    unawaited(refreshAll());
    _syncTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      unawaited(refreshAll());
    });
  }

  void _handleLiveStepUpdate(LiveStepUpdate update) {
    final identity = _getLocalIdentity();
    final existing = _state.localHealth;
    final nextSteps = update.todaySteps;
    final updatedWeekly = <DailyStepsPoint>[
      ...(existing?.weeklySteps ?? const <DailyStepsPoint>[]).where(
        (p) => p.dateIso != update.dateIso,
      ),
      DailyStepsPoint(
        dateIso: update.dateIso,
        steps: nextSteps,
        distanceMeters: update.todayDistanceMeters,
      ),
    ];
    final nextHealth = HealthSnapshot(
      deviceId: identity.deviceId,
      deviceName: identity.displayName,
      source: 'step_counter_sensor',
      healthConnectAvailable: existing?.healthConnectAvailable ?? true,
      permissionGranted: true,
      todaySteps: nextSteps,
      dailyStepGoal: _state.dailyStepGoal,
      todayDistanceMeters: update.todayDistanceMeters,
      weeklySteps: updatedWeekly,
      capturedAt: DateTime.now(),
    );
    _emit(_state.copyWith(localHealth: nextHealth));
    unawaited(_persistHealth(nextHealth));
  }

  Future<void> stop() async {
    _running = false;
    _syncTimer?.cancel();
    _syncTimer = null;
    await _stepSub?.cancel();
    _stepSub = null;
    _linuxActivity.stop();
  }

  Future<void> setDailyStepGoal(int goal) async {
    if (goal < 500 || goal > 100000) return;
    await _database.setPreference(_prefStepGoal, goal.toString());
    _emit(_state.copyWith(dailyStepGoal: goal));
    unawaited(refreshAll());
  }

  Future<void> setDailyScreenGoalMinutes(int minutes) async {
    if (minutes < 15 || minutes > 1440) return;
    await _database.setPreference(_prefScreenGoalMin, minutes.toString());
    _emit(_state.copyWith(dailyScreenGoalMinutes: minutes));
  }

  /// Refreshes local telemetry/wellbeing/health and polls all online paired peers.
  Future<void> refreshAll() async {
    if (_refreshInFlight) return;
    _refreshInFlight = true;
    try {
      final localTel = await collectLocalTelemetry();
      final localWb = await collectLocalWellbeing();
      final localHealth = await collectLocalHealth();

      final trustedPeers = await _database.getTrustedDevices();
      final discovered = _discoveryService.currentState.peers;

      final remoteTel = Map<String, DeviceTelemetry>.from(
        _state.remoteTelemetry,
      );
      final remoteWb = Map<String, WellbeingSnapshot>.from(
        _state.remoteWellbeing,
      );
      final remoteHealth = Map<String, HealthSnapshot>.from(
        _state.remoteHealth,
      );
      final denied = <String, Set<String>>{};

      for (final peer in trustedPeers) {
        final live = discovered
            .where((d) => d.deviceId == peer.deviceId)
            .firstOrNull;
        final addr = live?.address ?? peer.lastAddress;
        final port = live?.port ?? peer.lastPort;
        if (addr == null || port == null) continue;

        final peerDenied = <String>{};

        // 1. Poll authenticated remote telemetry
        final telRes = await _signedGetJson(
          peer: peer,
          address: addr,
          port: port,
          path: '/api/v1/telemetry',
        );
        if (telRes.$1 == HttpStatus.ok && telRes.$2 != null) {
          remoteTel[peer.deviceId] = DeviceTelemetry.fromJson(telRes.$2!);
        } else if (telRes.$1 == HttpStatus.forbidden) {
          peerDenied.add(CapabilityRegistry.deviceTelemetryV1);
        }

        // 2. Poll authenticated remote digital wellbeing (if authorized by peer)
        final wbRes = await _signedGetJson(
          peer: peer,
          address: addr,
          port: port,
          path: '/api/v1/wellbeing',
        );
        if (wbRes.$1 == HttpStatus.ok && wbRes.$2 != null) {
          final snap = WellbeingSnapshot.fromJson(wbRes.$2!);
          remoteWb[peer.deviceId] = snap;
          await _persistWellbeing(snap);
        } else if (wbRes.$1 == HttpStatus.forbidden) {
          peerDenied.add(CapabilityRegistry.digitalWellbeingV1);
          remoteWb.remove(peer.deviceId);
        }

        // 3. Poll authenticated remote health (Android peers only, if authorized)
        if (peer.platform == DevicePlatform.android) {
          final hRes = await _signedGetJson(
            peer: peer,
            address: addr,
            port: port,
            path: '/api/v1/health',
          );
          if (hRes.$1 == HttpStatus.ok && hRes.$2 != null) {
            final snap = HealthSnapshot.fromJson(hRes.$2!);
            remoteHealth[peer.deviceId] = snap;
            await _persistHealth(snap);
          } else if (hRes.$1 == HttpStatus.forbidden) {
            peerDenied.add(CapabilityRegistry.healthStepsV1);
            remoteHealth.remove(peer.deviceId);
          }
        }

        if (peerDenied.isNotEmpty) {
          denied[peer.deviceId] = peerDenied;
        }
      }

      // Compute low-battery alerts (<= 20% and not charging).
      final alerts = <String>[];
      for (final t in remoteTel.values) {
        if (t.isLowBattery) {
          alerts.add('${t.displayName} battery low (${t.batteryPercent}%)');
        }
      }

      _emit(
        _state.copyWith(
          localTelemetry: localTel ?? _state.localTelemetry,
          remoteTelemetry: remoteTel,
          localWellbeing: localWb ?? _state.localWellbeing,
          remoteWellbeing: remoteWb,
          localHealth: localHealth ?? _state.localHealth,
          remoteHealth: remoteHealth,
          remotePermissionDenied: denied,
          lowBatteryAlerts: alerts,
          lastSyncedAt: DateTime.now(),
        ),
      );
    } catch (e) {
      _log.fine('Ecosystem refresh warning: $e');
    } finally {
      _refreshInFlight = false;
    }
  }

  Future<DeviceTelemetry?> collectLocalTelemetry() async {
    final identity = _getLocalIdentity();
    if (Platform.isLinux) {
      return _linuxTelemetry.collect(identity);
    }
    if (Platform.isAndroid) {
      return _platformService.getAndroidTelemetry(identity);
    }
    return DeviceTelemetry(
      deviceId: identity.deviceId,
      displayName: identity.displayName,
      platform: identity.platform,
      osVersion: Platform.operatingSystemVersion,
      uptimeSeconds: 0,
      totalMemoryBytes: 0,
      availableMemoryBytes: 0,
      totalStorageBytes: 0,
      availableStorageBytes: 0,
      capturedAt: DateTime.now(),
      networkType: 'LAN',
    );
  }

  Future<WellbeingSnapshot?> collectLocalWellbeing() async {
    final identity = _getLocalIdentity();
    WellbeingSnapshot? snap;
    if (Platform.isAndroid) {
      snap = await _platformService.getAndroidUsageStats(identity);
    } else if (Platform.isLinux) {
      snap = await _linuxActivity.collectSnapshot();
    }
    if (snap != null) {
      // Apply user-defined app categories from Drift.
      final categories = await _database.getAppCategories();
      if (categories.isNotEmpty && snap.topApps.isNotEmpty) {
        snap = WellbeingSnapshot(
          deviceId: snap.deviceId,
          deviceName: snap.deviceName,
          platform: snap.platform,
          source: snap.source,
          permissionGranted: snap.permissionGranted,
          todayScreenTimeSeconds: snap.todayScreenTimeSeconds,
          unlockCount: snap.unlockCount,
          topApps: snap.topApps
              .map(
                (a) => a.copyWith(
                  category: categories[a.packageName] ?? a.category,
                ),
              )
              .toList(),
          weeklyTotals: snap.weeklyTotals,
          todayIntervals: snap.todayIntervals,
          capturedAt: snap.capturedAt,
        );
      }
      if (snap.permissionGranted) {
        await _persistWellbeing(snap);
      }
    }
    return snap;
  }

  Future<HealthSnapshot?> collectLocalHealth() async {
    if (!Platform.isAndroid) return null;
    final identity = _getLocalIdentity();
    final snap = await _platformService.getAndroidHealthMetrics(
      identity,
      dailyStepGoal: _state.dailyStepGoal,
    );
    if (snap != null && snap.permissionGranted) {
      await _persistHealth(snap);
    }
    return snap;
  }

  // ---------------------------------------------------------------------------
  // Server-Side Permission-Gated Endpoints (called by MeshDropServer)
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>> handleIncomingTelemetryRequest(
    SignedRequestAuth auth,
  ) async {
    final peer = await _verifyAuthenticatedPeer(
      auth,
      requiredCapability: CapabilityRegistry.deviceTelemetryV1,
    );
    if (peer == null) {
      return <String, dynamic>{
        'statusCode': HttpStatus.forbidden,
        'error': 'permission_denied',
      };
    }
    final telemetry = await collectLocalTelemetry();
    if (telemetry == null) {
      return <String, dynamic>{
        'statusCode': HttpStatus.serviceUnavailable,
        'error': 'telemetry_unavailable',
      };
    }
    return <String, dynamic>{
      'statusCode': HttpStatus.ok,
      ...telemetry.toJson(),
    };
  }

  Future<Map<String, dynamic>> handleIncomingWellbeingRequest(
    SignedRequestAuth auth,
  ) async {
    final peer = await _verifyAuthenticatedPeer(
      auth,
      requiredCapability: CapabilityRegistry.digitalWellbeingV1,
    );
    if (peer == null) {
      return <String, dynamic>{
        'statusCode': HttpStatus.forbidden,
        'error': 'permission_denied',
      };
    }
    final snap = await collectLocalWellbeing();
    if (snap == null) {
      return <String, dynamic>{
        'statusCode': HttpStatus.serviceUnavailable,
        'error': 'wellbeing_unavailable',
      };
    }
    return <String, dynamic>{'statusCode': HttpStatus.ok, ...snap.toJson()};
  }

  Future<Map<String, dynamic>> handleIncomingHealthRequest(
    SignedRequestAuth auth,
  ) async {
    final peer = await _verifyAuthenticatedPeer(
      auth,
      requiredCapability: CapabilityRegistry.healthStepsV1,
    );
    if (peer == null) {
      return <String, dynamic>{
        'statusCode': HttpStatus.forbidden,
        'error': 'permission_denied',
      };
    }
    final snap = await collectLocalHealth();
    if (snap == null) {
      return <String, dynamic>{
        'statusCode': HttpStatus.serviceUnavailable,
        'error': 'health_unavailable',
      };
    }
    return <String, dynamic>{'statusCode': HttpStatus.ok, ...snap.toJson()};
  }

  // ---------------------------------------------------------------------------
  // ECDSA-Signed GET Client & Server Verification Helpers
  // ---------------------------------------------------------------------------

  Future<(int, Map<String, dynamic>?)> _signedGetJson({
    required TrustedPeer peer,
    required String address,
    required int port,
    required String path,
  }) async {
    final local = _getLocalIdentity();
    final handle = PinnedHttpClientFactory.createPinned(
      expectedFingerprint: peer.certFingerprint,
      connectionTimeout: const Duration(seconds: 4),
    );
    try {
      final uri = Uri(scheme: 'https', host: address, port: port, path: path);
      final req = await handle.client.getUrl(uri);
      final ts = DateTime.now().toUtc().millisecondsSinceEpoch.toString();
      final nonce = DeviceIdentityService.generateNonce();
      final bodySha256 = DeviceIdentityService.computeBodySha256(const <int>[]);
      final material = DeviceIdentityService.buildAuthSignatureMaterial(
        method: 'GET',
        path: path,
        timestampMs: ts,
        nonce: nonce,
        bodySha256: bodySha256,
      );
      final sig = DeviceIdentityService.signPayload(local, material);
      req.headers.set(ProtocolConstants.authDeviceIdHeader, local.deviceId);
      req.headers.set(ProtocolConstants.authTimestampHeader, ts);
      req.headers.set(ProtocolConstants.authNonceHeader, nonce);
      req.headers.set(ProtocolConstants.authSignatureHeader, sig);

      final res = await req.close().timeout(const Duration(seconds: 4));
      if (handle.getMismatchException() != null) {
        return (HttpStatus.forbidden, null);
      }
      final bodyText = await utf8.decodeStream(res);
      if (res.statusCode != HttpStatus.ok) {
        return (res.statusCode, null);
      }
      final decoded = jsonDecode(bodyText);
      if (decoded is Map<String, dynamic>) {
        return (HttpStatus.ok, decoded);
      }
      return (HttpStatus.internalServerError, null);
    } catch (_) {
      return (0, null);
    } finally {
      handle.close(force: true);
    }
  }

  Future<TrustedPeer?> _verifyAuthenticatedPeer(
    SignedRequestAuth auth, {
    required String requiredCapability,
  }) async {
    final deviceId = auth.deviceId ?? '';
    final tsRaw = auth.timestampMs ?? '';
    final nonce = auth.nonce ?? '';
    final sig = auth.signatureBase64 ?? '';
    if (deviceId.isEmpty || tsRaw.isEmpty || nonce.length < 16 || sig.isEmpty) {
      return null;
    }

    final tsMs = int.tryParse(tsRaw);
    if (tsMs == null) return null;
    final reqTime = DateTime.fromMillisecondsSinceEpoch(tsMs, isUtc: true);
    final nowUtc = DateTime.now().toUtc();
    if (nowUtc.difference(reqTime).abs() >
        ProtocolConstants.maxRequestClockSkew) {
      return null;
    }

    final cutoff = nowUtc.subtract(ProtocolConstants.maxRequestClockSkew);
    _seenNonces.removeWhere((_, seen) => seen.isBefore(cutoff));
    final nonceKey = '$deviceId:$nonce';
    if (_seenNonces.containsKey(nonceKey)) return null;

    final trusted = await _database.getTrustedDevice(deviceId);
    if (trusted == null ||
        trusted.certPem == null ||
        trusted.certPem!.isEmpty) {
      return null;
    }

    // Check explicit per-device permission in Drift BEFORE sharing any data!
    final allowed = await _database.isPeerPermissionEnabled(
      trusted.deviceId,
      requiredCapability,
    );
    if (!allowed) {
      return null;
    }

    final bodySha256 = DeviceIdentityService.computeBodySha256(
      auth.rawBodyBytes,
    );
    final material = DeviceIdentityService.buildAuthSignatureMaterial(
      method: auth.method,
      path: auth.path,
      timestampMs: tsRaw,
      nonce: nonce,
      bodySha256: bodySha256,
    );
    final valid = DeviceIdentityService.verifyPayloadWithCertPem(
      certPem: trusted.certPem!,
      expectedFingerprint: trusted.certFingerprint,
      payload: material,
      signatureBase64: sig,
    );
    if (!valid) return null;

    _seenNonces[nonceKey] = nowUtc;
    return trusted;
  }

  Future<void> _persistWellbeing(WellbeingSnapshot snap) async {
    final todayIso = _todayIso();
    await _database.saveActivitySnapshot(
      deviceId: snap.deviceId,
      dateIso: todayIso,
      deviceName: snap.deviceName,
      source: snap.source,
      totalSeconds: snap.todayScreenTimeSeconds,
      unlockCount: snap.unlockCount,
      payloadJson: jsonEncode(snap.toJson()),
    );
  }

  Future<void> _persistHealth(HealthSnapshot snap) async {
    final todayIso = _todayIso();
    await _database.saveHealthRecord(
      deviceId: snap.deviceId,
      dateIso: todayIso,
      deviceName: snap.deviceName,
      source: snap.source,
      steps: snap.todaySteps,
      distanceMeters: snap.todayDistanceMeters,
    );
  }

  String _todayIso() {
    final n = DateTime.now();
    return '${n.year.toString().padLeft(4, '0')}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
  }

  void _emit(EcosystemState next) {
    _state = next;
    if (!_stateController.isClosed) {
      _stateController.add(next);
    }
  }

  Future<void> dispose() async {
    await stop();
    await _stateController.close();
  }
}
