import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshdrop/core/constants/protocol_constants.dart';
import 'package:meshdrop/core/networking/discovery/discovery_packet.dart';
import 'package:meshdrop/core/networking/discovery/udp_discovery_service.dart';
import 'package:meshdrop/core/platform/platform_service.dart';
import 'package:meshdrop/shared/models/peer_models.dart';

void main() {
  const validFp =
      '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

  group('DiscoveryPacket', () {
    test('serializes and parses valid packet', () {
      const packet = DiscoveryPacket(
        protocolVersion: ProtocolConstants.protocolVersion,
        deviceId: 'device-12345678',
        displayName: 'Test Laptop',
        platform: DevicePlatform.linux,
        deviceType: DeviceType.laptop,
        port: 45873,
        fingerprint: validFp,
        capabilities: ProtocolConstants.supportedCapabilities,
        nonce: 'abcd1234',
      );

      final parsed = DiscoveryPacket.tryParseBytes(packet.encodeBytes());
      expect(parsed, isNotNull);
      expect(parsed!.deviceId, 'device-12345678');
      expect(parsed.displayName, 'Test Laptop');
      expect(parsed.port, 45873);
      expect(parsed.fingerprint, validFp);
    });

    test('rejects malformed, oversized, and invalid-field packets', () {
      expect(DiscoveryPacket.tryParseBytes(const []), isNull);
      expect(DiscoveryPacket.tryParseBytes(List<int>.filled(3000, 65)), isNull);
      expect(DiscoveryPacket.tryParseBytes(utf8.encode('not json')), isNull);
      expect(
        DiscoveryPacket.tryParseJson(<String, dynamic>{
          'type': 'wrong.type',
          'protocolVersion': '1.0',
          'deviceId': 'device-12345678',
          'displayName': 'X',
          'port': 45873,
          'fingerprint': validFp,
        }),
        isNull,
      );
      expect(
        DiscoveryPacket.tryParseJson(<String, dynamic>{
          'type': ProtocolConstants.discoveryType,
          'protocolVersion': '1.0',
          'deviceId': 'device-12345678',
          'displayName': 'X',
          'port': 80, // below minPort 1024
          'fingerprint': validFp,
        }),
        isNull,
      );
      expect(
        DiscoveryPacket.tryParseJson(<String, dynamic>{
          'type': ProtocolConstants.discoveryType,
          'protocolVersion': '1.0',
          'deviceId': 'device-12345678',
          'displayName': 'X',
          'port': 45873,
          'fingerprint': 'too-short',
        }),
        isNull,
      );
    });
  });

  group('UdpDiscoveryService deduplication, self-filter & expiry', () {
    test('ignores self, deduplicates peers, and expires stale peers', () async {
      const localIdentity = LocalDeviceIdentity(
        deviceId: 'local-device-1111',
        displayName: 'Local',
        platform: DevicePlatform.linux,
        deviceType: DeviceType.desktop,
        certPem: '',
        privateKeyPem: '',
        fingerprint: validFp,
      );

      final service = UdpDiscoveryService(
        getLocalIdentity: () => localIdentity,
        getServerPort: () => 45873,
        isVisible: () => true,
        platformService: PlatformService(),
        peerExpiryTtl: const Duration(seconds: 10),
      );
      addTearDown(service.dispose);

      // Self packet ignored.
      final selfBytes = const DiscoveryPacket(
        protocolVersion: '1.0',
        deviceId: 'local-device-1111',
        displayName: 'Local',
        platform: DevicePlatform.linux,
        deviceType: DeviceType.desktop,
        port: 45873,
        fingerprint: validFp,
        capabilities: ['file_transfer_v1'],
        nonce: '1',
      ).encodeBytes();
      expect(
        service.handleIncomingDatagram(selfBytes, '192.168.1.10'),
        isFalse,
      );
      expect(service.currentState.peers, isEmpty);

      // Remote peer added & deduplicated on repeat announcement.
      final peerBytes = const DiscoveryPacket(
        protocolVersion: '1.0',
        deviceId: 'remote-device-2222',
        displayName: 'Pixel Phone',
        platform: DevicePlatform.android,
        deviceType: DeviceType.phone,
        port: 45873,
        fingerprint: validFp,
        capabilities: ['file_transfer_v1'],
        nonce: '2',
      ).encodeBytes();
      expect(service.handleIncomingDatagram(peerBytes, '192.168.1.20'), isTrue);
      expect(service.handleIncomingDatagram(peerBytes, '192.168.1.20'), isTrue);
      expect(service.currentState.peers.length, 1);

      // Peer expires after TTL.
      service.pruneExpiredPeers(
        now: DateTime.now().add(const Duration(seconds: 20)),
      );
      expect(service.currentState.peers, isEmpty);
    });
  });
}
