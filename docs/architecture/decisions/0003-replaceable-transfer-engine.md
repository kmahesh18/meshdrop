# ADR 0003: Replaceable TransferEngine Abstraction for Future Rust/Tokio Migration

- **Status**: Accepted
- **Date**: 2026-12-13

## Context

Milestone 1 (Phases 0–3) requires a reliable, maintainable, pure-Dart streaming HTTPS transfer engine. Phase 4 plans to introduce a high-performance Rust + Tokio chunked/resumable transfer engine via `flutter_rust_bridge`.

## Decision

Define a clean, UI-independent `TransferEngine` abstract interface in `lib/core/networking/transfer_engine.dart`. Riverpod controllers and Flutter widgets interact exclusively with `TransferEngine` and immutable domain models (`TransferSession`, `TransferFileItem`, `IncomingTextMessage`).

Phase 3 ships `DartTransferEngine` implementing `TransferEngine` using streamed `dart:io` `File.openRead()` / `IOSink` with incremental SHA-256 verification.

## Consequences

- Phase 4 can introduce `RustTransferEngine implements TransferEngine` behind a single Riverpod provider override without modifying any presentation or navigation code.
- Unit and integration tests can test `TransferEngine` directly without spinning up Flutter widgets.
