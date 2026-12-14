# 03 — Feature-First Layered Architecture

## What It Does & Why It Was Selected
MeshDrop separates **Presentation** (`features/*`), **Application State** (Riverpod controllers), **Domain Models** (`shared/models/`), **Core Engines** (`core/networking/`, `core/security/`, `core/storage/`), and **Platform Bridges** (`core/platform/`).

## How It Works in MeshDrop
- **Zero Flutter imports in `core/networking/` and `core/security/`**: You can run the entire two-peer TLS pairing and 25 MB file transfer integration suite without ever pumping a Flutter widget.
- **Replaceable Transfer Engine**: `TransferEngine` (`lib/core/networking/transfer_engine.dart`) is an abstract contract. Today `DartTransferEngine` implements it; in Phase 4 a Rust/Tokio engine will implement the exact same interface behind `transferEngineProvider`.

## Key Source Files
- `lib/app/bootstrap.dart` — Dependency wiring and startup sequence.
- `lib/core/networking/transfer_engine.dart` — Engine boundary.
- `docs/architecture/decisions/0003-replaceable-transfer-engine.md` — Architectural rationale.

## Common Mistakes
- Importing `package:flutter/material.dart` into networking or database classes (breaks headless testing and reusability).
- Over-abstracting trivial code (creating interfaces with only one permanent implementation).

## Interview Q&A
- **Q: When should you introduce an abstract interface in a codebase?**
  - **A**: When there is a concrete axis of variation or testability boundary — such as `TransferEngine` (Dart -> Rust migration) and `SecretStore` (OS keyring vs isolated `--data-dir` file vs in-memory test store).

## Hands-On Exercise
Trace a file send from `DashboardScreen` -> `pickAndSendFilesToPeer` -> `TransferEngine.sendFiles` -> `MeshDropServer` -> `AppDatabase.saveTransferSession` and draw the call sequence on paper.
