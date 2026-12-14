# 10 — Android & Linux Native Integration

## What It Does & Why It Was Selected
While 95%+ of MeshDrop is shared cross-platform Dart, OS networking and filesystem boundaries require targeted native integration on Android and Linux.

## How It Works in MeshDrop
### Android (`android/app/src/main/`)
- **Permissions (`AndroidManifest.xml`)**:
  - `INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE`
  - `CHANGE_WIFI_MULTICAST_STATE` (required for `WifiManager.MulticastLock`)
  - `NEARBY_WIFI_DEVICES` with `android:usesPermissionFlags="neverForLocation"` (modern Android 13+ local discovery without requesting GPS location).
- **MulticastLock (`MainActivity.kt`)**: Exposes a `MethodChannel("dev.mahesh.meshdrop/platform")` with `acquireMulticastLock` and `releaseMulticastLock`, automatically releasing the lock in `onDestroy()` to prevent battery drain.
- **Scoped Storage**: Uses `file_picker` v13 (`pickFiles` / `pickDirectory`) and `path_provider` app/downloads directories rather than legacy broad external storage permissions.

### Linux Desktop
- **Drag-and-Drop**: `desktop_drop` (`DropTarget`) enables dropping files straight onto the Dashboard.
- **Secure Storage**: `flutter_secure_storage` uses `libsecret` (GNOME Keyring / KWallet), with an automatic `0600` isolated file fallback (`IsolatedFileSecretStore`) in `--data-dir` mode.
- **Opening Folders**: `PlatformService.openContainingFolder` invokes `xdg-open` on Linux and `explorer` on Windows.

## Key Source Files
- `android/app/src/main/AndroidManifest.xml`
- `android/app/src/main/kotlin/dev/mahesh/meshdrop/MainActivity.kt`
- `lib/core/platform/platform_service.dart`

## Interview Q&A
- **Q: Why does Android drop UDP multicast packets by default unless an app acquires a `MulticastLock`?**
  - **A**: To save Wi-Fi radio battery, Android's Wi-Fi chip filters out multicast traffic in hardware unless an active app explicitly requests `WifiManager.MulticastLock` (and releases it when paused/destroyed).

## Hands-On Exercise
Connect an Android device via USB (`adb devices`), inspect `adb logcat | grep MeshDrop`, and observe `acquireMulticastLock` being called when MeshDrop enters the foreground and `releaseMulticastLock` when backgrounded.
