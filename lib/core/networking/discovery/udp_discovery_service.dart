import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:meshdrop/core/capabilities/capability_registry.dart';
import 'package:meshdrop/core/constants/protocol_constants.dart';
import 'package:meshdrop/core/errors/meshdrop_exception.dart';
import 'package:meshdrop/core/logging/app_logger.dart';
import 'package:meshdrop/core/networking/discovery/discovery_packet.dart';
import 'package:meshdrop/core/networking/pinned_http_client.dart';
import 'package:meshdrop/core/platform/platform_service.dart';
import 'package:meshdrop/core/security/device_identity_service.dart';
import 'package:meshdrop/shared/models/peer_models.dart';

/// Current state of local network discovery.
class DiscoveryState {
  const DiscoveryState({
    required this.peers,
    required this.isRunning,
    required this.hasLocalNetwork,
    required this.localAddresses,
    this.multicastAvailable = true,
    this.statusMessage,
  });

  final List<DiscoveredPeer> peers;
  final bool isRunning;
  final bool hasLocalNetwork;
  final List<String> localAddresses;
  final bool multicastAvailable;
  final String? statusMessage;
}

/// UDP Multicast local network discovery service with Manual IP:Port HTTPS
/// probe fallback.
class UdpDiscoveryService {
  UdpDiscoveryService({
    required this._getLocalIdentity,
    required this._getServerPort,
    required this._isVisible,
    required this._platformService,
    this.multicastGroup = ProtocolConstants.defaultMulticastGroup,
    this.discoveryPort = ProtocolConstants.defaultDiscoveryPort,
    this.peerExpiryTtl = ProtocolConstants.peerExpiryTtl,
    this.announceInterval = ProtocolConstants.announceInterval,
  });

  static final _log = AppLogger.of('Discovery');

  final LocalDeviceIdentity Function() _getLocalIdentity;
  final int Function() _getServerPort;
  final bool Function() _isVisible;
  final PlatformService _platformService;

  final String multicastGroup;
  final int discoveryPort;
  final Duration peerExpiryTtl;
  final Duration announceInterval;

  final Map<String, DiscoveredPeer> _peers = <String, DiscoveredPeer>{};
  final StreamController<DiscoveryState> _stateController =
      StreamController<DiscoveryState>.broadcast();

  RawDatagramSocket? _socket;
  StreamSubscription<RawSocketEvent>? _socketSub;
  Timer? _announceTimer;
  Timer? _expiryTimer;
  bool _isRunning = false;
  bool _multicastAvailable = true;
  List<String> _localAddresses = const <String>[];
  String? _statusMessage;

  Stream<DiscoveryState> get stateStream => _stateController.stream;

  DiscoveryState get currentState => DiscoveryState(
    peers: _peers.values.toList()
      ..sort((a, b) => a.displayName.compareTo(b.displayName)),
    isRunning: _isRunning,
    hasLocalNetwork: _localAddresses.isNotEmpty,
    localAddresses: List<String>.unmodifiable(_localAddresses),
    multicastAvailable: _multicastAvailable,
    statusMessage: _statusMessage,
  );

  /// Starts UDP multicast listening and periodic announcements.
  Future<void> start() async {
    if (_isRunning) return;
    _isRunning = true;
    await _refreshLocalAddresses();
    await _platformService.acquireMulticastLock();

    try {
      final socket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        discoveryPort,
        reuseAddress: true,
        reusePort: Platform.isLinux || Platform.isMacOS,
      );
      socket.multicastLoopback = true;
      socket.multicastHops = 2;

      final groupAddr = InternetAddress(multicastGroup);
      var joinedAny = false;
      try {
        final interfaces = await NetworkInterface.list(
          type: InternetAddressType.IPv4,
          includeLinkLocal: false,
          includeLoopback: true,
        );
        for (final iface in interfaces) {
          try {
            socket.joinMulticast(groupAddr, iface);
            joinedAny = true;
          } catch (_) {
            // Some virtual/VPN interfaces do not support multicast.
          }
        }
      } catch (_) {
        // Fallback to default interface join below.
      }
      if (!joinedAny) {
        socket.joinMulticast(groupAddr);
      }

      _socket = socket;
      _multicastAvailable = true;
      _statusMessage = _localAddresses.isEmpty
          ? 'No active local network interface detected.'
          : null;

      _socketSub = socket.listen(
        (event) {
          if (event == RawSocketEvent.read) {
            final datagram = socket.receive();
            if (datagram != null) {
              handleIncomingDatagram(datagram.data, datagram.address.address);
            }
          }
        },
        onError: (Object err) {
          _log.warning('Discovery socket error: $err');
        },
      );

      _log.info(
        'UDP multicast discovery bound on $multicastGroup:$discoveryPort',
      );
    } catch (e) {
      _multicastAvailable = false;
      _statusMessage =
          'Multicast unavailable on this network; use Manual IP Connect.';
      _log.warning('Could not bind UDP multicast socket: $e');
    }

    _announceTimer?.cancel();
    _announceTimer = Timer.periodic(announceInterval, (_) {
      announceNow();
    });

    _expiryTimer?.cancel();
    _expiryTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      pruneExpiredPeers();
    });

    announceNow();
    _emitState();
  }

  /// Stops UDP multicast discovery and releases sockets and locks.
  Future<void> stop() async {
    _isRunning = false;
    _announceTimer?.cancel();
    _announceTimer = null;
    _expiryTimer?.cancel();
    _expiryTimer = null;
    await _socketSub?.cancel();
    _socketSub = null;
    _socket?.close();
    _socket = null;
    await _platformService.releaseMulticastLock();
    _emitState();
  }

  /// Refreshes local network interfaces, prunes stale peers, and broadcasts
  /// an immediate announcement.
  Future<void> refresh() async {
    await _refreshLocalAddresses();
    pruneExpiredPeers();
    announceNow();
    _emitState();
  }

  /// Sends a single UDP multicast announcement packet if visible.
  void announceNow() {
    if (!_isRunning || !_isVisible() || _socket == null) return;
    final identity = _getLocalIdentity();
    final packet = DiscoveryPacket(
      protocolVersion: ProtocolConstants.protocolVersion,
      deviceId: identity.deviceId,
      displayName: identity.displayName,
      platform: identity.platform,
      deviceType: identity.deviceType,
      port: _getServerPort(),
      fingerprint: identity.fingerprint,
      capabilities: CapabilityRegistry.localSupportedCapabilities(),
      nonce: DeviceIdentityService.generateNonce(bytes: 4),
    );
    try {
      _socket!.send(
        packet.encodeBytes(),
        InternetAddress(multicastGroup),
        discoveryPort,
      );
    } catch (e) {
      _log.fine('Failed to send multicast announcement: $e');
    }
  }

  /// Validates and ingests a raw UDP packet (exposed for unit testing).
  bool handleIncomingDatagram(List<int> data, String sourceAddress) {
    final packet = DiscoveryPacket.tryParseBytes(data);
    if (packet == null) {
      _log.fine('Dropped malformed discovery packet from $sourceAddress');
      return false;
    }

    final localId = _getLocalIdentity().deviceId;
    if (packet.deviceId == localId) {
      return false; // Ignore own announcements.
    }

    final peer = packet.toDiscoveredPeer(sourceAddress);
    _peers[peer.deviceId] = peer;
    _emitState();
    return true;
  }

  /// Removes non-manual peers whose last announcement is older than [peerExpiryTtl].
  void pruneExpiredPeers({DateTime? now}) {
    final cutoff = (now ?? DateTime.now()).subtract(peerExpiryTtl);
    final beforeCount = _peers.length;
    _peers.removeWhere(
      (_, peer) => !peer.isManual && peer.lastSeen.isBefore(cutoff),
    );
    if (_peers.length != beforeCount) {
      _emitState();
    }
  }

  /// Manual IP:Port fallback — probes `GET https://<address>:<port>/api/v1/info`
  /// and verifies the response fingerprint matches the actual TLS certificate.
  Future<DiscoveredPeer> probeManualPeer({
    required String address,
    required int port,
  }) async {
    final cleanAddr = address.trim();
    if (cleanAddr.isEmpty) {
      throw const NetworkTransportException('IP address cannot be empty.');
    }
    if (port < ProtocolConstants.minPort || port > ProtocolConstants.maxPort) {
      throw const NetworkTransportException(
        'Port must be between 1024 and 65535.',
      );
    }

    final handle = PinnedHttpClientFactory.createProbe();
    try {
      final uri = Uri(
        scheme: 'https',
        host: cleanAddr,
        port: port,
        path: '/api/v1/info',
      );
      final req = await handle.client.getUrl(uri);
      final res = await req.close().timeout(ProtocolConstants.connectTimeout);
      if (res.statusCode != HttpStatus.ok) {
        throw NetworkTransportException(
          'Peer returned HTTP ${res.statusCode} during discovery probe.',
        );
      }

      final bodyBytes = await _readBoundedBody(
        res,
        ProtocolConstants.maxControlBodyBytes,
      );
      final json = jsonDecode(utf8.decode(bodyBytes));
      if (json is! Map<String, dynamic>) {
        throw const NetworkTransportException('Invalid JSON in /api/v1/info.');
      }

      final packet = DiscoveryPacket.tryParseJson(<String, dynamic>{
        ...json,
        'type': ProtocolConstants.discoveryType,
        'port': port,
      });
      if (packet == null) {
        throw const NetworkTransportException(
          'Peer returned invalid device metadata.',
        );
      }

      final observedFp = handle.getObservedFingerprint();
      if (observedFp == null || observedFp != packet.fingerprint) {
        throw PeerIdentityMismatchException(
          expectedFingerprint: packet.fingerprint,
          actualFingerprint: observedFp ?? 'none',
          message: 'Peer /info fingerprint does not match its TLS certificate.',
        );
      }

      if (packet.deviceId == _getLocalIdentity().deviceId) {
        throw const NetworkTransportException(
          'Cannot connect to this device itself.',
        );
      }

      final peer = packet.toDiscoveredPeer(cleanAddr, isManual: true);
      _peers[peer.deviceId] = peer;
      _emitState();
      return peer;
    } on MeshDropException {
      rethrow;
    } catch (e) {
      throw NetworkTransportException(
        'Could not reach MeshDrop peer at $cleanAddr:$port.',
        cause: e,
      );
    } finally {
      handle.close(force: true);
    }
  }

  static bool _isVirtualInterface(String name) {
    final lower = name.toLowerCase();
    return lower.startsWith('docker') ||
        lower.startsWith('br-') ||
        lower.startsWith('veth') ||
        lower.startsWith('virbr') ||
        lower.startsWith('podman') ||
        lower.startsWith('tailscale') ||
        lower.startsWith('wg') ||
        lower.startsWith('tun') ||
        lower.startsWith('tap');
  }

  Future<void> _refreshLocalAddresses() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLinkLocal: false,
        includeLoopback: false,
      );
      final physical = <String>[];
      final virtual = <String>[];
      for (final iface in interfaces) {
        final addrs = iface.addresses.map((a) => a.address);
        if (_isVirtualInterface(iface.name)) {
          virtual.addAll(addrs);
        } else {
          physical.addAll(addrs);
        }
      }
      physical.sort();
      virtual.sort();
      _localAddresses = <String>{...physical, ...virtual}.toList();
    } catch (_) {
      _localAddresses = const <String>[];
    }
  }

  Future<List<int>> _readBoundedBody(
    HttpClientResponse res,
    int maxBytes,
  ) async {
    final buffer = <int>[];
    await for (final chunk in res) {
      if (buffer.length + chunk.length > maxBytes) {
        throw const NetworkTransportException(
          'Response payload exceeds size limit.',
        );
      }
      buffer.addAll(chunk);
    }
    return buffer;
  }

  void _emitState() {
    if (!_stateController.isClosed) {
      _stateController.add(currentState);
    }
  }

  Future<void> dispose() async {
    await stop();
    await _stateController.close();
  }
}
