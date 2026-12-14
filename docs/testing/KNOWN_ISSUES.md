# MeshDrop Known Issues & Platform Notes

1. **`desktop_drop` Kotlin Gradle Plugin warning**: Flutter 3.50 logs a non-fatal build warning that `desktop_drop 0.8.4` still applies legacy KGP instead of Built-in Kotlin. Tracked for upstream plugin update.
2. **GNOME Wayland per-app window tracking**: Wayland restricts arbitrary apps from inspecting active window titles. MeshDrop natively tracks active desktop time via `org.gnome.Mutter.IdleMonitor` (`gdbus`) and automatically upgrades to full per-app Linux tracking when local ActivityWatch (`aw-server` on `127.0.0.1:5600`) is running.
3. **Xiaomi / HyperOS USB APK installation**: Installing debug APKs via `adb install` requires enabling **Install via USB** in Developer Options and tapping **Install** on the on-screen confirmation prompt.
4. **Windows build validation**: Configured in `.github/workflows/ci.yml` (`windows-latest`), not yet tested on a physical Windows 11 installation.
