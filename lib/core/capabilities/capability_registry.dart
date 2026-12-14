import 'dart:io';

import 'package:meshdrop/core/constants/protocol_constants.dart';

/// Descriptor for a modular MeshDrop peer capability.
///
/// Strictly separates **capability availability** (whether the platform/OS
/// supports it) from **per-device authorization** (whether the user granted a
/// specific paired peer access to it).
class MeshDropCapability {
  const MeshDropCapability({
    required this.id,
    required this.title,
    required this.description,
    required this.sensitive,
    required this.defaultAuthorized,
  });

  final String id;
  final String title;
  final String description;

  /// Sensitive capabilities (digital wellbeing, health) ALWAYS default to OFF
  /// and require explicit per-device user consent.
  final bool sensitive;
  final bool defaultAuthorized;
}

/// Central registry for MeshDrop modular capabilities and peer negotiation.
class CapabilityRegistry {
  CapabilityRegistry._();

  static const String fileTransferV1 = 'file_transfer_v1';
  static const String textShareV1 = 'text_share_v1';
  static const String deviceTelemetryV1 = 'device_telemetry_v1';
  static const String digitalWellbeingV1 = 'digital_wellbeing_v1';
  static const String healthStepsV1 = 'health_steps_v1';
  static const String productivitySyncV1 = 'productivity_sync_v1';
  static const String localAiAssistV1 = 'local_ai_assist_v1';

  static const List<MeshDropCapability> all = <MeshDropCapability>[
    MeshDropCapability(
      id: fileTransferV1,
      title: 'File Transfer',
      description: 'Streamed TLS file transfers with explicit accept/reject',
      sensitive: false,
      defaultAuthorized: true,
    ),
    MeshDropCapability(
      id: textShareV1,
      title: 'Text Sharing',
      description: 'Send and receive text snippets with manual copy',
      sensitive: false,
      defaultAuthorized: true,
    ),
    MeshDropCapability(
      id: deviceTelemetryV1,
      title: 'Device Monitoring',
      description: 'Share battery, storage, memory, uptime, network, and Linux CPU/temperature',
      sensitive: false,
      defaultAuthorized: true,
    ),
    MeshDropCapability(
      id: digitalWellbeingV1,
      title: 'Digital Wellbeing',
      description: 'Share screen time, app usage breakdown, unlocks, and active intervals',
      sensitive: true,
      defaultAuthorized: false,
    ),
    MeshDropCapability(
      id: healthStepsV1,
      title: 'Health & Steps',
      description:
          'Share daily step count, step history, and distance (opt-in only)',
      sensitive: true,
      defaultAuthorized: false,
    ),
    MeshDropCapability(
      id: productivitySyncV1,
      title: 'Offline Productivity Sync',
      description: 'Sync tasks, goals, habits, notes, countdowns, and shared reminders over LAN (opt-in)',
      sensitive: true,
      defaultAuthorized: false,
    ),
    MeshDropCapability(
      id: localAiAssistV1,
      title: 'Local AI Assist',
      description: 'Allow this paired device to request local laptop AI inference over MeshDrop TLS (opt-in)',
      sensitive: true,
      defaultAuthorized: false,
    ),
  ];

  /// Capabilities toggled per paired peer in the Devices permission UI.
  static List<MeshDropCapability> get toggleablePermissions => all
      .where(
        (c) =>
            c.id == deviceTelemetryV1 ||
            c.id == digitalWellbeingV1 ||
            c.id == healthStepsV1 ||
            c.id == productivitySyncV1 ||
            c.id == localAiAssistV1,
      )
      .toList();

  static MeshDropCapability? byId(String id) {
    for (final c in all) {
      if (c.id == id) return c;
    }
    return null;
  }

  /// Detects which capabilities this device platform supports natively.
  static List<String> localSupportedCapabilities() {
    final caps = <String>[
      fileTransferV1,
      textShareV1,
      deviceTelemetryV1,
      digitalWellbeingV1,
      productivitySyncV1,
    ];
    if (Platform.isAndroid) {
      caps.add(healthStepsV1);
    }
    if (Platform.isLinux || Platform.isWindows || Platform.isMacOS) {
      caps.add(localAiAssistV1);
    }
    return caps;
  }

  /// Computes the mutually supported capability intersection between peers.
  static Set<String> negotiate({
    required List<String> localCapabilities,
    required List<String> remoteCapabilities,
  }) {
    final localSet = localCapabilities.toSet();
    return remoteCapabilities.where(localSet.contains).toSet();
  }

  static bool defaultPermissionFor(String capabilityId) {
    return byId(capabilityId)?.defaultAuthorized ?? false;
  }

  static List<String> get advertisedProtocolCapabilities =>
      localSupportedCapabilities().isNotEmpty
      ? localSupportedCapabilities()
      : ProtocolConstants.supportedCapabilities;
}
