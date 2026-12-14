# 04 — Local Persistence with SQLite & Drift

## What It Does & Why It Was Selected
Drift compiles Dart table definitions into type-safe SQL queries backed by SQLite, providing reactive `Stream`s (`.watch()`), transactions, and versioned schema migrations.

## How It Works in MeshDrop
- **Tables** (`lib/core/storage/app_database.dart`):
  - `TrustedDevices`: Paired peer IDs, display names, pinned SHA-256 certificate fingerprints, last known IP/port.
  - `TransferRecords` & `TransferFileRecords`: Normalized transfer history (sessions + individual files).
  - `AppPreferences`: Non-sensitive key-value settings (device name, theme, save folder).
  - `TransferCheckpoints`: Pre-provisioned table for Phase 4 resumable chunk transfers.
- **Security boundary**: Private ECDSA keys are NEVER stored in SQLite; they live in `SecretStore` (`lib/core/security/secret_store.dart`).

## Key Source Files
- `lib/core/storage/app_database.dart` & generated `app_database.g.dart`.
- `test/core/storage/app_database_test.dart` — Fast in-memory SQLite tests (`AppDatabase.inMemory()`).

## Common Mistakes
- Storing binary file blobs or private cryptographic keys inside SQLite.
- Modifying columns without bumping `schemaVersion` and writing an `onUpgrade` migration.

## Interview Q&A
- **Q: Why use `NativeDatabase.createInBackground(file)` in Drift?**
  - **A**: It runs SQLite I/O on a background isolate so disk writes never stall Flutter's UI frame thread.

## Hands-On Exercise
Add a `searchTransferHistory(String query)` method to `AppDatabase` that filters `TransferRecords` by `peerDisplayName` and wire a search bar into `HistoryScreen`.
