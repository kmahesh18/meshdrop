# Native Local Notification Scheduling (Phase 7)

MeshDrop schedules all task, habit, goal, and general reminders **100% locally** without Firebase Cloud Messaging (FCM) or any cloud push service.

## Android (API 35 / Android 15)
- **Implementation**: `android/app/src/main/kotlin/dev/mahesh/meshdrop/MeshDropReminderReceiver.kt` + `MeshDropBootReceiver.kt`.
- **Scheduling**: Uses `AlarmManager.setExactAndAllowWhileIdle` when `canScheduleExactAlarms()` is permitted, gracefully falling back to `setAndAllowWhileIdle` otherwise.
- **Channels**: Separate notification channels for `Tasks`, `Habits`, `Goals`, and `Reminders`.
- **Snooze**: Native notification action button (**Snooze 10m**) reschedules directly in the broadcast receiver without even opening the UI.
- **Quiet Hours**: Evaluated locally inside `MeshDropReminderReceiver`; reminders firing during quiet hours are automatically deferred to the configured end hour.
- **Duplicate Prevention**: Tracks `fired_<id>` timestamps in `SharedPreferences` and ignores duplicate triggers within a 45-second window.
- **Reboot & Timezone Restoration**: `MeshDropBootReceiver` listens to `BOOT_COMPLETED`, `TIMEZONE_CHANGED`, and `TIME_SET` to restore persisted enabled alarms automatically.
- **OS Limitation**: Aggressive OEM battery savers (such as Xiaomi HyperOS autostart restrictions) may defer `BOOT_COMPLETED` broadcasts until the user enables Autostart or disables battery optimization for MeshDrop.

## Linux Desktop (Ubuntu 26.04 GNOME Wayland)
- **Implementation**: `ProductivityService._checkLinuxDueReminders()` + `PlatformService.showLinuxNotification()` (`notify-send` / `org.freedesktop.Notifications` D-Bus daemon).
- **Quiet Hours & Duplicate Prevention**: Enforced identically in Dart (60-second dedup window + configured quiet hour range).
- **OS Limitation**: Because MeshDrop does not install a privileged system daemon or systemd user timer in Phase 7, Linux desktop notifications fire while MeshDrop is running (system-tray background persistence is planned for a future background-services milestone).
