# 09 — Testing & Debugging Multi-Peer Network Apps

## What It Does & Why It Was Selected
Networking and security bugs (TLS mismatches, temp-file leaks, race conditions on cancel) are painful to catch manually. MeshDrop tests them deterministically using real loopback TLS sockets and in-memory SQLite.

## How It Works in MeshDrop
- **Unit tests**: Identity persistence & SAS symmetry (`device_identity_test.dart`), filename sanitization & progress math (`file_utils_test.dart`), malformed discovery packets & expiry (`discovery_test.dart`), Drift persistence (`app_database_test.dart`).
- **Two-Peer Loopback Integration** (`test/core/networking/two_peer_integration_test.dart`): Spins up two real independent `_TestPeerNode` instances (`Alice` and `Bob`) bound to `127.0.0.1:0` (ephemeral OS-assigned ports) with real ECDSA TLS certificates — testing pairing, impostor detection, multi-file transfers, rejection, cancellation, SHA-256 corruption, text sharing, and a 25 MiB streaming benchmark.
- **Widget & Adaptive Layout tests** (`test/widget_test.dart`): Tests onboarding persistence, tab navigation, and responsive switching between desktop `NavigationRail` (`1280x800`) and mobile `NavigationBar` (`390x844`).
- **Two-Instance Manual Debugging**: Launch two isolated Linux processes with `--data-dir=/tmp/md_a --port=45874` and `--data-dir=/tmp/md_b --port=45875`.

## Key Commands
```bash
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test --reporter expanded
```

## Hands-On Exercise
Add a test case to `two_peer_integration_test.dart` that revokes trust (`bob.pairing.revokeTrust(alice.identity.deviceId)`) and asserts that Alice's subsequent `sendFiles` attempt throws `UntrustedPeerException`.
