# MeshDrop Hardware & Platform Capability Matrix

Verified against the primary development & testing devices:
- **Linux Laptop**: Ubuntu 26.04.1 LTS, GNOME on Wayland (`XDG_SESSION_TYPE=wayland`), Intel 13th Gen + Iris Xe.
- **Android Smartphone**: Android 15 (API 35, `android-arm64`), native Health Connect & MediaTek hardware step counter.

---

## 1. Capability Availability, APIs & Restrictions

| Capability ID | Feature | Ubuntu 26.04 (GNOME Wayland) | Android 15 (API 35) | Explicit Consent / Permission |
| :--- | :--- | :--- | :--- | :--- |
| `file_transfer_v1` | Streamed TLS file transfer + SHA-256 | Supported (`dart:io` HTTPS + `file_picker` + `desktop_drop`) | Supported (`dart:io` HTTPS + Scoped Storage SAF + app-scoped Downloads) | Paired peer + per-transfer Accept/Reject |
| `text_share_v1` | Secure text sharing | Supported (explicit Copy) | Supported (explicit Copy) | Paired peer + explicit user Copy |
| `device_telemetry_v1` | Battery, charging, RAM, storage, uptime, OS, network, Linux CPU & temp | **Supported**: `/sys/class/power_supply/BAT0`, `/proc/stat`, `/sys/class/thermal/thermal_zone*` (`x86_pkg_temp`), `/proc/meminfo`, `df -B1 /`, `/proc/uptime`, `/etc/os-release` | **Supported**: Kotlin `BatteryManager`, `ActivityManager.MemoryInfo`, `StatFs`, `SystemClock.elapsedRealtime()`, `Build`, `ConnectivityManager` | Paired peer + per-device `device_telemetry_v1` toggle |
| `digital_wellbeing_v1` | Screen time, per-app usage, weekly stats, unlocks, active intervals | **Supported (2 tiers)**: (1) Local **ActivityWatch** (`127.0.0.1:5600`) when running for per-app window stats; (2) Native **GNOME Wayland** `org.gnome.Mutter.IdleMonitor` via `gdbus` for active/idle screen time without root or X11 | **Supported**: Kotlin `UsageStatsManager` (`queryUsageStats` + `queryEvents` for foreground intervals & `KEYGUARD_HIDDEN` unlocks) | Android: `PACKAGE_USAGE_STATS` (system Usage Access settings) + **Per-device opt-in toggle (default OFF)** |
| `health_steps_v1` | Daily steps, 7-day step history, distance, goals | Consumer (displays authorized phone health metrics; does not collect steps) | **Supported (2 tiers)**: (1) Native **Android Health Connect** (`androidx.health.connect:connect-client` — `StepsRecord`, `DistanceRecord`); (2) Hardware **`Sensor.TYPE_STEP_COUNTER`** fallback | Android: Health Connect `READ_STEPS` / `READ_DISTANCE` or `ACTIVITY_RECOGNITION` + **Per-device opt-in toggle (default OFF)** |

---

## 2. Platform Restrictions & Engineering Alternatives

1. **GNOME Wayland Window Inspection**:
   - *Restriction*: Wayland intentionally isolates active window titles from arbitrary apps for security (unlike X11 `xdotool`).
   - *Alternative*: MeshDrop supports local **ActivityWatch** (`aw-server` on `localhost:5600`) for users who install a GNOME Shell watcher extension, and falls back natively to `org.gnome.Mutter.IdleMonitor` (`GetIdletime` over session D-Bus) to track real active desktop sessions and compute overlap-aware cross-device screen time without root or insecure hooks.
2. **Android 15 UsageStatsManager**:
   - *Restriction*: `PACKAGE_USAGE_STATS` cannot be granted via a standard runtime dialog; the user must explicitly enable MeshDrop in Android's **Usage Access** system settings.
   - *Design*: MeshDrop checks `AppOpsManager.OPSTR_GET_USAGE_STATS` cleanly, shows a clear explanatory permission card with a one-tap **Open Usage Access Settings** button, and never displays simulated numbers when ungranted.
3. **Android 15 Health Connect & Step Sensor**:
   - *Restriction*: Health Connect requires declared `android.permission.health.*` manifest entries, an `ACTION_SHOW_PERMISSIONS_RATIONALE` / `VIEW_PERMISSION_USAGE` activity intent filter, and explicit user grant inside Health Connect's system UI.
   - *Fallback*: If Health Connect is not granted or has zero records yet, MeshDrop offers a transparent fallback to the device's hardware `Sensor.TYPE_STEP_COUNTER` (requiring `ACTIVITY_RECOGNITION` runtime permission), clearly labeling the active data source (`Health Connect` vs `Step Counter Sensor`).
4. **Zero Runtime ADB Dependency**:
   - All Phase 4 and Phase 5 features operate strictly over encrypted, ECDSA-authenticated local LAN HTTPS/UDP connections after USB is completely disconnected.
