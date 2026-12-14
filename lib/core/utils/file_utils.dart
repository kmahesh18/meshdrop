import 'dart:io';

import 'package:path/path.dart' as p;

/// Utilities for safe cross-platform filename sanitization, duplicate path
/// resolution, and human-readable byte/duration formatting.
class FileUtils {
  FileUtils._();

  static final RegExp _unsafeChars = RegExp(r'[<>:"/\\|?*\x00-\x1F]');
  static final Set<String> _windowsReserved = <String>{
    'CON',
    'PRN',
    'AUX',
    'NUL',
    'COM1',
    'COM2',
    'COM3',
    'COM4',
    'COM5',
    'COM6',
    'COM7',
    'COM8',
    'COM9',
    'LPT1',
    'LPT2',
    'LPT3',
    'LPT4',
    'LPT5',
    'LPT6',
    'LPT7',
    'LPT8',
    'LPT9',
  };

  /// Sanitizes an untrusted remote filename so it can never escape the
  /// destination directory, contain null bytes/path separators, or collide
  /// with reserved OS device names.
  static String sanitizeFilename(String rawName) {
    // Strip any directory segments regardless of POSIX or Windows separator.
    final normalized = rawName.replaceAll('\\', '/');
    var base = normalized.split('/').last.trim();

    // Remove control chars and OS-disallowed filename characters.
    base = base.replaceAll(_unsafeChars, '_');

    // Prevent hidden dot-only traversal names (".", "..", "...").
    while (base.startsWith('.')) {
      base = base.substring(1);
    }
    base = base.replaceAll(RegExp(r'\s+'), ' ').trim();

    if (base.isEmpty) {
      return 'unnamed_file';
    }

    // Guard against Windows reserved device names (e.g. CON, NUL.txt).
    final dotIndex = base.indexOf('.');
    final stem = dotIndex == -1 ? base : base.substring(0, dotIndex);
    if (_windowsReserved.contains(stem.toUpperCase())) {
      base = '_$base';
    }

    // Enforce safe filename length while preserving extension.
    const maxLen = 180;
    if (base.length > maxLen) {
      final ext = p.extension(base);
      final safeExt = ext.length <= 20 ? ext : '';
      final stemLen = maxLen - safeExt.length;
      base = '${base.substring(0, stemLen)}$safeExt';
    }

    return base;
  }

  /// Resolves a collision-free file path inside [directoryPath] without
  /// silently overwriting existing files (e.g. `photo.jpg` -> `photo (1).jpg`).
  ///
  /// Also verifies the resolved path stays strictly inside [directoryPath].
  static Future<String> resolveUniquePath(
    String directoryPath,
    String rawFilename,
  ) async {
    final safeName = sanitizeFilename(rawFilename);
    final dirCanonical = p.canonicalize(directoryPath);
    final ext = p.extension(safeName);
    final stem = ext.isEmpty
        ? safeName
        : safeName.substring(0, safeName.length - ext.length);

    var candidateName = safeName;
    var counter = 1;
    while (true) {
      final candidatePath = p.canonicalize(p.join(dirCanonical, candidateName));
      if (!p.isWithin(dirCanonical, candidatePath)) {
        throw StateError('Resolved path escapes target save directory.');
      }
      final exists =
          await File(candidatePath).exists() ||
          await Directory(candidatePath).exists();
      if (!exists) {
        return candidatePath;
      }
      candidateName = '$stem ($counter)$ext';
      counter++;
    }
  }

  /// Formats a byte count into a concise human-readable string.
  static String formatBytes(int bytes) {
    if (bytes < 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    const units = <String>['KB', 'MB', 'GB', 'TB'];
    var value = bytes.toDouble();
    var unitIndex = -1;
    while (value >= 1024 && unitIndex < units.length - 1) {
      value /= 1024;
      unitIndex++;
    }
    return '${value.toStringAsFixed(value >= 100 ? 0 : 1)} ${units[unitIndex]}';
  }

  /// Formats bytes per second into a speed string.
  static String formatSpeed(double bytesPerSecond) {
    if (bytesPerSecond <= 0 || !bytesPerSecond.isFinite) return '0 B/s';
    return '${formatBytes(bytesPerSecond.round())}/s';
  }

  /// Formats an estimated remaining duration concisely.
  static String formatEta(Duration? eta) {
    if (eta == null || eta.isNegative) return '--';
    final seconds = eta.inSeconds;
    if (seconds < 60) return '${seconds}s';
    final minutes = seconds ~/ 60;
    final remSeconds = seconds % 60;
    if (minutes < 60) return '${minutes}m ${remSeconds}s';
    final hours = minutes ~/ 60;
    final remMinutes = minutes % 60;
    return '${hours}h ${remMinutes}m';
  }

  /// Formats a 64-char hex SHA-256 fingerprint for readable UI inspection.
  static String shortFingerprint(String fingerprint) {
    final clean = fingerprint.toUpperCase();
    if (clean.length <= 16) return clean;
    final prefix = clean.substring(0, 16);
    final groups = <String>[];
    for (var i = 0; i < prefix.length; i += 4) {
      groups.add(prefix.substring(i, i + 4));
    }
    return groups.join(' ');
  }
}
