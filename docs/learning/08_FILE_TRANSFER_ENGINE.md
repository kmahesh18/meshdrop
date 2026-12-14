# 08 — File Transfer Engine & Safety Guarantees

## What It Does & Why It Was Selected
A production file transfer engine must handle untrusted filenames, partial disconnects, corrupted bytes, receiver consent, duplicate collisions, and cancellation without corrupting the user's disk.

## How It Works in MeshDrop
1. **Consent before bytes**: `POST /api/v1/transfers/offer` blocks on a `Completer<bool>` until the receiver taps Accept. Zero bytes are written if declined.
2. **Filename sanitization**: `FileUtils.sanitizeFilename` (`lib/core/utils/file_utils.dart`) strips POSIX/Windows directory separators, leading dots (`..`), control characters, and Windows reserved device names (`CON`, `NUL`, etc.).
3. **Atomic temp-then-rename**: Receiver streams into `.meshdrop-part-<transferId>-<fileId>.tmp`, checks exact byte length AND SHA-256 digest during `/verify`, resolves a collision-free name (`report (1).pdf`), and only then calls `File.rename()`.
4. **Clean cancellation**: `cancelTransfer()` aborts the active `HttpClient`, sends `/cancel` to the remote peer, deletes `.tmp` files, and records `TransferStatus.cancelled` in Drift.

## Key Source Files
- `lib/core/networking/transfer_engine.dart`
- `lib/core/networking/dart_transfer_engine.dart`
- `lib/core/utils/file_utils.dart`

## Interview Q&A
- **Q: Why write to a `.tmp` file and atomically rename instead of writing directly to the final filename?**
  - **A**: If a transfer is interrupted or fails SHA-256 verification, the user never sees a half-written corrupted file in their Downloads folder, and cleanup simply deletes the hidden `.tmp` file.

## Hands-On Exercise
In `DartTransferEngine`, think about how Phase 4's Rust/Tokio engine will split a 4 GB file into 4 MiB chunks and record completed chunk hashes in Drift's `TransferCheckpoints` table for pause/resume.
