# MeshDrop Automated Test Report

- **Command**: `./scripts/run_tests.sh` (`dart format --output=none --set-exit-if-changed . && flutter analyze && flutter test --reporter expanded`)
- **Result**: **33 / 33 PASSED** (`0` analyzer issues, `0` format diffs)

| Suite | Tests | Coverage |
| :--- | :---: | :--- |
| `test/core/security/device_identity_test.dart` | 2 | Persistent UUID/ECDSA P-256/X.509 cert reload, 6-digit SAS symmetry & nonce sensitivity |
| `test/core/utils/file_utils_test.dart` | 5 | Path traversal/null-byte/reserved-name sanitization, duplicate path numbering, byte/speed/ETA formatting, progress math |
| `test/core/networking/discovery_test.dart` | 3 | DiscoveryPacket serialization, malformed/oversized rejection, self-filter, deduplication, TTL expiry |
| `test/core/storage/app_database_test.dart` | 3 | Drift SQLite preferences, trusted devices CRUD/revoke, transfer history persistence & clear |
| `test/core/networking/two_peer_integration_test.dart` | 12 | Real loopback HTTPS: manual probe, mutual SAS pairing, pairing rejection, impostor cert `PeerIdentityMismatchException`, ECDSA forged-offer `403` rejection, trust revocation, multi-file & duplicate naming, empty file & Unicode filenames, transfer rejection (0 bytes written), corrupted SHA-256 rejection & `.tmp` deletion, mid-flight cancel cleanup, secure text sharing, 25 MiB streaming benchmark |
| `test/core/capabilities/ecosystem_test.dart` | 5 | Capability negotiation, default OFF sensitive permissions, Drift v3 `PeerPermissions`/`AppCategories`, overlap-aware `ActivityIntervalMerger`, real Linux telemetry collector, authenticated `/telemetry` allowed vs `/wellbeing` denied until opt-in |
| `test/widget_test.dart` | 3 | Onboarding -> Dashboard -> Devices -> History -> Settings adaptive desktop (`NavigationRail`) & mobile (`NavigationBar`) transitions, `IncomingTransferDialog` regression test, `PairingVerificationDialog` test |
