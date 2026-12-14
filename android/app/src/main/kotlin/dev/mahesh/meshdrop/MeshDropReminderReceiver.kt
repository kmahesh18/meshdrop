package dev.mahesh.meshdrop

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import java.util.Calendar

/**
 * Fires local offline MeshDrop reminders with Quiet Hours enforcement,
 * duplicate prevention, and a native 10-minute Snooze action.
 */
class MeshDropReminderReceiver : BroadcastReceiver() {
    companion object {
        const val ACTION_FIRE = "dev.mahesh.meshdrop.ACTION_FIRE_REMINDER"
        const val ACTION_SNOOZE = "dev.mahesh.meshdrop.ACTION_SNOOZE_REMINDER"
        const val EXTRA_ID = "reminder_id"
        const val EXTRA_TITLE = "reminder_title"
        const val EXTRA_BODY = "reminder_body"
        const val EXTRA_CATEGORY = "reminder_category"
        const val EXTRA_QUIET_START = "quiet_start_hour"
        const val EXTRA_QUIET_END = "quiet_end_hour"
        const val PREFS_NAME = "meshdrop_reminders_native"

        fun channelIdFor(category: String): String = when (category) {
            "task" -> "meshdrop_tasks"
            "habit" -> "meshdrop_habits"
            "goal" -> "meshdrop_goals"
            else -> "meshdrop_general"
        }

        fun ensureChannels(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val defs = listOf(
                Triple("meshdrop_tasks", "Tasks", "Task due reminders"),
                Triple("meshdrop_habits", "Habits", "Daily and weekly habit reminders"),
                Triple("meshdrop_goals", "Goals", "Goal progress milestones"),
                Triple("meshdrop_general", "Reminders", "General MeshDrop reminders"),
            )
            for ((id, name, desc) in defs) {
                val channel = NotificationChannel(id, name, NotificationManager.IMPORTANCE_HIGH).apply {
                    description = desc
                }
                nm.createNotificationChannel(channel)
            }
        }

        fun scheduleAlarm(
            context: Context,
            id: String,
            title: String,
            body: String,
            category: String,
            triggerAtMillis: Long,
            quietStartHour: Int,
            quietEndHour: Int,
        ) {
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val intent = Intent(context, MeshDropReminderReceiver::class.java).apply {
                action = ACTION_FIRE
                putExtra(EXTRA_ID, id)
                putExtra(EXTRA_TITLE, title)
                putExtra(EXTRA_BODY, body)
                putExtra(EXTRA_CATEGORY, category)
                putExtra(EXTRA_QUIET_START, quietStartHour)
                putExtra(EXTRA_QUIET_END, quietEndHour)
            }
            val requestCode = id.hashCode()
            val pi = PendingIntent.getBroadcast(
                context,
                requestCode,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )

            // Persist for reboot/timezone restoration
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val packed = "$triggerAtMillis|$category|$quietStartHour|$quietEndHour|$title\u001F$body"
            prefs.edit().putString("rem_$id", packed).apply()

            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !alarmManager.canScheduleExactAlarms()) {
                    alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMillis, pi)
                } else {
                    alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMillis, pi)
                }
            } catch (_: SecurityException) {
                alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMillis, pi)
            }
        }

        fun cancelAlarm(context: Context, id: String) {
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val intent = Intent(context, MeshDropReminderReceiver::class.java).apply {
                action = ACTION_FIRE
            }
            val pi = PendingIntent.getBroadcast(
                context,
                id.hashCode(),
                intent,
                PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
            )
            if (pi != null) {
                alarmManager.cancel(pi)
            }
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            prefs.edit().remove("rem_$id").apply()
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getStringExtra(EXTRA_ID) ?: return
        val title = intent.getStringExtra(EXTRA_TITLE) ?: "MeshDrop Reminder"
        val body = intent.getStringExtra(EXTRA_BODY) ?: ""
        val category = intent.getStringExtra(EXTRA_CATEGORY) ?: "general"
        val quietStart = intent.getIntExtra(EXTRA_QUIET_START, -1)
        val quietEnd = intent.getIntExtra(EXTRA_QUIET_END, -1)

        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        if (intent.action == ACTION_SNOOZE) {
            nm.cancel(id.hashCode())
            val tenMinLater = System.currentTimeMillis() + 10 * 60 * 1000L
            scheduleAlarm(context, id, title, body, category, tenMinLater, quietStart, quietEnd)
            return
        }

        // Duplicate prevention (ignore if fired within last 45 seconds)
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val lastFired = prefs.getLong("fired_$id", 0L)
        val now = System.currentTimeMillis()
        if (now - lastFired < 45_000L) return

        // Quiet hours check: if currently in quiet window, defer until quietEnd
        if (quietStart in 0..23 && quietEnd in 0..23 && quietStart != quietEnd) {
            val hour = Calendar.getInstance().get(Calendar.HOUR_OF_DAY)
            val inQuiet = if (quietStart < quietEnd) {
                hour >= quietStart && hour < quietEnd
            } else {
                hour >= quietStart || hour < quietEnd
            }
            if (inQuiet) {
                val cal = Calendar.getInstance().apply {
                    if (hour >= quietStart && quietStart > quietEnd) {
                        add(Calendar.DAY_OF_YEAR, 1)
                    }
                    set(Calendar.HOUR_OF_DAY, quietEnd)
                    set(Calendar.MINUTE, 0)
                    set(Calendar.SECOND, 5)
                }
                scheduleAlarm(context, id, title, body, category, cal.timeInMillis, quietStart, quietEnd)
                return
            }
        }

        prefs.edit().putLong("fired_$id", now).apply()
        ensureChannels(context)

        val openIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val openPi = PendingIntent.getActivity(
            context,
            id.hashCode(),
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val snoozeIntent = Intent(context, MeshDropReminderReceiver::class.java).apply {
            action = ACTION_SNOOZE
            putExtra(EXTRA_ID, id)
            putExtra(EXTRA_TITLE, title)
            putExtra(EXTRA_BODY, body)
            putExtra(EXTRA_CATEGORY, category)
            putExtra(EXTRA_QUIET_START, quietStart)
            putExtra(EXTRA_QUIET_END, quietEnd)
        }
        val snoozePi = PendingIntent.getBroadcast(
            context,
            id.hashCode() xor 0x5A5A,
            snoozeIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val notification = NotificationCompat.Builder(context, channelIdFor(category))
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body.ifEmpty { "MeshDrop local reminder" })
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .setContentIntent(openPi)
            .addAction(0, "Snooze 10m", snoozePi)
            .build()

        nm.notify(id.hashCode(), notification)
    }
}
