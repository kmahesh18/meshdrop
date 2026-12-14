# ADR 0004: Drift (SQLite) for Local Persistence & Strict Separation of Secrets

- **Status**: Accepted
- **Date**: 2026-12-13

## Context

MeshDrop needs structured relational persistence for trusted peers, multi-file transfer history, preferences, and future resumable transfer checkpoints across Linux, Android, and Windows.

## Decision

Use **Drift** (`drift` + `sqlite3`) with typed Dart tables, explicit `schemaVersion`, and `MigrationStrategy`. Keep private cryptographic keys strictly out of SQLite (stored in `flutter_secure_storage` or `0600` isolated dev files), and never store file binary payloads in SQLite.

## Consequences

- Reactive `Stream` queries integrate directly with Riverpod `StreamProvider`.
- In-memory SQLite (`NativeDatabase.memory()`) enables fast, deterministic unit tests.
- Ready for Phase 4 resumable chunk checkpoints (`transfer_checkpoints` table included in v1 schema).
