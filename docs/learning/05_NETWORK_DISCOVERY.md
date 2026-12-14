# 05 — Local Network Discovery (UDP Multicast + Manual Probe)

## What It Does & Why It Was Selected
Devices on a LAN don't know each other's IP addresses beforehand. MeshDrop uses **UDP Multicast** (`239.255.77.68:45873`) as its primary zero-config discovery transport and **Manual IP:Port HTTPS probing** (`/api/v1/info`) as a guaranteed fallback when routers block multicast.

## How It Works in MeshDrop
- **Announcing**: Every 3 seconds (`ProtocolConstants.announceInterval`), `UdpDiscoveryService` sends a compact JSON `DiscoveryPacket` (< 2 KiB) containing device metadata and its TLS certificate SHA-256 fingerprint.
- **Listening & Hardening**: `DiscoveryPacket.tryParseBytes` rejects oversized (> 2048 bytes), malformed, or invalid-port packets. Self-announcements are filtered by `deviceId`, peers are deduplicated in a `Map<String, DiscoveredPeer>`, and silent peers expire after 15 seconds.
- **Untrusted by Design**: Discovery packets NEVER grant trust. They only tell the UI where to connect for verified pairing.

## Key Source Files
- `lib/core/networking/discovery/discovery_packet.dart`
- `lib/core/networking/discovery/udp_discovery_service.dart`
- `test/core/networking/discovery_test.dart`

## Common Mistakes
- Trusting the IP/fingerprint in a UDP packet without verifying the peer's live TLS certificate.
- Forgetting to acquire `WifiManager.MulticastLock` on Android (causes silent UDP multicast drops on many phones).

## Interview Q&A
- **Q: Why choose UDP Multicast over mDNS for a cross-platform Flutter app?**
  - **A**: mDNS relies on OS-specific daemons (Avahi on Linux, Bonjour on Windows, NsdManager on Android) that behave inconsistently and complicate multi-instance local testing. `RawDatagramSocket` UDP multicast works identically across all three platforms in pure Dart.

## Hands-On Exercise
Inspect `UdpDiscoveryService.start()` and trace how `reuseAddress: true` and `reusePort` allow two MeshDrop instances on the same Linux machine to both listen on UDP port `45873`.
