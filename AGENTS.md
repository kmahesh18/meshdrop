# AGENTS.md — Persistent Engineering Context for MeshDrop

This document provides persistent architectural, operational, and security context for AI-assisted and human engineering sessions on **MeshDrop**.

## 1. Product Vision & Constraints

- **Project**: MeshDrop (`dev.mahesh.meshdrop`) — a local-first, privacy-focused, open-source cross-platform personal device connectivity ecosystem (file/text transfer, live device telemetry, digital wellbeing, health insights, and future media/dev/sync modules).
- **Author**: Mahesh Kumar Kolli (`@kmahesh18`)
- **License**: MIT (for original project code; verify dependency license compatibility before adding packages).
- **Zero Cloud / Zero Paid Dependencies**: Must operate completely offline over a local network. No mandatory cloud relays, Firebase, SaaS backends, telemetry, root access, or runtime ADB dependencies (ADB is for development/testing only).
- **Primary Target Platforms**: Linux desktop (Ubuntu 26.04 GNOME Wayland), Android (Android 15 / API 35), Windows desktop. (Future: macOS, iOS — keep architecture compatible without claiming untested support.)

## 2. Architecture & Directory Structure

MeshDrop follows a **pragmatic feature-first layered architecture**:
- Networking, cryptography, capability negotiation, telemetry/wellbeing collectors, persistence, and transfer logic MUST remain independent of Flutter widgets.
- Capabilities are registered in `CapabilityRegistry` (`lib/core/capabilities/capability_registry.dart`) with strict separation between **platform availability** and **per-peer user authorization** (`peer_permissions` in SQLite).
- The file transfer engine sits behind `TransferEngine` (`lib/core/networking/transfer_engine.dart`) so Phase 8's Rust/Tokio implementation (`flutter_rust_bridge`) can replace the Dart engine without rewriting the UI or state controllers.

```text
lib/
  main.dart                 # Entrypoint (supports --data-dir & --port for multi-instance testing)
  app/                      # App widget, GoRouter configuration, Riverpod providers, Bootstrap
  core/
    ai/                     # Phase 9 LocalAiService (Deterministic engine, localhost Ollama, peer-assisted TLS AI)
    capabilities/           # CapabilityRegistry (availability vs per-peer authorization, negotiation)
    config/                 # AppConfig, CLI/env overrides
    constants/              # Protocol constants, ports, limits
    errors/                 # Typed MeshDropException hierarchy
    home/                   # Phase 6 extensible HomeWidgetRegistry (14 widgets, independent phone/desktop layouts)
    logging/                # Structured AppLogger (never logs file/clipboard/health/note contents or private keys)
    networking/             # Discovery (UDP multicast), HTTPS server, pinned client, pairing, transfer engine, ecosystem sync
    platform/               # Platform integrations (Android MethodChannel: MulticastLock, telemetry, UsageStats, live step sensors, AlarmManager reminders)
    productivity/           # Phase 6/7 ProductivityService (profile, layouts, tasks, goals, habits, notes, countdowns, local reminders)
    security/               # Persistent ECDSA P-256 identity, self-signed X.509 cert, SHA-256 pinning, request signing
    storage/                # Drift SQLite database (v4: trusted_devices, permissions, transfers, activity, health, layouts, tasks, goals, habits, notes, reminders, sync outbox/conflicts, AI memories)
    sync/                   # Phase 8 OfflineSyncService (UUID/version incremental LAN sync, tombstones, conflict resolution)
    telemetry/              # Linux real telemetry (/sys/class/power_supply, /proc/stat, thermal, /proc/meminfo, df, nmcli)
    utils/                  # Filename sanitization, byte formatting, duplicate path resolution
    wellbeing/              # Linux ActivityWatch + GNOME IdleMonitor tracker, overlap-aware sweep-line ActivityIntervalMerger
  design_system/            # Vercel pure #000000/#FFFFFF Material 3 themes, bundled Geist fonts, LiquidGlassNavBar, MeshDropLogo
  features/                 # onboarding, dashboard (Personalized Home), workspace (Productivity + AI), devices, insights, history, settings
  shared/                   # Shared domain models (Peer, Transfer, Ecosystem, Companion/Productivity) & reusable widgets
```

## 3. Technology Decisions

- **UI**: Flutter + Material 3 with a Vercel pure pitch-black/white (`#000000` / `#FFFFFF`) design system, bundled offline Geist/GeistMono fonts, frameless flowing page headers, unified floating iPhone/Instagram-style `LiquidGlassNavBar` dock across Linux/Android/Windows, and zero fake stats/devices.
- **State & DI**: Riverpod (`flutter_riverpod`).
- **Routing**: GoRouter (`go_router`).
- **Persistence**: Drift (`drift` + `sqlite3`, Schema v4) with non-destructive v1→v2→v3→v4 migrations, transactional `SyncOutbox`, deletion tombstones, and conflict tracking. Private keys are NEVER stored in SQLite.
- **Discovery**: UDP Multicast (`239.255.77.68:45873`, configurable) + Manual IP:port HTTPS probe fallback.
- **Transport & Security**: Embedded HTTPS (`HttpServer.bindSecure`) with persistent self-signed ECDSA P-256 X.509 certificates, TLS-bound 6-digit Short Authentication String (SAS) mutual pairing, strict per-peer SHA-256 certificate pinning, and ECDSA-SHA256 signed request headers with anti-replay nonces.
- **Native Integrations**: Kotlin `MethodChannel` (`dev.mahesh.meshdrop/platform`, `FlutterFragmentActivity`) on Android for `MulticastLock`, `BatteryManager`/`ActivityManager`/`StatFs`, `UsageStatsManager`, Health Connect 1.1.0 + real-time dual `TYPE_STEP_DETECTOR`/`TYPE_STEP_COUNTER` push, and `AlarmManager` + `BOOT_COMPLETED` local reminders; Linux `/sys`, `/proc`, `df`, `nmcli`, ActivityWatch (`127.0.0.1:5600`), GNOME `IdleMonitor`, and `notify-send`.

## 4. Security & Privacy Principles (Non-Negotiable)

1. **Never disable TLS verification globally.** Always validate peer certificates per connection against expected/pinned SHA-256 fingerprints.
2. **Never auto-trust discovered peers.** Discovery packets are untrusted input.
3. **Reject unexpected peer identity changes.** If a trusted peer presents a different certificate fingerprint, abort with `PeerIdentityMismatchException`.
4. **Never write file bytes before explicit receiver approval.**
5. **Stream all file I/O.** Never load entire files into RAM. Write to `.tmp` files, verify exact byte count and SHA-256 digest, then atomically rename.
6. **Sanitize all remote filenames** to prevent path traversal, null bytes, and silent overwrites.
7. **Never log private keys, file contents, clipboard contents, or sensitive health/usage payloads.**
8. **Separate availability from authorization.** Sensitive capabilities (`digital_wellbeing_v1`, `health_steps_v1`) MUST default to OFF per paired peer and require explicit user opt-in before serving data (otherwise return `403 permission_denied`).

## 5. Build, Format, Analyze & Test Commands

Ensure Flutter is on `PATH` (`export PATH="$HOME/development/flutter/bin:$PATH"`):

```bash
# Fetch dependencies
flutter pub get

# Code generation (Drift)
dart run build_runner build --delete-conflicting-outputs

# Format check
dart format --output=none --set-exit-if-changed .

# Static analysis
flutter analyze

# Automated tests (unit, widget, two-peer loopback networking)
flutter test

# Linux desktop build
flutter build linux

# Android debug APK build (requires Android SDK & accepted licenses)
flutter build apk --debug
```

### Running Two Isolated Instances on Linux
```bash
# Terminal 1
./build/linux/x64/release/bundle/meshdrop --data-dir=/tmp/meshdrop_a --port=45874

# Terminal 2
./build/linux/x64/release/bundle/meshdrop --data-dir=/tmp/meshdrop_b --port=45875
```

## 6. Session Continuation Discipline

- Update `PROJECT_STATUS.md` and `TODO.md` at every significant milestone.
- Never claim a platform or physical-device test passed unless it was actually executed and observed.
- Do not suppress analyzer warnings or delete failing tests.
