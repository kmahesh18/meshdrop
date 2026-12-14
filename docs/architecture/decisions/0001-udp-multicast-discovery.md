# ADR 0001: UDP Multicast Primary Discovery with Manual HTTPS Probe Fallback

- **Status**: Accepted
- **Date**: 2026-12-13

## Context

MeshDrop must discover peers on a local area network across Linux desktop, Android, and Windows desktop without internet access or external servers. Two main mechanisms exist: mDNS (DNS-SD) and UDP Multicast.

## Decision

Use **UDP Multicast** (`239.255.77.68:45873`, configurable) via `dart:io` `RawDatagramSocket` as the primary discovery mechanism, paired with a **Manual IP:Port HTTPS `/api/v1/info` probe** as an explicit fallback.

## Alternatives Considered

1. **mDNS / DNS-SD (`multicast_dns`, `bonsoir`)**:
   - *Pros*: Standard protocol, integrates with OS discovery daemons.
   - *Cons*: Inconsistent behavior across Linux (Avahi vs `systemd-resolved`), Windows (Bonjour not preinstalled), and Android (`NsdManager` quirks); difficult to run two isolated test instances on custom ports on the same host.
2. **UDP Broadcast (`255.255.255.255`)**:
   - *Pros*: Simple.
   - *Cons*: Often dropped by modern Wi-Fi APs and Linux multi-interface routing tables.

## Consequences

- Zero native daemon dependencies on Linux/Windows.
- Identical Dart networking code across all platforms.
- Requires acquiring `WifiManager.MulticastLock` on Android (implemented via a minimal Kotlin `MethodChannel`) and declaring `CHANGE_WIFI_MULTICAST_STATE` + `NEARBY_WIFI_DEVICES`.
- Strict packet validation (<= 2048 bytes, schema validation) is mandatory because UDP multicast packets are untrusted.
