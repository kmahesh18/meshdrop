import 'package:meshdrop/shared/models/peer_models.dart';

/// Live hardware & OS telemetry snapshot for a local or remote MeshDrop peer.
class DeviceTelemetry {
  const DeviceTelemetry({
    required this.deviceId,
    required this.displayName,
    required this.platform,
    required this.osVersion,
    required this.uptimeSeconds,
    required this.totalMemoryBytes,
    required this.availableMemoryBytes,
    required this.totalStorageBytes,
    required this.availableStorageBytes,
    required this.capturedAt,
    this.batteryPercent,
    this.isCharging,
    this.batteryStatus,
    this.networkType,
    this.networkName,
    this.cpuUsagePercent,
    this.cpuTemperatureC,
  });

  final String deviceId;
  final String displayName;
  final DevicePlatform platform;
  final String osVersion;
  final int uptimeSeconds;
  final int totalMemoryBytes;
  final int availableMemoryBytes;
  final int totalStorageBytes;
  final int availableStorageBytes;
  final DateTime capturedAt;
  final int? batteryPercent;
  final bool? isCharging;
  final String? batteryStatus;
  final String? networkType;
  final String? networkName;
  final double? cpuUsagePercent;
  final double? cpuTemperatureC;

  int get usedMemoryBytes =>
      (totalMemoryBytes - availableMemoryBytes).clamp(0, totalMemoryBytes);

  int get usedStorageBytes =>
      (totalStorageBytes - availableStorageBytes).clamp(0, totalStorageBytes);

  double get memoryUsedRatio =>
      totalMemoryBytes > 0 ? usedMemoryBytes / totalMemoryBytes : 0.0;

  double get storageUsedRatio =>
      totalStorageBytes > 0 ? usedStorageBytes / totalStorageBytes : 0.0;

  bool get isLowBattery =>
      batteryPercent != null && batteryPercent! <= 20 && isCharging != true;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'deviceId': deviceId,
    'displayName': displayName,
    'platform': platform.name,
    'osVersion': osVersion,
    'uptimeSeconds': uptimeSeconds,
    'totalMemoryBytes': totalMemoryBytes,
    'availableMemoryBytes': availableMemoryBytes,
    'totalStorageBytes': totalStorageBytes,
    'availableStorageBytes': availableStorageBytes,
    'capturedAtMs': capturedAt.toUtc().millisecondsSinceEpoch,
    'batteryPercent': batteryPercent,
    'isCharging': isCharging,
    'batteryStatus': batteryStatus,
    'networkType': networkType,
    'networkName': networkName,
    'cpuUsagePercent': cpuUsagePercent,
    'cpuTemperatureC': cpuTemperatureC,
  };

  factory DeviceTelemetry.fromJson(Map<String, dynamic> json) {
    return DeviceTelemetry(
      deviceId: json['deviceId'] as String? ?? '',
      displayName: json['displayName'] as String? ?? 'Unknown',
      platform: DevicePlatform.fromWire(json['platform'] as String?),
      osVersion: json['osVersion'] as String? ?? 'Unknown OS',
      uptimeSeconds: (json['uptimeSeconds'] as num?)?.toInt() ?? 0,
      totalMemoryBytes: (json['totalMemoryBytes'] as num?)?.toInt() ?? 0,
      availableMemoryBytes:
          (json['availableMemoryBytes'] as num?)?.toInt() ?? 0,
      totalStorageBytes: (json['totalStorageBytes'] as num?)?.toInt() ?? 0,
      availableStorageBytes:
          (json['availableStorageBytes'] as num?)?.toInt() ?? 0,
      capturedAt: DateTime.fromMillisecondsSinceEpoch(
        (json['capturedAtMs'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch,
        isUtc: true,
      ).toLocal(),
      batteryPercent: (json['batteryPercent'] as num?)?.toInt(),
      isCharging: json['isCharging'] as bool?,
      batteryStatus: json['batteryStatus'] as String?,
      networkType: json['networkType'] as String?,
      networkName: json['networkName'] as String?,
      cpuUsagePercent: (json['cpuUsagePercent'] as num?)?.toDouble(),
      cpuTemperatureC: (json['cpuTemperatureC'] as num?)?.toDouble(),
    );
  }
}

/// Active screen usage interval `[startMs, endMs]` for overlap-aware merging.
class ActiveInterval {
  const ActiveInterval({
    required this.startMs,
    required this.endMs,
    this.deviceId,
  });

  final int startMs;
  final int endMs;
  final String? deviceId;

  int get durationMs => (endMs - startMs).clamp(0, 86400 * 1000);

  Map<String, dynamic> toJson() => <String, dynamic>{
    'startMs': startMs,
    'endMs': endMs,
    if (deviceId != null) 'deviceId': deviceId,
  };

  factory ActiveInterval.fromJson(Map<String, dynamic> json) {
    return ActiveInterval(
      startMs: (json['startMs'] as num?)?.toInt() ?? 0,
      endMs: (json['endMs'] as num?)?.toInt() ?? 0,
      deviceId: json['deviceId'] as String?,
    );
  }
}

/// Usage breakdown for a single application.
class AppUsageEntry {
  const AppUsageEntry({
    required this.packageName,
    required this.displayName,
    required this.durationSeconds,
    this.category = 'Uncategorized',
  });

  final String packageName;
  final String displayName;
  final int durationSeconds;
  final String category;

  AppUsageEntry copyWith({String? category}) => AppUsageEntry(
    packageName: packageName,
    displayName: displayName,
    durationSeconds: durationSeconds,
    category: category ?? this.category,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'packageName': packageName,
    'displayName': displayName,
    'durationSeconds': durationSeconds,
    'category': category,
  };

  factory AppUsageEntry.fromJson(Map<String, dynamic> json) {
    return AppUsageEntry(
      packageName: json['packageName'] as String? ?? '',
      displayName: json['displayName'] as String? ?? 'App',
      durationSeconds: (json['durationSeconds'] as num?)?.toInt() ?? 0,
      category: json['category'] as String? ?? 'Uncategorized',
    );
  }
}

/// Daily screen time point for 7-day history charts.
class DailyUsagePoint {
  const DailyUsagePoint({
    required this.dateIso,
    required this.totalSeconds,
    this.unlockCount = 0,
  });

  final String dateIso; // YYYY-MM-DD
  final int totalSeconds;
  final int unlockCount;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'dateIso': dateIso,
    'totalSeconds': totalSeconds,
    'unlockCount': unlockCount,
  };

  factory DailyUsagePoint.fromJson(Map<String, dynamic> json) {
    return DailyUsagePoint(
      dateIso: json['dateIso'] as String? ?? '',
      totalSeconds: (json['totalSeconds'] as num?)?.toInt() ?? 0,
      unlockCount: (json['unlockCount'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Digital Wellbeing snapshot collected locally or received from an authorized peer.
class WellbeingSnapshot {
  const WellbeingSnapshot({
    required this.deviceId,
    required this.deviceName,
    required this.platform,
    required this.source,
    required this.permissionGranted,
    required this.todayScreenTimeSeconds,
    required this.unlockCount,
    required this.topApps,
    required this.weeklyTotals,
    required this.todayIntervals,
    required this.capturedAt,
  });

  final String deviceId;
  final String deviceName;
  final DevicePlatform platform;

  /// e.g. 'android_usage_stats', 'activitywatch', 'gnome_idle_monitor'
  final String source;
  final bool permissionGranted;
  final int todayScreenTimeSeconds;
  final int unlockCount;
  final List<AppUsageEntry> topApps;
  final List<DailyUsagePoint> weeklyTotals;
  final List<ActiveInterval> todayIntervals;
  final DateTime capturedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'deviceId': deviceId,
    'deviceName': deviceName,
    'platform': platform.name,
    'source': source,
    'permissionGranted': permissionGranted,
    'todayScreenTimeSeconds': todayScreenTimeSeconds,
    'unlockCount': unlockCount,
    'topApps': topApps.map((e) => e.toJson()).toList(),
    'weeklyTotals': weeklyTotals.map((e) => e.toJson()).toList(),
    'todayIntervals': todayIntervals.map((e) => e.toJson()).toList(),
    'capturedAtMs': capturedAt.toUtc().millisecondsSinceEpoch,
  };

  factory WellbeingSnapshot.fromJson(Map<String, dynamic> json) {
    return WellbeingSnapshot(
      deviceId: json['deviceId'] as String? ?? '',
      deviceName: json['deviceName'] as String? ?? 'Device',
      platform: DevicePlatform.fromWire(json['platform'] as String?),
      source: json['source'] as String? ?? 'unknown',
      permissionGranted: json['permissionGranted'] as bool? ?? false,
      todayScreenTimeSeconds:
          (json['todayScreenTimeSeconds'] as num?)?.toInt() ?? 0,
      unlockCount: (json['unlockCount'] as num?)?.toInt() ?? 0,
      topApps: ((json['topApps'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(AppUsageEntry.fromJson)
          .toList(),
      weeklyTotals: ((json['weeklyTotals'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DailyUsagePoint.fromJson)
          .toList(),
      todayIntervals: ((json['todayIntervals'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ActiveInterval.fromJson)
          .toList(),
      capturedAt: DateTime.fromMillisecondsSinceEpoch(
        (json['capturedAtMs'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch,
        isUtc: true,
      ).toLocal(),
    );
  }
}

/// Daily step count point for 7-day health analytics.
class DailyStepsPoint {
  const DailyStepsPoint({
    required this.dateIso,
    required this.steps,
    this.distanceMeters,
  });

  final String dateIso;
  final int steps;
  final double? distanceMeters;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'dateIso': dateIso,
    'steps': steps,
    if (distanceMeters != null) 'distanceMeters': distanceMeters,
  };

  factory DailyStepsPoint.fromJson(Map<String, dynamic> json) {
    return DailyStepsPoint(
      dateIso: json['dateIso'] as String? ?? '',
      steps: (json['steps'] as num?)?.toInt() ?? 0,
      distanceMeters: (json['distanceMeters'] as num?)?.toDouble(),
    );
  }
}

/// Health Connect / Step Counter snapshot.
class HealthSnapshot {
  const HealthSnapshot({
    required this.deviceId,
    required this.deviceName,
    required this.source,
    required this.healthConnectAvailable,
    required this.permissionGranted,
    required this.todaySteps,
    required this.dailyStepGoal,
    required this.weeklySteps,
    required this.capturedAt,
    this.todayDistanceMeters,
  });

  final String deviceId;
  final String deviceName;

  /// 'health_connect', 'step_counter_sensor', or 'unavailable'
  final String source;
  final bool healthConnectAvailable;
  final bool permissionGranted;
  final int todaySteps;
  final int dailyStepGoal;
  final double? todayDistanceMeters;
  final List<DailyStepsPoint> weeklySteps;
  final DateTime capturedAt;

  double get goalProgress =>
      dailyStepGoal > 0 ? (todaySteps / dailyStepGoal).clamp(0.0, 1.0) : 0.0;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'deviceId': deviceId,
    'deviceName': deviceName,
    'source': source,
    'healthConnectAvailable': healthConnectAvailable,
    'permissionGranted': permissionGranted,
    'todaySteps': todaySteps,
    'dailyStepGoal': dailyStepGoal,
    'todayDistanceMeters': todayDistanceMeters,
    'weeklySteps': weeklySteps.map((e) => e.toJson()).toList(),
    'capturedAtMs': capturedAt.toUtc().millisecondsSinceEpoch,
  };

  factory HealthSnapshot.fromJson(Map<String, dynamic> json) {
    return HealthSnapshot(
      deviceId: json['deviceId'] as String? ?? '',
      deviceName: json['deviceName'] as String? ?? 'Device',
      source: json['source'] as String? ?? 'unavailable',
      healthConnectAvailable: json['healthConnectAvailable'] as bool? ?? false,
      permissionGranted: json['permissionGranted'] as bool? ?? false,
      todaySteps: (json['todaySteps'] as num?)?.toInt() ?? 0,
      dailyStepGoal: (json['dailyStepGoal'] as num?)?.toInt() ?? 8000,
      todayDistanceMeters: (json['todayDistanceMeters'] as num?)?.toDouble(),
      weeklySteps: ((json['weeklySteps'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DailyStepsPoint.fromJson)
          .toList(),
      capturedAt: DateTime.fromMillisecondsSinceEpoch(
        (json['capturedAtMs'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch,
        isUtc: true,
      ).toLocal(),
    );
  }
}

/// Overlap-aware combined cross-device screen time summary.
class MergedCrossDeviceActivity {
  const MergedCrossDeviceActivity({
    required this.perDeviceSeconds,
    required this.rawCombinedSeconds,
    required this.overlapSeconds,
    required this.mergedTotalSeconds,
    required this.mergedIntervals,
  });

  final Map<String, int> perDeviceSeconds;
  final int rawCombinedSeconds;
  final int overlapSeconds;
  final int mergedTotalSeconds;
  final List<ActiveInterval> mergedIntervals;
}
