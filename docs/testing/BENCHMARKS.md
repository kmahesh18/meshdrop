# MeshDrop Benchmarks

All measurements below are **real observed measurements** — never estimated or fabricated.

## 1. Automated Loopback TLS 1.3 + Incremental SHA-256 Streaming (Debug VM)
- **Workload**: 25 MiB random binary file streamed between two independent local `MeshDropServer` / `DartTransferEngine` peers over `127.0.0.1` HTTPS with per-peer certificate pinning and incremental chunked SHA-256 verification (both sender and receiver running inside the same Dart VM test process).
- **Command**: `./scripts/run_benchmarks.sh`

| Run | Payload | Duration | Throughput | Process RSS Before | Process RSS After | RSS Delta |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| Run 1 | 25 MiB | 1,264 ms | 19.8 MiB/s | 190.6 MiB | 203.3 MiB | +12.7 MiB |
| Run 2 | 25 MiB | 1,273 ms | 19.6 MiB/s | 191.3 MiB | 197.9 MiB | +6.6 MiB |
| Run 3 | 25 MiB | 1,334 ms | 18.7 MiB/s | 192.0 MiB | 197.9 MiB | +5.9 MiB |

*Note: Debug Dart VM runs without AOT optimization and hosts both sender & receiver in a single process. Bounded RSS delta (+5.9 to +12.7 MiB for 25 MiB simultaneous read+write) confirms streaming backpressure with no full-file RAM buffering.*

## 2. Physical Device LAN Measurements (Ubuntu 26.04 ↔ Android 15 over Wi-Fi)
- **UDP Multicast Discovery Latency (`239.255.77.68:45873`)**: **300 ms** observed from Android `192.168.29.172` to Linux `192.168.29.159` over Wi-Fi.
- **Linux Release Idle Memory (`flutter build linux --release`)**: **~195 MiB RSS** (vs ~478 MiB in debug build).
- **Verified Physical Transfers**:
  - Linux → Android (`bg2.jpg`, 765,164 bytes): Completed & SHA-256 verified (`a8605f41...958d61`).
  - Android → Linux (`IMG_20261207_195651.jpg`, 1,213,810 bytes): Completed & SHA-256 verified (`35fd0d77...9f4398`).
