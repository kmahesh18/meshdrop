# MeshDrop Task Tracker

## Completed (Phases 0–9 Core)
- [x] **Phase 0**: Flutter project, strict lints, CI/CD, ADRs, scripts, pitch `#000000`/`#FFFFFF` icons for Linux, Android, Windows
- [x] **Phase 1**: Persistent onboarding, ECDSA P-256 identity, Drift SQLite v4, Vercel pure pitch-black `#000000`/`#FFFFFF` Geist UI + floating `LiquidGlassNavBar`
- [x] **Phase 2**: UDP multicast discovery (`239.255.77.68:45873`), physical LAN prioritization, Android `MulticastLock`, manual IP probe
- [x] **Phase 3**: TLS 1.3 + 6-digit SAS pairing, ECDSA request signing + anti-replay, streamed SHA-256 file transfers, text sharing — **verified bit-for-bit on physical Ubuntu 26.04 ↔ Android 15**
- [x] **Phase 4**: Modular `CapabilityRegistry`, per-device `PeerPermissions`, real Linux & Android device telemetry, low-battery alerts — **verified live over Wi-Fi**
- [x] **Phase 5**: Android `UsageStatsManager`, Linux ActivityWatch + GNOME Wayland `IdleMonitor`, overlap-aware `ActivityIntervalMerger`, Android Health Connect 1.1.0 + real-time dual `TYPE_STEP_DETECTOR`/`TYPE_STEP_COUNTER` push, app categories, daily goals
- [x] **Phase 6**: Local user profile (name, avatar, greeting, accent colors, font scale, optional wallpaper, pure OLED `#000000`), extensible 14-widget `HomeWidgetRegistry`, drag-and-drop reorder, resize, preview, multiple saved layouts, independent phone & desktop layouts, reset
- [x] **Phase 7**: Local Tasks & subtasks, Goals (numeric/duration/boolean + auto-sources), Habits & streaks, Markdown Notes & Journal, Countdowns, native Android `AlarmManager`/`BOOT_COMPLETED` + Linux `notify-send` local reminders with Snooze & Quiet Hours
- [x] **Phase 8**: Offline-first peer-to-peer incremental sync (`POST /api/v1/sync/exchange`), transactional outbox, UUIDs, versions, deletion tombstones, conflict detection & resolution UI, opt-in per-peer gating
- [x] **Phase 9 (Foundation)**: Modular `LocalAiProvider`, offline `DeterministicCommandEngine` (English/Telugu), localhost-only Ollama provider, peer-assisted MeshDrop TLS AI, user-controlled personal memory, strict privacy defaults, `LOCAL_AI_ARCHITECTURE.md` benchmark plan
- [x] Automated suite: **36/36 tests passing**, `0` analyzer issues, `0` format diffs

## Next Physical Verification & Upcoming Milestones
- [ ] Install updated Phase 6–9 + live step-counter Android APK onto physical Android 15 phone and verify:
  - Live step counting ticks up immediately while walking
  - Clean floating `LiquidGlassNavBar` without shiny top line
  - Live two-device offline productivity sync (enable **Offline Productivity Sync** under **Devices → Permissions** on both devices)
- [ ] **Phase 9B**: Benchmark `Qwen2.5-0.5B`, `Gemma-3-1B`, `Qwen2.5-1.5B`, and `Gemma-3-4B` on physical Ubuntu & Android hardware; add optional SHA-256 verified on-device model downloads
- [ ] **Phase 10**: Optional Rust/Tokio transfer engine behind `TransferEngine` with chunking, pause/resume, and Dart vs Rust benchmarks
- [ ] **Phase 11–12**: Bidirectional media controls (MPRIS / MediaSession), shared folder sync, background tray & release packaging
