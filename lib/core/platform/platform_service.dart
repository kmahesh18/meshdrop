import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:meshdrop/core/logging/app_logger.dart';
import 'package:meshdrop/shared/models/ecosystem_models.dart';
import 'package:meshdrop/shared/models/peer_models.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Real-time hardware step update pushed directly from Android's
/// `Sensor.TYPE_STEP_DETECTOR` / `Sensor.TYPE_STEP_COUNTER`.
class LiveStepUpdate {
  const LiveStepUpdate({
    required this.todaySteps,
    required this.todayDistanceMeters,
    required this.dateIso,
  });

  final int todaySteps;
  final double todayDistanceMeters;
  final String dateIso;
}

/// Encapsulates platform-specific operations (Android MulticastLock, native
/// telemetry/wellbeing/health/notification MethodChannel bridges, default
/// directories, and opening received files/folders).
class PlatformService {
  PlatformService() {
    _ensureChannelHandler();
  }

  static final _log = AppLogger.of('Platform');
  static const MethodChannel _channel = MethodChannel(
    'dev.mahesh.meshdrop/platform',
  );
  static final StreamController<LiveStepUpdate> _stepController =
      StreamController<LiveStepUpdate>.broadcast();
  static bool _handlerAttached = false;

  /// Stream of live Android step pulses pushed as the user walks.
  Stream<LiveStepUpdate> get liveStepStream => _stepController.stream;

  void _ensureChannelHandler() {
    if (_handlerAttached || !Platform.isAndroid) return;
    _handlerAttached = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onStepUpdate' && call.arguments is Map) {
        final map = Map<Object?, Object?>.from(call.arguments as Map);
        final steps = (map['todaySteps'] as num?)?.toInt() ?? 0;
        final dist = (map['todayDistanceMeters'] as num?)?.toDouble() ?? 0.0;
        final dateIso = map['dateIso']?.toString() ?? '';
        _stepController.add(
          LiveStepUpdate(
            todaySteps: steps,
            todayDistanceMeters: dist,
            dateIso: dateIso,
          ),
        );
      }
    });
  }

  /// Requests OS notification permission (Android 13+ POST_NOTIFICATIONS).
  Future<bool> requestNotificationPermission() async {
    if (!Platform.isAndroid) return true;
    try {
      return await _channel.invokeMethod<bool>(
            'requestNotificationPermission',
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Schedules a native offline Android alarm notification with Quiet Hours
  /// and reboot persistence.
  Future<bool> scheduleAndroidReminder({
    required String id,
    required String title,
    required String body,
    required String category,
    required DateTime triggerAt,
    int quietStartHour = -1,
    int quietEndHour = -1,
  }) async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('scheduleReminder', {
            'id': id,
            'title': title,
            'body': body,
            'category': category,
            'triggerAtMs': triggerAt.millisecondsSinceEpoch,
            'quietStartHour': quietStartHour,
            'quietEndHour': quietEndHour,
          }) ??
          false;
    } catch (e) {
      _log.warning('Failed to schedule Android reminder: $e');
      return false;
    }
  }

  /// Cancels a scheduled native Android alarm reminder.
  Future<void> cancelAndroidReminder(String id) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('cancelReminder', {'id': id});
    } catch (_) {}
  }

  /// Displays a native Linux desktop notification via `notify-send`
  /// (freedesktop.org D-Bus notification daemon).
  Future<bool> showLinuxNotification({
    required String title,
    required String body,
    String category = 'general',
  }) async {
    if (!Platform.isLinux) return false;
    try {
      final res = await Process.run('notify-send', [
        '--app-name=MeshDrop',
        '--category=$category',
        title,
        body.isEmpty ? 'MeshDrop local reminder' : body,
      ]);
      return res.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  Future<bool> acquireMulticastLock() async {
    if (!Platform.isAndroid) return true;
    try {
      final result = await _channel.invokeMethod<bool>('acquireMulticastLock');
      return result ?? false;
    } catch (e) {
      _log.warning('Failed to acquire Android MulticastLock: $e');
      return false;
    }
  }

  Future<void> releaseMulticastLock() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('releaseMulticastLock');
    } catch (e) {
      _log.warning('Failed to release Android MulticastLock: $e');
    }
  }

  /// Collects native Android device telemetry via Kotlin MethodChannel.
  Future<DeviceTelemetry?> getAndroidTelemetry(
    LocalDeviceIdentity identity,
  ) async {
    if (!Platform.isAndroid) return null;
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'getDeviceTelemetry',
      );
      if (raw == null) return null;
      return DeviceTelemetry(
        deviceId: identity.deviceId,
        displayName: identity.displayName,
        platform: DevicePlatform.android,
        osVersion: raw['osVersion'] as String? ?? 'Android',
        uptimeSeconds: (raw['uptimeSeconds'] as num?)?.toInt() ?? 0,
        totalMemoryBytes: (raw['totalMemoryBytes'] as num?)?.toInt() ?? 0,
        availableMemoryBytes:
            (raw['availableMemoryBytes'] as num?)?.toInt() ?? 0,
        totalStorageBytes: (raw['totalStorageBytes'] as num?)?.toInt() ?? 0,
        availableStorageBytes:
            (raw['availableStorageBytes'] as num?)?.toInt() ?? 0,
        capturedAt: DateTime.now(),
        batteryPercent: (raw['batteryPercent'] as num?)?.toInt(),
        isCharging: raw['isCharging'] as bool?,
        batteryStatus: raw['batteryStatus'] as String?,
        networkType: raw['networkType'] as String?,
        networkName: raw['networkName'] as String?,
      );
    } catch (e) {
      _log.warning('Failed to read Android device telemetry: $e');
      return null;
    }
  }

  /// Checks whether Android Usage Access (`PACKAGE_USAGE_STATS`) is granted.
  Future<bool> hasAndroidUsageAccess() async {
    if (!Platform.isAndroid) return true;
    try {
      return await _channel.invokeMethod<bool>('hasUsageAccess') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Opens Android's Usage Access system settings screen.
  Future<bool> openAndroidUsageAccessSettings() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('openUsageAccessSettings') ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Collects real Android UsageStatsManager digital wellbeing snapshot.
  Future<WellbeingSnapshot?> getAndroidUsageStats(
    LocalDeviceIdentity identity, {
    int days = 7,
  }) async {
    if (!Platform.isAndroid) return null;
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'getUsageStats',
        <String, dynamic>{'days': days},
      );
      if (raw == null) return null;
      final topApps = ((raw['topApps'] as List?) ?? const [])
          .whereType<Map<Object?, Object?>>()
          .map(
            (m) => AppUsageEntry(
              packageName: m['packageName']?.toString() ?? '',
              displayName: m['displayName']?.toString() ?? 'App',
              durationSeconds: (m['durationSeconds'] as num?)?.toInt() ?? 0,
            ),
          )
          .toList();
      final weekly = ((raw['weeklyTotals'] as List?) ?? const [])
          .whereType<Map<Object?, Object?>>()
          .map(
            (m) => DailyUsagePoint(
              dateIso: m['dateIso']?.toString() ?? '',
              totalSeconds: (m['totalSeconds'] as num?)?.toInt() ?? 0,
              unlockCount: (m['unlockCount'] as num?)?.toInt() ?? 0,
            ),
          )
          .toList();
      final intervals = ((raw['todayIntervals'] as List?) ?? const [])
          .whereType<Map<Object?, Object?>>()
          .map(
            (m) => ActiveInterval(
              startMs: (m['startMs'] as num?)?.toInt() ?? 0,
              endMs: (m['endMs'] as num?)?.toInt() ?? 0,
              deviceId: identity.deviceId,
            ),
          )
          .toList();

      return WellbeingSnapshot(
        deviceId: identity.deviceId,
        deviceName: identity.displayName,
        platform: DevicePlatform.android,
        source: raw['source']?.toString() ?? 'android_usage_stats',
        permissionGranted: raw['permissionGranted'] == true,
        todayScreenTimeSeconds:
            (raw['todayScreenTimeSeconds'] as num?)?.toInt() ?? 0,
        unlockCount: (raw['unlockCount'] as num?)?.toInt() ?? 0,
        topApps: topApps,
        weeklyTotals: weekly,
        todayIntervals: intervals,
        capturedAt: DateTime.now(),
      );
    } catch (e) {
      _log.warning('Failed to read Android usage stats: $e');
      return null;
    }
  }

  /// Requests Android Health Connect / Activity Recognition permissions.
  Future<bool> requestAndroidHealthPermissions() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('requestHealthPermissions') ??
          false;
    } catch (e) {
      _log.warning('Health permission request failed: $e');
      return false;
    }
  }

  /// Collects Android Health Connect or Step Counter Sensor metrics.
  Future<HealthSnapshot?> getAndroidHealthMetrics(
    LocalDeviceIdentity identity, {
    int dailyStepGoal = 8000,
    int days = 7,
  }) async {
    if (!Platform.isAndroid) return null;
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'getHealthMetrics',
        <String, dynamic>{'days': days},
      );
      if (raw == null) return null;
      final weekly = ((raw['weeklySteps'] as List?) ?? const [])
          .whereType<Map<Object?, Object?>>()
          .map(
            (m) => DailyStepsPoint(
              dateIso: m['dateIso']?.toString() ?? '',
              steps: (m['steps'] as num?)?.toInt() ?? 0,
              distanceMeters: (m['distanceMeters'] as num?)?.toDouble(),
            ),
          )
          .toList();

      return HealthSnapshot(
        deviceId: identity.deviceId,
        deviceName: identity.displayName,
        source: raw['source']?.toString() ?? 'unavailable',
        healthConnectAvailable: raw['healthConnectAvailable'] == true,
        permissionGranted: raw['permissionGranted'] == true,
        todaySteps: (raw['todaySteps'] as num?)?.toInt() ?? 0,
        dailyStepGoal: dailyStepGoal,
        todayDistanceMeters: (raw['todayDistanceMeters'] as num?)?.toDouble(),
        weeklySteps: weekly,
        capturedAt: DateTime.now(),
      );
    } catch (e) {
      _log.warning('Failed to read Android health metrics: $e');
      return null;
    }
  }

  Future<String> resolveDataDirectory({String? customDataDir}) async {
    if (customDataDir != null && customDataDir.trim().isNotEmpty) {
      final dir = Directory(customDataDir.trim());
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return dir.path;
    }
    final supportDir = await getApplicationSupportDirectory();
    if (!await supportDir.exists()) {
      await supportDir.create(recursive: true);
    }
    return supportDir.path;
  }

  Future<String> resolveDefaultSaveDirectory({String? customDataDir}) async {
    if (customDataDir != null && customDataDir.trim().isNotEmpty) {
      final dir = Directory(p.join(customDataDir.trim(), 'received'));
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return dir.path;
    }

    try {
      final downloads = await getDownloadsDirectory();
      if (downloads != null) {
        final meshDir = Directory(p.join(downloads.path, 'MeshDrop'));
        if (!await meshDir.exists()) {
          await meshDir.create(recursive: true);
        }
        return meshDir.path;
      }
    } catch (_) {}

    final docs = await getApplicationDocumentsDirectory();
    final meshDir = Directory(p.join(docs.path, 'MeshDrop'));
    if (!await meshDir.exists()) {
      await meshDir.create(recursive: true);
    }
    return meshDir.path;
  }

  String generateDefaultDeviceName() {
    try {
      final hostname = Platform.localHostname.trim();
      if (hostname.isNotEmpty && hostname.toLowerCase() != 'localhost') {
        return hostname.split('.').first;
      }
    } catch (_) {}
    if (Platform.isAndroid) return 'Android Device';
    if (Platform.isLinux) return 'Linux Desktop';
    if (Platform.isWindows) return 'Windows PC';
    return 'MeshDrop Device';
  }

  Future<bool> openFile(String filePath) async {
    try {
      final result = await OpenFilex.open(filePath);
      return result.type == ResultType.done;
    } catch (e) {
      _log.warning('Could not open file: $e');
      return false;
    }
  }

  Future<bool> openContainingFolder(String fileOrDirPath) async {
    try {
      final isFile = await File(fileOrDirPath).exists();
      final dirPath = isFile ? p.dirname(fileOrDirPath) : fileOrDirPath;
      if (Platform.isLinux) {
        final res = await Process.run('xdg-open', [dirPath]);
        return res.exitCode == 0;
      }
      if (Platform.isWindows) {
        final res = await Process.run('explorer', [dirPath]);
        return res.exitCode == 0;
      }
      if (Platform.isMacOS) {
        final res = await Process.run('open', [dirPath]);
        return res.exitCode == 0;
      }
      return false;
    } catch (e) {
      _log.warning('Could not open containing folder: $e');
      return false;
    }
  }
}
