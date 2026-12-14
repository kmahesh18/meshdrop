import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:meshdrop/core/logging/app_logger.dart';
import 'package:meshdrop/shared/models/ecosystem_models.dart';
import 'package:meshdrop/shared/models/peer_models.dart';

/// Tracks real Linux desktop activity using:
/// 1. Local ActivityWatch (`http://127.0.0.1:5600/api/0/...`) when running, or
/// 2. Native GNOME Wayland `org.gnome.Mutter.IdleMonitor` via `gdbus` (no root,
///    no X11 required) recording genuine active screen-time intervals locally.
class LinuxActivityTracker {
  LinuxActivityTracker({required this._getLocalIdentity});

  static final _log = AppLogger.of('LinuxActivity');

  final LocalDeviceIdentity Function() _getLocalIdentity;
  final List<ActiveInterval> _sessionIntervals = <ActiveInterval>[];
  Timer? _pollTimer;
  int? _activeSegmentStartMs;
  bool _running = false;

  static const int _idleThresholdMs = 90 * 1000;

  void start() {
    if (_running || !Platform.isLinux) return;
    _running = true;
    _activeSegmentStartMs = DateTime.now().millisecondsSinceEpoch;
    _pollTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      unawaited(_sampleGnomeIdle());
    });
    unawaited(_sampleGnomeIdle());
  }

  void stop() {
    _running = false;
    _pollTimer?.cancel();
    _pollTimer = null;
    _closeActiveSegment();
  }

  Future<void> _sampleGnomeIdle() async {
    final idleMs = await _queryGnomeIdleTimeMs();
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (idleMs == null || idleMs < _idleThresholdMs) {
      _activeSegmentStartMs ??= nowMs;
    } else {
      _closeActiveSegment();
    }
  }

  void _closeActiveSegment() {
    if (_activeSegmentStartMs == null) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (nowMs > _activeSegmentStartMs!) {
      _sessionIntervals.add(
        ActiveInterval(
          startMs: _activeSegmentStartMs!,
          endMs: nowMs,
          deviceId: _getLocalIdentity().deviceId,
        ),
      );
    }
    _activeSegmentStartMs = null;
  }

  Future<int?> _queryGnomeIdleTimeMs() async {
    try {
      final res = await Process.run('gdbus', [
        'call',
        '--session',
        '--dest',
        'org.gnome.Mutter.IdleMonitor',
        '--object-path',
        '/org/gnome/Mutter/IdleMonitor/Core',
        '--method',
        'org.gnome.Mutter.IdleMonitor.GetIdletime',
      ]);
      if (res.exitCode == 0) {
        final match = RegExp(r'uint64\s+(\d+)')
            .firstMatch(res.stdout as String);
        if (match != null) {
          return int.tryParse(match.group(1)!);
        }
      }
    } catch (_) {}
    return null;
  }

  /// Collects a real [WellbeingSnapshot] for this Linux desktop.
  Future<WellbeingSnapshot> collectSnapshot() async {
    final identity = _getLocalIdentity();

    // Tier 1: Query local ActivityWatch if user has aw-server running locally.
    final awSnapshot = await _tryQueryActivityWatch(identity);
    if (awSnapshot != null) return awSnapshot;

    // Tier 2: Native GNOME Wayland IdleMonitor active intervals.
    final now = DateTime.now();
    final startOfDayMs = DateTime(
      now.year,
      now.month,
      now.day,
    ).millisecondsSinceEpoch;
    final intervals = <ActiveInterval>[
      ..._sessionIntervals.where((iv) => iv.endMs >= startOfDayMs),
    ];
    if (_activeSegmentStartMs != null &&
        now.millisecondsSinceEpoch > _activeSegmentStartMs!) {
      intervals.add(
        ActiveInterval(
          startMs: _activeSegmentStartMs! < startOfDayMs
              ? startOfDayMs
              : _activeSegmentStartMs!,
          endMs: now.millisecondsSinceEpoch,
          deviceId: identity.deviceId,
        ),
      );
    }

    final totalSeconds =
        (intervals.fold<int>(0, (sum, iv) => sum + iv.durationMs) / 1000)
            .round();
    final todayIso = _dateIso(now);

    return WellbeingSnapshot(
      deviceId: identity.deviceId,
      deviceName: identity.displayName,
      platform: DevicePlatform.linux,
      source: 'gnome_idle_monitor',
      permissionGranted: true,
      todayScreenTimeSeconds: totalSeconds,
      unlockCount: intervals.length,
      topApps: const <AppUsageEntry>[],
      weeklyTotals: <DailyUsagePoint>[
        DailyUsagePoint(
          dateIso: todayIso,
          totalSeconds: totalSeconds,
          unlockCount: intervals.length,
        ),
      ],
      todayIntervals: intervals,
      capturedAt: now,
    );
  }

  Future<WellbeingSnapshot?> _tryQueryActivityWatch(
    LocalDeviceIdentity identity,
  ) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 1);
    try {
      final req = await client.getUrl(
        Uri.parse('http://127.0.0.1:5600/api/0/buckets/'),
      );
      final res = await req.close().timeout(const Duration(seconds: 1));
      if (res.statusCode != HttpStatus.ok) return null;

      final buckets =
          jsonDecode(await utf8.decodeStream(res)) as Map<String, dynamic>;
      final windowBucket = buckets.keys.firstWhere(
        (k) => k.startsWith('aw-watcher-window'),
        orElse: () => '',
      );
      if (windowBucket.isEmpty) return null;

      final now = DateTime.now();
      final startOfDay = DateTime(now.year, now.month, now.day).toUtc();
      final eventsUri = Uri.parse(
        'http://127.0.0.1:5600/api/0/buckets/$windowBucket/events'
        '?start=${Uri.encodeQueryComponent(startOfDay.toIso8601String())}',
      );
      final evReq = await client.getUrl(eventsUri);
      final evRes = await evReq.close().timeout(const Duration(seconds: 2));
      if (evRes.statusCode != HttpStatus.ok) return null;

      final events = jsonDecode(await utf8.decodeStream(evRes)) as List;
      final byApp = <String, double>{};
      final intervals = <ActiveInterval>[];
      var totalSec = 0.0;

      for (final raw in events) {
        if (raw is! Map<String, dynamic>) continue;
        final dur = (raw['duration'] as num?)?.toDouble() ?? 0.0;
        if (dur <= 0) continue;
        final ts = DateTime.tryParse(raw['timestamp'] as String? ?? '');
        final data = raw['data'] as Map<String, dynamic>? ?? const {};
        final app = (data['app'] as String? ?? 'Unknown').trim();
        byApp[app] = (byApp[app] ?? 0.0) + dur;
        totalSec += dur;
        if (ts != null) {
          final startMs = ts.millisecondsSinceEpoch;
          intervals.add(
            ActiveInterval(
              startMs: startMs,
              endMs: startMs + (dur * 1000).round(),
              deviceId: identity.deviceId,
            ),
          );
        }
      }

      final topApps =
          byApp.entries
              .map(
                (e) => AppUsageEntry(
                  packageName: e.key,
                  displayName: e.key,
                  durationSeconds: e.value.round(),
                ),
              )
              .toList()
            ..sort((a, b) => b.durationSeconds.compareTo(a.durationSeconds));

      _log.fine('Loaded ActivityWatch stats (${topApps.length} apps).');
      return WellbeingSnapshot(
        deviceId: identity.deviceId,
        deviceName: identity.displayName,
        platform: DevicePlatform.linux,
        source: 'activitywatch',
        permissionGranted: true,
        todayScreenTimeSeconds: totalSec.round(),
        unlockCount: 0,
        topApps: topApps.take(15).toList(),
        weeklyTotals: <DailyUsagePoint>[
          DailyUsagePoint(
            dateIso: _dateIso(now),
            totalSeconds: totalSec.round(),
          ),
        ],
        todayIntervals: intervals,
        capturedAt: now,
      );
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  String _dateIso(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
}
