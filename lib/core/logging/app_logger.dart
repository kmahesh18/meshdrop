import 'dart:developer' as developer;

import 'package:logging/logging.dart';

/// Structured application logger for MeshDrop.
///
/// Security rule: never log private keys, file contents, or clipboard/text
/// message payloads.
class AppLogger {
  AppLogger._();

  static bool _initialized = false;

  static void init({Level level = Level.INFO}) {
    if (_initialized) return;
    _initialized = true;
    Logger.root.level = level;
    Logger.root.onRecord.listen((record) {
      developer.log(
        '[${record.level.name}] ${record.loggerName}: ${record.message}',
        time: record.time,
        level: record.level.value,
        name: record.loggerName,
        error: record.error,
        stackTrace: record.stackTrace,
      );
    });
  }

  static Logger of(String name) => Logger('MeshDrop.$name');
}
