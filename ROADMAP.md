# MeshDrop Revised Product Roadmap

MeshDrop is a 100% offline, local-first, open-source personal digital companion and cross-device connectivity ecosystem targeting **Linux desktop (Ubuntu GNOME Wayland)**, **Android (API 35+)**, and **Windows desktop**.

---

## Completed & Verified Milestones

- **Phase 0 — Project Foundation**: Flutter cross-platform architecture, Drift SQLite, Riverpod, GoRouter, CI/CD, scripts, pitch `#000000`/`#FFFFFF` icons for Linux, Android, and Windows.
- **Phase 1 — Application Foundation & Vercel Pitch-Black Design System**: Persistent onboarding, ECDSA P-256 identity, bundled offline **Vercel Geist / GeistMono** fonts, pure `#000000`/`#FFFFFF` monochrome UI, and unified floating iPhone/Instagram-style `LiquidGlassNavBar` dock.
- **Phase 2 — Local Device Discovery**: UDP multicast (`239.255.77.68:45873`), physical LAN interface prioritization, Android `MulticastLock`, and Manual IP HTTPS probe fallback.
- **Phase 3 — Secure Mutual Pairing & Streamed File/Text Transfer**: TLS 1.3 + 6-digit SAS mutual pairing, strict per-peer certificate pinning, ECDSA-SHA256 signed request headers with anti-replay nonces, streamed SHA-256 file transfers, and manual-copy text sharing.
- **Phase 4 — Modular Capability Ecosystem & Live Device Telemetry**: `CapabilityRegistry` separating platform availability from per-peer opt-in authorization, real Linux & Android battery/CPU/temp/RAM/storage/uptime/network telemetry, and low-battery alerts.
- **Phase 5 — Digital Wellbeing & Health**: Android `UsageStatsManager` (screen time, top apps, 7-day history, unlocks), Linux local ActivityWatch + native GNOME `IdleMonitor`, overlap-aware `ActivityIntervalMerger`, Android Health Connect 1.1.0 + real-time dual hardware step sensor (`TYPE_STEP_DETECTOR` + `TYPE_STEP_COUNTER`), app categories, and daily goals.
- **Phase 6 — Personalized Home**: Local user profile (name, avatar, custom greeting, accent color, adjustable typography scale, optional local wallpaper, pure OLED black toggle), extensible `HomeWidgetRegistry` with 14 real functional widgets, drag-and-drop rearrangement, widget resizing, visibility toggles, widget previews, multiple saved layouts, independent phone/desktop layouts, and layout reset.
- **Phase 7 — Personal Productivity & Native Local Notifications**: Complete local tasks & subtasks (projects, priorities, labels, due dates, recurrence, search, filters), numeric/duration/boolean goals with auto-sources (`steps`, `screen_time`, `tasks_completed`), habits with streaks & 7-day check-in calendar, Markdown notes & personal journal, countdowns, and native Android (`AlarmManager` + `BOOT_COMPLETED` + Snooze + Quiet Hours) / Linux (`notify-send`) local reminders.
- **Phase 8 — Offline-First Peer-to-Peer Data Synchronization**: Drift Schema v4 transactional outbox, stable record UUIDs, record versioning, deletion tombstones, idempotent incremental `POST /api/v1/sync/exchange`, concurrent offline-edit conflict logging & review UI, automatic sync on peer reconnect, exponential retry backoff, and strict per-peer opt-in gating (`productivity_sync_v1`).
- **Phase 9 — Personalized Local AI Assistant (Foundation & Architecture)**: Replaceable `LocalAiProvider` abstraction, offline `DeterministicCommandEngine` (English + basic Telugu commands with schema-validated confirmation dialogs), localhost-only desktop `OllamaLoopbackProvider` (`127.0.0.1:11434`), authorized peer-assisted inference (`POST /api/v1/ai/complete`, opt-in `local_ai_assist_v1`), user-controlled personal memory, privacy-default-OFF context guards, and `LOCAL_AI_ARCHITECTURE.md` benchmark plan.

---

## Upcoming Milestones

- **Phase 9B — On-Device Model Downloads & Hardware Benchmarks**: Benchmark `Qwen2.5-0.5B`, `Gemma-3-1B`, `Qwen2.5-1.5B`, and `Gemma-3-4B` on physical Ubuntu + Android hardware; integrate optional SHA-256 verified model downloads (`llama.cpp` / `LiteRT-LM`).
- **Phase 10 — Rust High-Throughput Transfer Engine**: Optional Rust/Tokio engine behind `TransferEngine` with chunking, pause/resume, checkpoints, and comparative Dart vs Rust benchmarks.
- **Phase 11 — Bidirectional Media Controls & Opt-In Notifications**: Linux MPRIS D-Bus + Android `MediaSessionManager` and consent-based notification mirroring.
- **Phase 12 — Shared Folders, Background Services & Release Packaging**: Incremental folder sync, Linux AppImage / systemd tray, Android release APK, and Windows installer.
