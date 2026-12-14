import 'dart:io';

import 'package:args/args.dart';
import 'package:meshdrop/core/constants/protocol_constants.dart';

/// Runtime configuration parsed from CLI arguments and environment variables.
///
/// Supports `--data-dir` and `--port` so two completely isolated MeshDrop
/// instances can run side-by-side on the same Linux/Windows machine.
class AppConfig {
  const AppConfig({
    this.customDataDir,
    this.customPort,
    this.multicastGroup = ProtocolConstants.defaultMulticastGroup,
    this.discoveryPort = ProtocolConstants.defaultDiscoveryPort,
  });

  final String? customDataDir;
  final int? customPort;
  final String multicastGroup;
  final int discoveryPort;

  /// When true, the app is running in an isolated data directory (dev/multi-instance).
  bool get isIsolatedMode =>
      customDataDir != null && customDataDir!.trim().isNotEmpty;

  int get effectiveServerPort =>
      customPort ?? ProtocolConstants.defaultServerPort;

  factory AppConfig.fromArgs(List<String> args) {
    final parser = ArgParser()
      ..addOption('data-dir', help: 'Isolated storage directory')
      ..addOption('port', help: 'HTTPS peer server port')
      ..addOption('discovery-port', help: 'UDP multicast discovery port');

    ArgResults? parsed;
    try {
      parsed = parser.parse(args);
    } catch (_) {
      // Ignore unknown platform runner flags (e.g. Flutter engine args).
    }

    final env = Platform.environment;
    final dataDir =
        (parsed?['data-dir'] as String?) ?? env['MESHDROP_DATA_DIR'];
    final portRaw = (parsed?['port'] as String?) ?? env['MESHDROP_PORT'];
    final discPortRaw =
        (parsed?['discovery-port'] as String?) ??
        env['MESHDROP_DISCOVERY_PORT'];

    int? parseValidPort(String? raw) {
      if (raw == null || raw.isEmpty) return null;
      final value = int.tryParse(raw);
      if (value == null ||
          value < ProtocolConstants.minPort ||
          value > ProtocolConstants.maxPort) {
        return null;
      }
      return value;
    }

    return AppConfig(
      customDataDir: dataDir,
      customPort: parseValidPort(portRaw),
      discoveryPort:
          parseValidPort(discPortRaw) ?? ProtocolConstants.defaultDiscoveryPort,
    );
  }
}
