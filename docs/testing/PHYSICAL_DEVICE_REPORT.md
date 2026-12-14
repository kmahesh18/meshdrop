# MeshDrop Physical Device Verification Report

## Hardware Tested
- **Linux Desktop**: Ubuntu 26.04.1 LTS (GNOME Wayland), Intel 13th Gen + Iris Xe, Wi-Fi LAN `192.168.29.159:45873`.
- **Android Smartphone**: Android 15 (API 35, `android-arm64`), Wi-Fi LAN `192.168.29.172:45873`.
- **Transport**: Direct Wi-Fi LAN (`192.168.29.0/24`) — zero ADB tunnels (`adb forward`/`adb reverse` not used).

---

## Verified Milestone 1 Results (Phases 0–3)

| Check | Status | Observed Evidence |
| :--- | :--- | :--- |
| Linux Release Build | **PASS** | `build/linux/x64/release/bundle/meshdrop` (~195 MB RSS live) + `~/.local/share/applications/meshdrop.desktop` |
| Android Debug APK Build | **PASS** | `build/app/outputs/flutter-apk/app-debug.apk` (210 MB), installed & running cleanly |
| Automated Tests & Static Analysis | **PASS** | `dart format`: 0 diffs; `flutter analyze`: 0 issues; `flutter test`: **28/28 passed** |
| Real LAN UDP Multicast Discovery | **PASS** | Both devices observed over `239.255.77.68:45873` within **300 ms** on Wi-Fi |
| TLS 1.3 + 6-Digit SAS Mutual Pairing | **PASS** | Matched 6-digit SAS code (`783 253`) on both devices; `cert_pem` (646 bytes) & fingerprint persisted in SQLite |
| Trusted Peer Persistence Across Restart/Upgrade | **PASS** | Both Linux restart and Android APK reinstall preserved persistent UUID, ECDSA cert, and paired peer |
| Linux → Android Real File Transfer | **PASS** | `bg2.jpg` (`765,164 bytes`): Linux DB SHA-256 `a8605f418d7854ea...` == Android file SHA-256 `a8605f418d7854ea678877151a6c5d77a5a568e993bf5e4335694c6d1e958d61` |
| Android → Linux Real File Transfer | **PASS** | `IMG_20261207_195651.jpg` (`1,213,810 bytes`): Android → `~/Downloads/MeshDrop/IMG_20261207_195651.jpg` — SHA-256 `35fd0d77338aafc44fcaa2a7909a055ebc329977361b41daec4f8300309f4398` matches DB record exactly |
| Transfer Cancellation Persistence | **PASS** | Cancelled offer `b826bf02...` recorded accurately as `cancelled` (`bytes_transferred = 0`) |
| Loopback 25 MiB Streaming Benchmark | **PASS** | 25 MiB streamed over loopback TLS + SHA-256 in **1,264 ms (19.8 MiB/s)**, RSS delta **+12.7 MiB** (debug VM, both peers in one process) |

### Bugs Found & Resolved During Physical Device Validation
1. **Blank dark scrim on incoming transfer**: `IncomingTransferDialog` placed a `ListView.separated` inside an `AlertDialog` (triggering Flutter intrinsic dimension failure). Replaced with `Dialog` + `LiquidGlassSurface` + `SingleChildScrollView` + `Column` and added a widget regression test.
2. **Android `reusePort` socket error on resume**: Restricted `RawDatagramSocket.bind(..., reusePort: ...)` to Linux/macOS.
3. **Docker bridge IP prioritization**: Filtered virtual bridge interfaces (`docker*`, `br-*`, `veth*`) below physical LAN interfaces so Dashboard displays the real Wi-Fi IP (`192.168.29.159`).
4. **Mutual ECDSA proof of possession**: Upgraded Protocol v1 to exchange `certPem` during pairing and require signed ECDSA-SHA256 headers (`X-MeshDrop-Signature`, timestamp, anti-replay nonce) on `/transfers/offer` and `/text`.

---

## Verified Phases 4 & 5 + Vercel UI Results (2026-12-13)

| Check | Status | Observed Evidence |
| :--- | :--- | :--- |
| Automated Checks & Tests | **PASS** | `dart format`: 0 diffs; `flutter analyze`: 0 issues; `flutter test`: **33/33 passed** (25 MiB loopback TLS @ **19.3 MiB/s**) |
| Drift Schema v2 → v3 Upgrade | **PASS** | Upgraded both Linux desktop and physical Android 15 phone in-place; preserved existing pairing (`mahi` ↔ `mahesh`), UUID, and ECDSA fingerprint with zero errors |
| Capability Advertisement (`/api/v1/info`) | **PASS** | Linux (`192.168.29.159:45873`): `file_transfer_v1`, `text_share_v1`, `device_telemetry_v1`, `digital_wellbeing_v1`; Android (`192.168.29.172:45873`): all 4 + `health_steps_v1` |
| Live Real Device Telemetry (Bidirectional) | **PASS** | Observed on Android Dashboard screenshot: local Android 15 (`100% Full`, `RAM 2.1/3.5 GB`, `43.6 GB free`, `Up 23h 8m`, `Wi-Fi`) + live authenticated Linux peer card (`Ubuntu 26.04.1 LTS`, `94% Discharging`, `CPU 12%`, `89°C`, `RAM 8.4/14.7 GB`, `38.3 GB free`, `Up 9m`, `Wi-Fi (JioFiber-_5G)`) |
| Sensitive Capability Default-OFF Privacy Gate | **PASS** | Android Insights queried Linux `/api/v1/wellbeing` over pinned TLS + ECDSA auth; Linux correctly returned `403 permission_denied` until explicit per-peer opt-in, displaying the privacy notice on Insights |
| Android Usage Access & Health Connect Gating | **PASS** | Verified zero-fake-data permission prompt cards (**Grant Usage Access** & **Connect Health & Step Counter**) render cleanly on Android 15 with zero MethodChannel crashes |
| Vercel `#000000`/`#FFFFFF` UI + Floating Liquid Glass Dock | **PASS** | Verified visually on real Android 15 screenshots: pitch black OLED canvas, Geist bold display headings, monochrome Liquid Glass icons, floating iPhone-style Liquid Glass pill dock with real backdrop refraction and zero RenderFlex overflows |
| Pitch `#000000`/`#FFFFFF` Platform Icons | **PASS** | Updated Linux `.desktop`/SVG icon, Android Adaptive Launcher Icon (all 5 DPIs + `#000000` splash), and Windows multi-size `app_icon.ico` |

---

## Verified Phases 6–9 + Live Step Sensor & Dock Polish (2026-12-13)

| Check | Status | Observed Evidence |
| :--- | :--- | :--- |
| Automated Suite & Analysis | **PASS** | `dart format`: 0 diffs; `flutter analyze`: 0 issues; `flutter test`: **36/36 passed** (including Phase 8 two-peer offline sync, conflict detection, tombstones & 25 MiB TLS benchmark @ **19.3 MiB/s**) |
| Drift Schema v3 → v4 In-Place Upgrade | **PASS** | Upgraded both Linux desktop and physical Android 15 phone in-place; preserved existing pairing (`mahi` ↔ `mahesh`), transfer history (`1.2 MB` & `747 KB`), and identity with zero errors |
| Android Real-Time Step Sensors | **PASS** | `dumpsys sensorservice` confirmed `dev.mahesh.meshdrop.MainActivity` actively registered on BOTH `step_detect (0x01000012, samplingPeriod=0us, batchingPeriod=0us)` AND `step_count (0x01000013, batchingPeriod=0us)` with live `onStepUpdate` MethodChannel push |
| Capability Negotiation (`/api/v1/info`) | **PASS** | Linux (`192.168.29.159:45873`): `file_transfer_v1`, `text_share_v1`, `device_telemetry_v1`, `digital_wellbeing_v1`, `productivity_sync_v1`, `local_ai_assist_v1`; Android (`192.168.29.172:45873`): `file_transfer_v1`, `text_share_v1`, `device_telemetry_v1`, `digital_wellbeing_v1`, `productivity_sync_v1`, `health_steps_v1` |
| Personalized Home, Workspace & Clean Dock | **PASS** | Verified visually via live Android 15 screenshots: shiny horizontal dock line removed, modular Home widgets (live telemetry + transfer history), crisp Vercel Workspace (Tasks/Goals/Habits/Notes/Reminders/Assistant), zero RenderFlex overflows |
