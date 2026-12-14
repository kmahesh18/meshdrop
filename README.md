# MeshDrop

**Local-first, privacy-focused cross-platform device connectivity ecosystem** built with Flutter, Dart, and native Linux/Android integrations.

Zero cloud relays. Zero subscriptions. Zero telemetry. Works completely offline over your local Wi-Fi/LAN.

---

## Implemented Features (Phases 0–5)

- **Zero-Config LAN Discovery**: UDP Multicast (`239.255.77.68:45873`) with physical LAN prioritization, Android `WifiManager.MulticastLock`, TTL expiry, and Manual IP:port HTTPS fallback.
- **Verified Mutual Pairing & ECDSA Request Signing**: Persistent ECDSA P-256 X.509 device identities, TLS 1.3 transport, 6-digit Short Authentication String (SAS) mutual confirmation, strict per-peer SHA-256 certificate pinning (`PeerIdentityMismatchException` on spoofing), and ECDSA-SHA256 signed requests with anti-replay nonces.
- **Streamed File Transfers & Text Sharing**: Explicit receiver Accept/Reject approval before a single byte is written, bounded-memory streamed I/O, incremental SHA-256 verification, atomic `.tmp` rename, path-traversal filename sanitization, duplicate collision numbering, desktop drag-and-drop, cancellation cleanup, transfer history, and explicit-copy text sharing.
- **Modular Capability Architecture & Live Device Monitoring (Phase 4)**:
  - Per-device granular permissions (`Device Monitoring`, `Digital Wellbeing`, `Health & Steps`) separating capability availability from explicit authorization.
  - Real Linux telemetry (`/sys/class/power_supply`, `/proc/stat` CPU %, `/sys/class/thermal` CPU temperature, `/proc/meminfo`, `df`, `/proc/uptime`, `/etc/os-release`, `nmcli`).
  - Real Android telemetry (`BatteryManager`, `StatFs`, `ActivityManager.MemoryInfo`, `SystemClock`, `ConnectivityManager`), plus low-battery alerts.
- **Digital Wellbeing & Health Insights (Phase 5)**:
  - Android `UsageStatsManager` (daily screen time, top apps, 7-day history, unlocks, foreground intervals) with explicit Usage Access permission.
  - Linux local ActivityWatch (`127.0.0.1:5600`) + native GNOME Wayland `org.gnome.Mutter.IdleMonitor` fallback.
  - Overlap-aware sweep-line cross-device interval merging (`ActivityIntervalMerger`) so simultaneous laptop + phone usage is never double-counted.
  - Android Health Connect (`StepsRecord`, `DistanceRecord`) with hardware `Sensor.TYPE_STEP_COUNTER` fallback and strict per-device opt-in sharing.
- **Claude-Inspired Warm Editorial & Liquid Glass UI**: Warm obsidian dark and warm parchment light themes, offline serif display typography, Liquid Glass icon badges/surfaces, native Ubuntu App Menu icon (`~/.local/share/applications/meshdrop.desktop`), and matching Android Adaptive Launcher Icon.

---

## Supported & Verified Platforms

| Platform | Status |
| :--- | :--- |
| **Linux Desktop** (Ubuntu 26.04 GNOME Wayland) | **Verified** (Release build + desktop launcher + physical LAN transfers) |
| **Android** (Android 15 / API 35, `arm64-v8a`) | **Verified** (Debug APK + adaptive icon + physical LAN transfers) |
| **Windows Desktop** | CI configured (`windows-latest`), physical Windows 11 testing pending |

---

## Architecture

```mermaid
flowchart TD
    UI["Adaptive Material 3 UI (Warm Editorial + Liquid Glass)"]
    State["Riverpod State & Stream Providers"]
    subgraph Core["UI-Independent Core Engines"]
        Disc["UDP Multicast Discovery + Manual Probe"]
        Pair["TLS 1.3 + 6-Digit SAS + ECDSA Request Signing"]
        Trans["TransferEngine (Streamed HTTPS + SHA-256)"]
        Eco["EcosystemSyncService (Capabilities, Telemetry, Wellbeing, Health)"]
        DB["Drift SQLite v3 (Trusted Peers, History, Permissions, Activity, Health)"]
    end
    Native["Native Bridges (Android Kotlin MethodChannel / Linux /sys, /proc, D-Bus)"]

    UI --> State --> Core --> Native
```

---

## Development Setup & Running

See [docs/development/SETUP.md](docs/development/SETUP.md) for full environment setup.

```bash
# Install dependencies & generate Drift code
flutter pub get
dart run build_runner build

# Format, static analysis, and all 33 automated tests
./scripts/run_tests.sh

# Build Linux release & install Ubuntu Applications menu icon
flutter build linux --release
./scripts/install_linux_desktop_entry.sh

# Build & run on connected Android device
flutter build apk --debug
./scripts/run_android.sh
```

## Documentation

- [Protocol v1 Specification](docs/protocol/PROTOCOL_V1.md)
- [Hardware Capability Matrix](docs/architecture/CAPABILITY_MATRIX.md)
- [Architecture Decision Records](docs/architecture/decisions/)
- [Physical Device Report](docs/testing/PHYSICAL_DEVICE_REPORT.md) & [Benchmarks](docs/testing/BENCHMARKS.md)
- [Engineering Learning Guides (01–10)](docs/learning/)
- [Roadmap](ROADMAP.md) & [Project Status](PROJECT_STATUS.md)

## License

MIT License — Copyright (c) 2026 Mahesh Kumar Kolli (`@kmahesh18`). See [LICENSE](LICENSE).
