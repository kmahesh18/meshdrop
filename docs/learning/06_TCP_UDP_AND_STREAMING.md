# 06 — TCP, UDP, and Bounded-Memory Streaming

## What It Does & Why It Was Selected
- **UDP** (connectionless datagrams) is ideal for discovery announcements where occasional packet loss is harmless because heartbeats repeat every 3 seconds.
- **TCP + TLS (HTTPS)** provides ordered, reliable, congestion-controlled byte streams with built-in backpressure — essential for transferring gigabyte-scale files without exhausting RAM.

## How It Works in MeshDrop
- **Sender streaming** (`DartTransferEngine._streamSingleFile` in `lib/core/networking/dart_transfer_engine.dart`):
  - Uses `file.openRead()` instead of `file.readAsBytes()`.
  - Sets `req.bufferOutput = false` and `req.contentLength = item.sizeBytes`.
  - Pipes each chunk simultaneously into `shaSink.add(chunk)` and `req.add(chunk)` followed by `await req.flush()`, applying natural TCP backpressure so memory stays constant regardless of file size.
- **Receiver streaming** (`DartTransferEngine.handleIncomingFileStream`):
  - Iterates `await for (final chunk in bodyStream.timeout(...))`, writing directly to a `.tmp` `IOSink` while updating the chunked SHA-256 converter.

## Key Source Files
- `lib/core/networking/dart_transfer_engine.dart`
- `lib/core/networking/meshdrop_server.dart`

## Common Mistakes
- Calling `file.readAsBytes()` or Base64-encoding files inside JSON (crashes Android with OOM on large videos and adds 33% bandwidth overhead).
- Omitting stream timeouts (`streamStallTimeout`), causing hung sockets if a phone drops off Wi-Fi mid-transfer.

## Interview Q&A
- **Q: How does backpressure work when streaming a file over HTTP in Dart?**
  - **A**: `await for` pulls chunks from `File.openRead()` only after `await req.flush()` yields when the kernel TCP send buffer has space, preventing the producer from outrunning the network socket.

## Hands-On Exercise
Run `flutter test test/core/networking/two_peer_integration_test.dart` and inspect the `[LOOPBACK BENCHMARK]` RSS memory delta before and after streaming 25 MiB over TLS.
