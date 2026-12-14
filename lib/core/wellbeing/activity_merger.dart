import 'dart:math' as math;

import 'package:meshdrop/shared/models/ecosystem_models.dart';

/// Overlap-aware sweep-line interval union merger for combined cross-device
/// screen time reporting (e.g. Ubuntu laptop + Android smartphone).
///
/// Prevents double-counting when a user is active on both devices at the same
/// time by computing the exact union of `[startMs, endMs]` intervals.
class ActivityIntervalMerger {
  ActivityIntervalMerger._();

  /// Merges a single list of raw intervals into sorted, disjoint intervals.
  static List<ActiveInterval> unionIntervals(List<ActiveInterval> raw) {
    final valid = raw.where((i) => i.endMs > i.startMs).toList()
      ..sort((a, b) => a.startMs.compareTo(b.startMs));
    if (valid.isEmpty) return const <ActiveInterval>[];

    final merged = <ActiveInterval>[];
    var curStart = valid.first.startMs;
    var curEnd = valid.first.endMs;

    for (var i = 1; i < valid.length; i++) {
      final next = valid[i];
      if (next.startMs <= curEnd) {
        curEnd = math.max(curEnd, next.endMs);
      } else {
        merged.add(ActiveInterval(startMs: curStart, endMs: curEnd));
        curStart = next.startMs;
        curEnd = next.endMs;
      }
    }
    merged.add(ActiveInterval(startMs: curStart, endMs: curEnd));
    return merged;
  }

  /// Combines multiple device [WellbeingSnapshot]s into a single overlap-aware
  /// report showing per-device active time, detected overlap, and deduplicated
  /// total active time.
  static MergedCrossDeviceActivity mergeSnapshots(
    List<WellbeingSnapshot> snapshots,
  ) {
    final perDeviceSeconds = <String, int>{};
    final allIntervals = <ActiveInterval>[];
    var rawTotalMs = 0;

    for (final snap in snapshots) {
      if (snap.todayIntervals.isNotEmpty) {
        final deviceUnion = unionIntervals(snap.todayIntervals);
        final deviceMs = deviceUnion.fold<int>(
          0,
          (sum, iv) => sum + iv.durationMs,
        );
        perDeviceSeconds[snap.deviceName] = (deviceMs / 1000).round();
        rawTotalMs += deviceMs;
        allIntervals.addAll(deviceUnion);
      } else {
        perDeviceSeconds[snap.deviceName] = snap.todayScreenTimeSeconds;
        rawTotalMs += snap.todayScreenTimeSeconds * 1000;
      }
    }

    final globalUnion = unionIntervals(allIntervals);
    final mergedMsFromIntervals = globalUnion.fold<int>(
      0,
      (sum, iv) => sum + iv.durationMs,
    );

    // If some snapshots only provided aggregate totals without intervals, add
    // their non-interval durations conservatively.
    final intervalDeviceTotalMs = snapshots
        .where((s) => s.todayIntervals.isNotEmpty)
        .fold<int>(
          0,
          (sum, s) =>
              sum +
              unionIntervals(s.todayIntervals)
                  .fold<int>(0, (acc, iv) => acc + iv.durationMs),
        );
    final nonIntervalMs = (rawTotalMs - intervalDeviceTotalMs).clamp(
      0,
      rawTotalMs,
    );
    final finalMergedMs = mergedMsFromIntervals + nonIntervalMs;
    final overlapMs = (rawTotalMs - finalMergedMs).clamp(0, rawTotalMs);

    return MergedCrossDeviceActivity(
      perDeviceSeconds: perDeviceSeconds,
      rawCombinedSeconds: (rawTotalMs / 1000).round(),
      overlapSeconds: (overlapMs / 1000).round(),
      mergedTotalSeconds: (finalMergedMs / 1000).round(),
      mergedIntervals: globalUnion,
    );
  }
}
