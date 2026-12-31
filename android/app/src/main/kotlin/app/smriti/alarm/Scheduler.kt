package app.smriti.alarm

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import app.smriti.data.Drill
import app.smriti.data.Repo
import app.smriti.data.toEpochMs
import java.time.LocalDateTime

/**
 * One exact alarm per enabled drill (its next occurrence), plus one per active snooze.
 * Falls back to inexact alarms when "Alarms & reminders" access is off.
 */
object Scheduler {
    const val ACTION_FIRE = "app.smriti.action.FIRE"
    const val EXTRA_ID = "drill_id"
    const val EXTRA_SNOOZE = "snooze"

    private fun pending(ctx: Context, id: String, snooze: Boolean, flags: Int): PendingIntent? {
        val intent = Intent(ctx, AlarmReceiver::class.java)
            .setAction(ACTION_FIRE)
            .setData(Uri.parse("smriti://alarm/$id/" + if (snooze) "snooze" else "main"))
            .putExtra(EXTRA_ID, id)
            .putExtra(EXTRA_SNOOZE, snooze)
        return PendingIntent.getBroadcast(ctx, 0, intent, flags or PendingIntent.FLAG_IMMUTABLE)
    }

    fun nextTime(d: Drill, after: LocalDateTime): LocalDateTime? {
        for (i in 0..7) {
            val date = after.toLocalDate().plusDays(i.toLong())
            if (!d.runsOn(date)) continue
            val t = date.atTime(d.hour, d.minute)
            if (t.isAfter(after)) return t
        }
        return null
    }

    fun rescheduleAll(ctx: Context) {
        val s = Repo.get(ctx).value
        s.drills.forEach { scheduleNext(ctx, it, LocalDateTime.now()) }
        val now = System.currentTimeMillis()
        for ((key, until) in s.snoozes) {
            val id = key.substringAfter('|')
            if (until > now && s.prefs.remindersOn) scheduleSnooze(ctx, id, until)
        }
    }

    fun schedule(ctx: Context, d: Drill) = scheduleNext(ctx, d, LocalDateTime.now())

    fun scheduleNext(ctx: Context, d: Drill, after: LocalDateTime) {
        cancel(ctx, d.id, snooze = false)
        val s = Repo.get(ctx).value
        if (!d.enabled || !d.scheduled || !s.prefs.remindersOn) return
        val t = nextTime(d, after) ?: return
        val pi = pending(ctx, d.id, false, PendingIntent.FLAG_UPDATE_CURRENT) ?: return
        val exact = setAlarm(ctx, t.toEpochMs(), pi)
        ReminderLog.add(ctx, "alarm set: ${d.name} at ${t.toLocalDate()} ${t.toLocalTime()}${if (exact) "" else " (inexact: exact alarms not allowed)"}")
    }

    fun scheduleSnooze(ctx: Context, id: String, atMs: Long) {
        val pi = pending(ctx, id, true, PendingIntent.FLAG_UPDATE_CURRENT) ?: return
        setAlarm(ctx, atMs, pi)
    }

    fun cancel(ctx: Context, id: String, snooze: Boolean) {
        val pi = pending(ctx, id, snooze, PendingIntent.FLAG_NO_CREATE) ?: return
        ctx.getSystemService(AlarmManager::class.java).cancel(pi)
        pi.cancel()
    }

    fun cancelAllFor(ctx: Context, id: String) {
        cancel(ctx, id, false)
        cancel(ctx, id, true)
    }

    /** Returns true when the alarm is exact. */
    private fun setAlarm(ctx: Context, atMs: Long, pi: PendingIntent): Boolean {
        val am = ctx.getSystemService(AlarmManager::class.java)
        val exact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || am.canScheduleExactAlarms()
        return try {
            if (exact) am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMs, pi)
            else am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMs, pi)
            exact
        } catch (e: SecurityException) {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMs, pi)
            false
        }
    }
}
