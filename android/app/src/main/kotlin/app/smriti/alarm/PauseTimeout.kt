package app.smriti.alarm

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import app.smriti.data.Repo

/**
 * A paused drill that is not reopened within an hour is closed: an alarm one hour after the pause
 * runs the same tidy-up the app does on start (Repo.compact), so its time is kept if it reached
 * 1 minute, and the "Drill in progress" notification goes away. Resuming, ending or starting a
 * drill cancels the alarm.
 */
object PauseTimeout {
    private fun pending(ctx: Context, flags: Int): PendingIntent? =
        PendingIntent.getBroadcast(ctx, 9400, Intent(ctx, PauseTimeoutReceiver::class.java), flags or PendingIntent.FLAG_IMMUTABLE)

    fun arm(ctx: Context, atMs: Long) {
        val pi = pending(ctx, PendingIntent.FLAG_UPDATE_CURRENT) ?: return
        // Not time-critical: an inexact alarm that may run a few minutes late is fine.
        runCatching { ctx.getSystemService(AlarmManager::class.java).setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMs + 5_000L, pi) }
    }

    fun disarm(ctx: Context) {
        pending(ctx, PendingIntent.FLAG_NO_CREATE)?.let { ctx.getSystemService(AlarmManager::class.java).cancel(it); it.cancel() }
    }
}

class PauseTimeoutReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val repo = Repo.get(context)
        val a = repo.value.active ?: return
        if (!a.pausedTooLong(System.currentTimeMillis())) {
            // Resumed and paused again since: wait for the newer pause's hour.
            if (a.isPaused) PauseTimeout.arm(context, a.pausedAt + app.smriti.data.ActiveSession.PAUSE_LIMIT_MS)
            return
        }
        repo.update { it }   // the tidy-up closes the paused drill and keeps its time if 1 min or more
        if (repo.value.active == null) Notifier.cancelSession(context)
    }
}
