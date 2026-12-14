# Changelog

All notable changes to MeshDrop will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.0] - 2026-12-13

### Added
- Initial Flutter project setup targeting Linux desktop, Android, and Windows desktop.
- Persistent device identity (UUID v4 + ECDSA P-256 keypair + self-signed X.509 certificate).
- Drift SQLite persistence for trusted devices, transfer history, transfer items, preferences, and future transfer checkpoints.
- Adaptive Material 3 design system with custom `MeshDropLogo` and light/dark/system themes.
- Onboarding, Dashboard, Devices, History, and Settings screens.
- UDP multicast local network discovery (`239.255.77.68:45873`) + manual IP:port HTTPS probe fallback.
- Android `WifiManager.MulticastLock` integration and modern local network permissions.
- Embedded HTTPS peer server and strict per-peer SHA-256 certificate-pinned HTTP client.
- TLS-bound 6-digit SAS mutual pairing and trust revocation.
- Streamed single-file and multi-file transfer engine with SHA-256 integrity verification, safe filename sanitization, duplicate renaming, progress/speed/ETA tracking, and cancellation.
- Secure text sharing between paired peers with explicit copy action.
- Protocol v1 specification, architecture decision records, CI workflow, and engineering learning guides.
