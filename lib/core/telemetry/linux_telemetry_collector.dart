import 'dart:io';

import 'package:meshdrop/shared/models/ecosystem_models.dart';
import 'package:meshdrop/shared/models/peer_models.dart';

/// Collects real hardware and OS telemetry on Linux directly from `/sys`,
/// `/proc`, `/etc/os-release`, and `df` without requiring root privileges.
class LinuxTelemetryCollector {
  int? _prevCpuTotal;
  int? _prevCpuIdle;

  Future<DeviceTelemetry> collect(LocalDeviceIdentity identity) async {
    final battery = await _readBattery();
    final mem = await _readMemory();
    final storage = await _readStorage();
    final uptime = await _readUptimeSeconds();
    final osVersion = await _readOsVersion();
    final cpuUsage = await _readCpuUsagePercent();
    final cpuTemp = await _readCpuTemperatureC();
    final network = await _readNetworkInfo();

    return DeviceTelemetry(
      deviceId: identity.deviceId,
      displayName: identity.displayName,
      platform: DevicePlatform.linux,
      osVersion: osVersion,
      uptimeSeconds: uptime,
      totalMemoryBytes: mem.$1,
      availableMemoryBytes: mem.$2,
      totalStorageBytes: storage.$1,
      availableStorageBytes: storage.$2,
      capturedAt: DateTime.now(),
      batteryPercent: battery.$1,
      isCharging: battery.$2,
      batteryStatus: battery.$3,
      networkType: network.$1,
      networkName: network.$2,
      cpuUsagePercent: cpuUsage,
      cpuTemperatureC: cpuTemp,
    );
  }

  Future<(int?, bool?, String?)> _readBattery() async {
    try {
      final dir = Directory('/sys/class/power_supply');
      if (!await dir.exists()) return (null, null, null);
      await for (final entity in dir.list()) {
        final name = entity.path.split('/').last;
        if (!name.startsWith('BAT')) continue;
        final capFile = File('${entity.path}/capacity');
        final statusFile = File('${entity.path}/status');
        final cap = await capFile.exists()
            ? int.tryParse((await capFile.readAsString()).trim())
            : null;
        final status = await statusFile.exists()
            ? (await statusFile.readAsString()).trim()
            : null;
        final charging =
            status != null &&
            (status.toLowerCase() == 'charging' ||
                status.toLowerCase() == 'full');
        return (cap, charging, status);
      }
    } catch (_) {}
    return (null, null, null);
  }

  Future<(int, int)> _readMemory() async {
    try {
      final lines = await File('/proc/meminfo').readAsLines();
      var totalKb = 0;
      var availKb = 0;
      for (final line in lines) {
        if (line.startsWith('MemTotal:')) {
          totalKb = _parseFirstInt(line);
        } else if (line.startsWith('MemAvailable:')) {
          availKb = _parseFirstInt(line);
        }
      }
      return (totalKb * 1024, availKb * 1024);
    } catch (_) {
      return (0, 0);
    }
  }

  Future<(int, int)> _readStorage() async {
    try {
      final res = await Process.run('df', ['-B1', '--output=size,avail', '/']);
      if (res.exitCode == 0) {
        final lines = (res.stdout as String)
            .split('\n')
            .map((l) => l.trim())
            .where((l) => l.isNotEmpty)
            .toList();
        if (lines.length >= 2) {
          final parts = lines[1].split(RegExp(r'\s+'));
          if (parts.length >= 2) {
            return (int.tryParse(parts[0]) ?? 0, int.tryParse(parts[1]) ?? 0);
          }
        }
      }
    } catch (_) {}
    return (0, 0);
  }

  Future<int> _readUptimeSeconds() async {
    try {
      final raw = (await File('/proc/uptime').readAsString()).trim();
      final first = raw.split(RegExp(r'\s+')).first;
      return double.tryParse(first)?.round() ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Future<String> _readOsVersion() async {
    try {
      final lines = await File('/etc/os-release').readAsLines();
      for (final line in lines) {
        if (line.startsWith('PRETTY_NAME=')) {
          return line
              .substring('PRETTY_NAME='.length)
              .replaceAll('"', '')
              .trim();
        }
      }
    } catch (_) {}
    return 'Linux';
  }

  Future<double?> _readCpuUsagePercent() async {
    try {
      Future<(int, int)?> sample() async {
        final firstLine = (await File('/proc/stat').readAsLines()).first;
        final parts = firstLine
            .trim()
            .split(RegExp(r'\s+'))
            .skip(1)
            .map(int.tryParse)
            .whereType<int>()
            .toList();
        if (parts.length < 4) return null;
        final idle = parts[3] + (parts.length > 4 ? parts[4] : 0);
        final total = parts.fold<int>(0, (a, b) => a + b);
        return (total, idle);
      }

      if (_prevCpuTotal == null || _prevCpuIdle == null) {
        final s1 = await sample();
        if (s1 == null) return null;
        _prevCpuTotal = s1.$1;
        _prevCpuIdle = s1.$2;
        await Future<void>.delayed(const Duration(milliseconds: 120));
      }

      final s2 = await sample();
      if (s2 == null) return null;

      final dTotal = s2.$1 - _prevCpuTotal!;
      final dIdle = s2.$2 - _prevCpuIdle!;
      _prevCpuTotal = s2.$1;
      _prevCpuIdle = s2.$2;

      if (dTotal <= 0) return 0.0;
      return (((dTotal - dIdle) / dTotal) * 100.0).clamp(0.0, 100.0);
    } catch (_) {
      return null;
    }
  }

  Future<double?> _readCpuTemperatureC() async {
    try {
      final dir = Directory('/sys/class/thermal');
      if (!await dir.exists()) return null;
      double? fallbackTemp;
      await for (final entity in dir.list()) {
        final name = entity.path.split('/').last;
        if (!name.startsWith('thermal_zone')) continue;
        final typeFile = File('${entity.path}/type');
        final tempFile = File('${entity.path}/temp');
        if (!await typeFile.exists() || !await tempFile.exists()) continue;
        final type = (await typeFile.readAsString()).trim().toLowerCase();
        final rawTemp = int.tryParse((await tempFile.readAsString()).trim());
        if (rawTemp == null || rawTemp <= 1000) continue;
        final tempC = rawTemp / 1000.0;
        if (type.contains('x86_pkg_temp') || type.contains('tcpu')) {
          return tempC;
        }
        fallbackTemp ??= tempC;
      }
      return fallbackTemp;
    } catch (_) {
      return null;
    }
  }

  Future<(String?, String?)> _readNetworkInfo() async {
    try {
      final res = await Process.run('nmcli', [
        '-t',
        '-f',
        'ACTIVE,TYPE,NAME',
        'con',
        'show',
        '--active',
      ]);
      if (res.exitCode == 0) {
        for (final line in (res.stdout as String).split('\n')) {
          final parts = line.split(':');
          if (parts.length >= 3 && parts[0] == 'yes') {
            final type = parts[1].toLowerCase();
            if (type.contains('wireless') || type.contains('wifi')) {
              return ('Wi-Fi', parts[2]);
            }
            if (type.contains('ethernet')) {
              return ('Ethernet', parts[2]);
            }
          }
        }
      }
    } catch (_) {}
    return ('LAN', null);
  }

  int _parseFirstInt(String line) {
    final match = RegExp(r'(\d+)').firstMatch(line);
    return match == null ? 0 : (int.tryParse(match.group(1)!) ?? 0);
  }
}
