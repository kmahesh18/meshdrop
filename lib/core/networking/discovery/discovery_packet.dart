import 'dart:convert';
import 'dart:typed_data';

import 'package:meshdrop/core/constants/protocol_constants.dart';
import 'package:meshdrop/shared/models/peer_models.dart';

/// Strict, validated UDP multicast announcement packet for MeshDrop Protocol v1.
///
/// Discovery packets are ALWAYS treated as untrusted input.
class DiscoveryPacket {
  const DiscoveryPacket({
    required this.protocolVersion,
    required this.deviceId,
    required this.displayName,
    required this.platform,
    required this.deviceType,
    required this.port,
    required this.fingerprint,
    required this.capabilities,
    required this.nonce,
  });

  final String protocolVersion;
  final String deviceId;
  final String displayName;
  final DevicePlatform platform;
  final DeviceType deviceType;
  final int port;
  final String fingerprint;
  final List<String> capabilities;
  final String nonce;

  static final RegExp _hex64 = RegExp(r'^[0-9a-fA-F]{64}$');
  static final RegExp _safeId = RegExp(r'^[a-zA-Z0-9\-_]{8,64}$');

  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': ProtocolConstants.discoveryType,
    'protocolVersion': protocolVersion,
    'deviceId': deviceId,
    'displayName': displayName,
    'platform': platform.name,
    'deviceType': deviceType.name,
    'port': port,
    'fingerprint': fingerprint.toLowerCase(),
    'capabilities': capabilities,
    'nonce': nonce,
  };

  Uint8List encodeBytes() {
    final encoded = utf8.encode(jsonEncode(toJson()));
    if (encoded.length > ProtocolConstants.maxDiscoveryPacketBytes) {
      throw StateError(
        'Discovery packet exceeds ${ProtocolConstants.maxDiscoveryPacketBytes} bytes.',
      );
    }
    return Uint8List.fromList(encoded);
  }

  /// Parses and validates an untrusted UDP datagram. Returns `null` if invalid.
  static DiscoveryPacket? tryParseBytes(List<int> bytes) {
    if (bytes.isEmpty ||
        bytes.length > ProtocolConstants.maxDiscoveryPacketBytes) {
      return null;
    }
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic>) return null;
      return tryParseJson(decoded);
    } catch (_) {
      return null;
    }
  }

  /// Parses and validates an untrusted JSON map. Returns `null` if invalid.
  static DiscoveryPacket? tryParseJson(Map<String, dynamic> json) {
    if (json['type'] != ProtocolConstants.discoveryType) return null;

    final protocolVersion = json['protocolVersion'];
    if (protocolVersion is! String || !protocolVersion.startsWith('1.')) {
      return null;
    }

    final deviceId = json['deviceId'];
    if (deviceId is! String || !_safeId.hasMatch(deviceId)) return null;

    final rawName = json['displayName'];
    if (rawName is! String) return null;
    final displayName = rawName.trim();
    if (displayName.isEmpty || displayName.length > 64) return null;

    final port = json['port'];
    if (port is! int ||
        port < ProtocolConstants.minPort ||
        port > ProtocolConstants.maxPort) {
      return null;
    }

    final fingerprint = json['fingerprint'];
    if (fingerprint is! String || !_hex64.hasMatch(fingerprint)) return null;

    final rawCaps = json['capabilities'];
    final capabilities = <String>[];
    if (rawCaps is List) {
      for (final cap in rawCaps.take(16)) {
        if (cap is String && cap.isNotEmpty && cap.length <= 48) {
          capabilities.add(cap);
        }
      }
    }

    final nonce = json['nonce'];
    final safeNonce = nonce is String && nonce.length <= 64 ? nonce : '';

    return DiscoveryPacket(
      protocolVersion: protocolVersion,
      deviceId: deviceId,
      displayName: displayName,
      platform: DevicePlatform.fromWire(json['platform'] as String?),
      deviceType: DeviceType.fromWire(json['deviceType'] as String?),
      port: port,
      fingerprint: fingerprint.toLowerCase(),
      capabilities: capabilities,
      nonce: safeNonce,
    );
  }

  DiscoveredPeer toDiscoveredPeer(String address, {bool isManual = false}) {
    return DiscoveredPeer(
      deviceId: deviceId,
      displayName: displayName,
      platform: platform,
      deviceType: deviceType,
      address: address,
      port: port,
      fingerprint: fingerprint,
      protocolVersion: protocolVersion,
      capabilities: capabilities,
      lastSeen: DateTime.now(),
      isManual: isManual,
    );
  }
}
