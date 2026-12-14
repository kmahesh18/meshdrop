import 'dart:io';

/// Supported platform identifiers advertised over MeshDrop Protocol v1.
enum DevicePlatform {
  linux,
  android,
  windows,
  macos,
  ios,
  unknown;

  static DevicePlatform get current {
    if (Platform.isLinux) return DevicePlatform.linux;
    if (Platform.isAndroid) return DevicePlatform.android;
    if (Platform.isWindows) return DevicePlatform.windows;
    if (Platform.isMacOS) return DevicePlatform.macos;
    if (Platform.isIOS) return DevicePlatform.ios;
    return DevicePlatform.unknown;
  }

  static DevicePlatform fromWire(String? raw) {
    return DevicePlatform.values.firstWhere(
      (e) => e.name == raw?.toLowerCase(),
      orElse: () => DevicePlatform.unknown,
    );
  }

  String get label => switch (this) {
    DevicePlatform.linux => 'Linux',
    DevicePlatform.android => 'Android',
    DevicePlatform.windows => 'Windows',
    DevicePlatform.macos => 'macOS',
    DevicePlatform.ios => 'iOS',
    DevicePlatform.unknown => 'Unknown',
  };
}

/// Device form-factor hint for UI icons and default naming.
enum DeviceType {
  laptop,
  desktop,
  phone,
  tablet,
  unknown;

  static DeviceType get current {
    if (Platform.isAndroid || Platform.isIOS) return DeviceType.phone;
    return DeviceType.desktop;
  }

  static DeviceType fromWire(String? raw) {
    return DeviceType.values.firstWhere(
      (e) => e.name == raw?.toLowerCase(),
      orElse: () => DeviceType.unknown,
    );
  }
}

/// Local cryptographic & protocol identity for this device.
class LocalDeviceIdentity {
  const LocalDeviceIdentity({
    required this.deviceId,
    required this.displayName,
    required this.platform,
    required this.deviceType,
    required this.certPem,
    required this.privateKeyPem,
    required this.fingerprint,
  });

  final String deviceId;
  final String displayName;
  final DevicePlatform platform;
  final DeviceType deviceType;
  final String certPem;
  final String privateKeyPem;

  /// Lowercase 64-character hex SHA-256 digest of the DER-encoded X.509 cert.
  final String fingerprint;

  LocalDeviceIdentity copyWith({String? displayName}) {
    return LocalDeviceIdentity(
      deviceId: deviceId,
      displayName: displayName ?? this.displayName,
      platform: platform,
      deviceType: deviceType,
      certPem: certPem,
      privateKeyPem: privateKeyPem,
      fingerprint: fingerprint,
    );
  }
}

/// An untrusted peer discovered via UDP multicast or manual IP:port probe.
class DiscoveredPeer {
  const DiscoveredPeer({
    required this.deviceId,
    required this.displayName,
    required this.platform,
    required this.deviceType,
    required this.address,
    required this.port,
    required this.fingerprint,
    required this.protocolVersion,
    required this.capabilities,
    required this.lastSeen,
    this.isManual = false,
  });

  final String deviceId;
  final String displayName;
  final DevicePlatform platform;
  final DeviceType deviceType;
  final String address;
  final int port;
  final String fingerprint;
  final String protocolVersion;
  final List<String> capabilities;
  final DateTime lastSeen;
  final bool isManual;

  String get endpoint => '$address:$port';
}

/// A cryptographically paired and locally persisted trusted device.
class TrustedPeer {
  const TrustedPeer({
    required this.deviceId,
    required this.displayName,
    required this.platform,
    required this.deviceType,
    required this.certFingerprint,
    required this.pairedAt,
    this.certPem,
    this.lastAddress,
    this.lastPort,
    this.lastSeenAt,
  });

  final String deviceId;
  final String displayName;
  final DevicePlatform platform;
  final DeviceType deviceType;
  final String certFingerprint;
  final String? certPem;
  final DateTime pairedAt;
  final String? lastAddress;
  final int? lastPort;
  final DateTime? lastSeenAt;
}

/// Active pairing verification request shown to the user.
class PairingPrompt {
  const PairingPrompt({
    required this.sessionId,
    required this.peerDeviceId,
    required this.peerDisplayName,
    required this.peerPlatform,
    required this.peerFingerprint,
    required this.sasCode,
    required this.isIncoming,
  });

  final String sessionId;
  final String peerDeviceId;
  final String peerDisplayName;
  final DevicePlatform peerPlatform;
  final String peerFingerprint;
  final String sasCode;
  final bool isIncoming;
}

enum TransferDirection {
  send,
  receive;

  static TransferDirection fromString(String value) =>
      value == 'send' ? TransferDirection.send : TransferDirection.receive;
}

enum TransferStatus {
  pendingApproval,
  transferring,
  completed,
  rejected,
  cancelled,
  failed;

  bool get isTerminal =>
      this == TransferStatus.completed ||
      this == TransferStatus.rejected ||
      this == TransferStatus.cancelled ||
      this == TransferStatus.failed;

  static TransferStatus fromString(String value) {
    return TransferStatus.values.firstWhere(
      (e) => e.name == value,
      orElse: () => TransferStatus.failed,
    );
  }
}

/// Metadata and live progress for a single file within a transfer session.
class TransferFileItem {
  const TransferFileItem({
    required this.fileId,
    required this.name,
    required this.sizeBytes,
    this.mimeType,
    this.localPath,
    this.savedPath,
    this.sha256,
    this.bytesTransferred = 0,
    this.status = TransferStatus.pendingApproval,
  });

  final String fileId;
  final String name;
  final int sizeBytes;
  final String? mimeType;
  final String? localPath;
  final String? savedPath;
  final String? sha256;
  final int bytesTransferred;
  final TransferStatus status;

  TransferFileItem copyWith({
    String? savedPath,
    String? sha256,
    int? bytesTransferred,
    TransferStatus? status,
  }) {
    return TransferFileItem(
      fileId: fileId,
      name: name,
      sizeBytes: sizeBytes,
      mimeType: mimeType,
      localPath: localPath,
      savedPath: savedPath ?? this.savedPath,
      sha256: sha256 ?? this.sha256,
      bytesTransferred: bytesTransferred ?? this.bytesTransferred,
      status: status ?? this.status,
    );
  }
}

/// A live or historical file transfer session.
class TransferSession {
  const TransferSession({
    required this.transferId,
    required this.direction,
    required this.peerDeviceId,
    required this.peerDisplayName,
    required this.files,
    required this.status,
    required this.startedAt,
    this.completedAt,
    this.bytesTransferred = 0,
    this.bytesPerSecond = 0,
    this.saveDirectory,
    this.errorMessage,
  });

  final String transferId;
  final TransferDirection direction;
  final String peerDeviceId;
  final String peerDisplayName;
  final List<TransferFileItem> files;
  final TransferStatus status;
  final DateTime startedAt;
  final DateTime? completedAt;
  final int bytesTransferred;
  final double bytesPerSecond;
  final String? saveDirectory;
  final String? errorMessage;

  int get totalBytes => files.fold<int>(0, (sum, item) => sum + item.sizeBytes);

  double get progress {
    final total = totalBytes;
    if (total <= 0) return status == TransferStatus.completed ? 1.0 : 0.0;
    return (bytesTransferred / total).clamp(0.0, 1.0);
  }

  Duration? get estimatedTimeRemaining {
    if (status != TransferStatus.transferring || bytesPerSecond <= 0) {
      return null;
    }
    final remaining = totalBytes - bytesTransferred;
    if (remaining <= 0) return Duration.zero;
    return Duration(seconds: (remaining / bytesPerSecond).ceil());
  }

  TransferSession copyWith({
    List<TransferFileItem>? files,
    TransferStatus? status,
    DateTime? completedAt,
    int? bytesTransferred,
    double? bytesPerSecond,
    String? saveDirectory,
    String? errorMessage,
  }) {
    return TransferSession(
      transferId: transferId,
      direction: direction,
      peerDeviceId: peerDeviceId,
      peerDisplayName: peerDisplayName,
      files: files ?? this.files,
      status: status ?? this.status,
      startedAt: startedAt,
      completedAt: completedAt ?? this.completedAt,
      bytesTransferred: bytesTransferred ?? this.bytesTransferred,
      bytesPerSecond: bytesPerSecond ?? this.bytesPerSecond,
      saveDirectory: saveDirectory ?? this.saveDirectory,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }
}

/// Pending incoming transfer offer waiting for explicit user Accept/Reject.
class IncomingTransferOffer {
  const IncomingTransferOffer({
    required this.transferId,
    required this.senderDeviceId,
    required this.senderDisplayName,
    required this.files,
    required this.saveDirectory,
  });

  final String transferId;
  final String senderDeviceId;
  final String senderDisplayName;
  final List<TransferFileItem> files;
  final String saveDirectory;

  int get totalBytes => files.fold<int>(0, (sum, item) => sum + item.sizeBytes);
}

/// Incoming text snippet received from a trusted peer.
class IncomingTextMessage {
  const IncomingTextMessage({
    required this.messageId,
    required this.senderDeviceId,
    required this.senderDisplayName,
    required this.text,
    required this.receivedAt,
  });

  final String messageId;
  final String senderDeviceId;
  final String senderDisplayName;
  final String text;
  final DateTime receivedAt;
}
