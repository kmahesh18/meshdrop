package dev.mahesh.meshdrop

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Restores persisted local MeshDrop reminders after device reboot or timezone/clock change.
 */
class MeshDropBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        if (action != Intent.ACTION_BOOT_COMPLETED &&
            action != Intent.ACTION_TIMEZONE_CHANGED &&
            action != Intent.ACTION_TIME_CHANGED
        ) {
            return
        }
        val prefs = context.getSharedPreferences(
            MeshDropReminderReceiver.PREFS_NAME,
            Context.MODE_PRIVATE,
        )
        val now = System.currentTimeMillis()
        for ((key, value) in prefs.all) {
            if (!key.startsWith("rem_") || value !is String) continue
            val id = key.removePrefix("rem_")
            val parts = value.split("|", limit = 5)
            if (parts.size < 5) continue
            val triggerMs = parts[0].toLongOrNull() ?: continue
            if (triggerMs <= now) continue
            val category = parts[1]
            val quietStart = parts[2].toIntOrNull() ?: -1
            val quietEnd = parts[3].toIntOrNull() ?: -1
            val textParts = parts[4].split("\u001F", limit = 2)
            val title = textParts.getOrElse(0) { "MeshDrop Reminder" }
            val body = textParts.getOrElse(1) { "" }
            MeshDropReminderReceiver.scheduleAlarm(
                context,
                id,
                title,
                body,
                category,
                triggerMs,
                quietStart,
                quietEnd,
            )
        }
    }
}
