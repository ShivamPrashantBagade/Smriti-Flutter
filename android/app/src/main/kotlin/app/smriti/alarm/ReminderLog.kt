package app.smriti.alarm

import android.app.NotificationManager
import android.content.Context
import android.os.Build
import app.smriti.data.Repo
import java.io.File
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter

/**
 * A short on-phone log of what happened to each drill reminder: when its alarm was set, when it
 * fired, what SMRITI decided, and whether Android accepted the notification. Kept to the last 200
 * lines. Shown in Settings › Help › Reminder check and sent with feedback, so a missed reminder can be
 * explained instead of guessed at.
 */
object ReminderLog {
    private const val KEEP = 200
    private val TS: DateTimeFormatter = DateTimeFormatter.ofPattern("dd MMM HH:mm:ss")

    private fun file(ctx: Context) = File(ctx.filesDir, "reminder_log.txt")

    @Synchronized
    fun add(ctx: Context, line: String) {
        runCatching {
            val f = file(ctx)
            val lines = (if (f.exists()) f.readLines() else emptyList()) + "${LocalDateTime.now().format(TS)}  $line"
            f.writeText(lines.takeLast(KEEP).joinToString("\n") + "\n")
        }
    }

    fun read(ctx: Context): String = runCatching { file(ctx).takeIf { it.exists() }?.readText() }.getOrNull().orEmpty()

    fun clear(ctx: Context) { runCatching { file(ctx).delete() } }

    /** The phone's current reminder settings, one per line. */
    fun health(ctx: Context): String {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        val s = Repo.get(ctx).value
        Notifier.ensureChannels(ctx)
        fun ch(id: String): String = nm.getNotificationChannel(id)?.let { c ->
            val imp = when (c.importance) {
                NotificationManager.IMPORTANCE_NONE -> "OFF"
                NotificationManager.IMPORTANCE_MIN -> "min"
                NotificationManager.IMPORTANCE_LOW -> "low (silent)"
                NotificationManager.IMPORTANCE_DEFAULT -> "default"
                NotificationManager.IMPORTANCE_HIGH -> "high (pop-up)"
                else -> c.importance.toString()
            }
            "$imp, sound ${if (c.sound != null) "on" else "none"}"
        } ?: "missing"
        val mode = app.smriti.data.ModeLogic.liveMode(s)
        return buildString {
            appendLine("Mode now: $mode · reminders ${if (s.prefs.remindersOn) "on" else "OFF"} · sound ${if (s.prefs.sound) "on" else "off"}")
            appendLine("Notifications allowed: ${Notifier.permissionOk(ctx)} · app notifications on: ${Perms.notifications(ctx)}")
            val ns = app.smriti.data.NotifSounds.of(s.prefs.notifSound)
            appendLine("Reminder sound: ${ns.label}")
            appendLine("Sound channel: ${ch(Notifier.soundChannel(ns.key, true))}")
            appendLine("Sound (no vibration) channel: ${ch(Notifier.soundChannel(ns.key, false))}")
            appendLine("Silent taps channel: ${ch(Notifier.CH_TAPS)}")
            appendLine("Exact alarms: ${Perms.exactAlarms(ctx)} · full screen: ${Perms.fullScreen(ctx)} · display over apps: ${Perms.directLaunch(ctx)}")
            appendLine("Drill in progress: ${s.active?.let { "${it.drillId} (${if (it.isPaused) "paused" else "running"})" } ?: "none"}")
            appendLine("Android ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT}) · ${Build.MANUFACTURER} ${Build.MODEL}")
        }
    }
}
