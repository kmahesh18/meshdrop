/// Protocol and networking constants for MeshDrop Protocol v1.
class ProtocolConstants {
  ProtocolConstants._();

  static const String appName = 'MeshDrop';
  static const String appVersion = '0.1.0';
  static const String protocolVersion = '1.0';
  static const String discoveryType = 'meshdrop.announce';

  /// Multicast address: 239.255.77.68 (77='M', 68='D').
  static const String defaultMulticastGroup = '239.255.77.68';
  static const int defaultDiscoveryPort = 45873;
  static const int defaultServerPort = 45873;

  static const int minPort = 1024;
  static const int maxPort = 65535;

  /// Discovery timing and bounds.
  static const Duration announceInterval = Duration(seconds: 3);
  static const Duration peerExpiryTtl = Duration(seconds: 15);
  static const int maxDiscoveryPacketBytes = 2048;

  /// HTTP control payload bounds.
  static const int maxControlBodyBytes = 64 * 1024;
  static const int maxTextBodyBytes = 128 * 1024;
  static const int maxFilesPerOffer = 500;

  /// Timeouts.
  static const Duration connectTimeout = Duration(seconds: 10);
  static const Duration pairingDecisionTimeout = Duration(seconds: 60);
  static const Duration transferApprovalTimeout = Duration(seconds: 120);
  static const Duration streamStallTimeout = Duration(seconds: 30);

  /// Supported capabilities announced in v1.
  static const List<String> supportedCapabilities = <String>[
    'file_transfer_v1',
    'text_share_v1',
  ];

  /// Custom HTTP headers for transfer session & ECDSA request authentication.
  static const String transferTokenHeader = 'x-meshdrop-token';
  static const String authDeviceIdHeader = 'x-meshdrop-device-id';
  static const String authTimestampHeader = 'x-meshdrop-timestamp';
  static const String authNonceHeader = 'x-meshdrop-nonce';
  static const String authSignatureHeader = 'x-meshdrop-signature';

  /// Maximum allowed clock skew for signed peer requests.
  static const Duration maxRequestClockSkew = Duration(minutes: 5);
}
