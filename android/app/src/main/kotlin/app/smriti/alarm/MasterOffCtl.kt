package app.smriti.alarm

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import app.smriti.R
import app.smriti.data.MasterOff
import app.smriti.data.MasterOffLogic
import app.smriti.data.OffEvent
import app.smriti.data.Repo
import app.smriti.i18n.L
import app.smriti.ui.MainActivity

/**
 * Turns Master Off on, off and changes it, and sends its few notifications: the evening before it starts, when a
 * scheduled one starts, the evening before it ends, when it ends (Smriti turns itself back on), and the check-ins
 * of an open-ended one (day 3, day 7, then weekly). One alarm is armed at a time, for the next of these.
 * They have their own notification category, so muting Smriti Bells or drill reminders does not hide them.
 */
object MasterOffCtl {
    const val CHANNEL = "smriti_master_off"
    private const val NOTIF_ID = 5150
    private const val ACTION_ALARM = "app.smriti.action.MO_ALARM"
    const val ACTION_ON = "app.smriti.action.MO_ON"
    const val ACTION_KEEP = "app.smriti.action.MO_KEEP"
    const val ACTION_CANCEL = "app.smriti.action.MO_CANCEL"
    /** Opens Today with the Master Off set-up sheet. */
    const val ROUTE = "masteroff"
    private const val ACCENT = 0xFF2C6A66.toInt()

    // ---------- changes made by the user ----------

    /** Smriti is on again: from the golden card, Settings, the mode sheet ([fromNotification] false) or a notification. */
    fun turnOn(ctx: Context, fromNotification: Boolean) {
        if (Repo.get(ctx).value.masterOff == null) { cancelNotification(ctx); return }
        clear(ctx)
        if (fromNotification) post(ctx, L.t("Smriti is on again 🙏"), MasterOffLogic.nextDrillLine(Repo.get(ctx).value),
            timeoutMs = 30 * 60_000L)
    }

    /** A Master Off that has not started yet is cancelled. */
    fun cancelScheduled(ctx: Context, fromNotification: Boolean) {
        val m = Repo.get(ctx).value.masterOff
        if (m == null || !m.isScheduled(System.currentTimeMillis())) { cancelNotification(ctx); return }
        clear(ctx)
        if (fromNotification) post(ctx, L.t("Scheduled Master Off cancelled"), null, timeoutMs = 10 * 60_000L)
    }

    /** "Keep off" on a check-in: nothing changes, and the next check-in follows the schedule. */
    fun keepOff(ctx: Context) = cancelNotification(ctx)

    private fun clear(ctx: Context) {
        Repo.get(ctx).update { it.copy(masterOff = null) }
        cancelNotification(ctx)
        applyChange(ctx)
    }

    /** Drill alarms, bells and widgets follow the new state; the next Master Off notification is armed. */
    private fun applyChange(ctx: Context) {
        Scheduler.rescheduleAll(ctx)
        Bells.schedule(ctx)
        arm(ctx)
        app.smriti.widget.Widgets.refreshSoon(ctx)
    }

    /** Smriti has just gone off: stop a bell that is ringing and take away drill reminders that are showing. */
    fun quietNow(ctx: Context) {
        Bells.stopRinging(ctx)
        runCatching { NotificationManagerCompat.from(ctx).cancel(Bells.NOTIF_ID) }
        Repo.get(ctx).value.drills.forEach { Notifier.cancelDrill(ctx, it.id) }
    }

    // ---------- time passing ----------

    /**
     * Sends what is due and arms the next alarm. Runs at each Master Off alarm, when the phone starts, and when the
     * app opens, so a resume time that passed while the phone was off still turns Smriti back on.
     */
    @Synchronized
    fun catchUp(ctx: Context) {
        val repo = Repo.get(ctx)
        val m = repo.value.masterOff ?: run { disarm(ctx); return }
        val now = System.currentTimeMillis()
        if (m.hasEnded(now)) {
            // The resume time has come: Smriti switches itself on and says welcome back.
            clear(ctx)
            val next = MasterOffLogic.nextDrillLine(repo.value)
            post(ctx, L.t("Welcome back 🙏"), (L.t("Smriti is on again.") + " " + next).trim(), timeoutMs = 0L)
            return
        }
        val due = MasterOffLogic.dueEvents(m, now)
        if (due.isNotEmpty()) {
            repo.update { s -> s.copy(masterOff = s.masterOff?.copy(handledTo = now)) }
            // Only the newest is sent: after a long time with the phone off, one message is enough.
            notifyEvent(ctx, m, due.last().second)
            if (due.any { it.second == OffEvent.START }) quietNow(ctx)
            Scheduler.rescheduleAll(ctx)
            Bells.schedule(ctx)
        }
        arm(ctx)
    }

    private fun notifyEvent(ctx: Context, m: MasterOff, e: OffEvent) {
        val greet = MasterOffLogic.greeting(m.reason)
        when (e) {
            OffEvent.EVE_START -> post(ctx, L.t("Master Off starts tomorrow at {1}", MasterOffLogic.timeText(m.startAt)), greet,
                actions = listOf(L.t("Change") to openSheet(ctx), L.t("Cancel") to broadcast(ctx, ACTION_CANCEL)))
            OffEvent.START -> post(ctx, L.t("Smriti is off now"),
                greet + " " + if (m.endAt != 0L) L.t("Back on {1}.", MasterOffLogic.whenText(m.endAt)) else L.t("Turn it on whenever you're ready."),
                actions = listOf(L.t("Turn on now") to broadcast(ctx, ACTION_ON)))
            OffEvent.EVE_END -> post(ctx, L.t("Smriti turns back on tomorrow at {1} 🙏", MasterOffLogic.timeText(m.endAt)), null,
                actions = listOf(L.t("Turn on now") to broadcast(ctx, ACTION_ON), L.t("Change date") to openSheet(ctx)))
            OffEvent.CHECK_3 -> post(ctx, L.t("Smriti has been off for 3 days"), L.t("Ready to start your Smriti Bells and drills again?"),
                actions = checkInActions(ctx))
            OffEvent.CHECK_7 -> post(ctx, L.t("Smriti has been off for a week"), L.t("Turn it on whenever you're ready 🙏"),
                actions = checkInActions(ctx))
            OffEvent.CHECK_WEEK -> post(ctx, L.t("Smriti is still off"), L.t("Your drills are waiting for you 🙏"),
                actions = checkInActions(ctx))
            OffEvent.END -> Unit   // handled in catchUp (Smriti turns itself on)
        }
    }

    private fun checkInActions(ctx: Context) =
        listOf(L.t("Turn on") to broadcast(ctx, ACTION_ON), L.t("Keep off") to broadcast(ctx, ACTION_KEEP))

    // ---------- the alarm ----------

    private fun alarmIntent(ctx: Context, flags: Int): PendingIntent? =
        PendingIntent.getBroadcast(ctx, 9500, Intent(ctx, MasterOffReceiver::class.java).setAction(ACTION_ALARM),
            flags or PendingIntent.FLAG_IMMUTABLE)

    fun arm(ctx: Context) {
        val m = Repo.get(ctx).value.masterOff ?: run { disarm(ctx); return }
        val next = MasterOffLogic.nextEvent(m, System.currentTimeMillis()) ?: run { disarm(ctx); return }
        val pi = alarmIntent(ctx, PendingIntent.FLAG_UPDATE_CURRENT) ?: return
        val am = ctx.getSystemService(AlarmManager::class.java)
        val exact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || am.canScheduleExactAlarms()
        try {
            if (exact) am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.first, pi)
            else am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.first, pi)
        } catch (e: SecurityException) {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.first, pi)
        }
        ReminderLog.add(ctx, "Master Off: next ${next.second} at ${app.smriti.data.epochToLocal(next.first)}")
    }

    private fun disarm(ctx: Context) {
        alarmIntent(ctx, PendingIntent.FLAG_NO_CREATE)?.let { ctx.getSystemService(AlarmManager::class.java).cancel(it); it.cancel() }
    }

    // ---------- notifications ----------

    private fun ensureChannel(ctx: Context) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        if (nm.getNotificationChannel(CHANNEL) != null) return
        nm.createNotificationChannel(NotificationChannel(CHANNEL, L.t("Master Off"), NotificationManager.IMPORTANCE_DEFAULT).apply {
            description = L.t("When Smriti turns off and back on, and gentle check-ins while it is off.")
            setShowBadge(false)
        })
    }

    private fun broadcast(ctx: Context, action: String): PendingIntent =
        PendingIntent.getBroadcast(ctx, action.hashCode() and 0xFFFF,
            Intent(ctx, MasterOffReceiver::class.java).setAction(action),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    private fun route(ctx: Context, code: Int, route: String?): PendingIntent =
        PendingIntent.getActivity(ctx, code,
            Intent(ctx, MainActivity::class.java)
                .setData(Uri.parse("smriti://route/${route ?: "today"}"))
                .apply { if (route != null) putExtra(MainActivity.EXTRA_ROUTE, route) }
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    private fun openSheet(ctx: Context) = route(ctx, 9502, ROUTE)

    private fun post(ctx: Context, title: String, body: String?, actions: List<Pair<String, PendingIntent>> = emptyList(), timeoutMs: Long = 0L) {
        val can = Build.VERSION.SDK_INT < 33 ||
            ContextCompat.checkSelfPermission(ctx, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        if (!can) { ReminderLog.add(ctx, "Master Off: notification not allowed ($title)"); return }
        ensureChannel(ctx)
        val b = NotificationCompat.Builder(ctx, CHANNEL)
            .setSmallIcon(R.drawable.ic_smriti_mono)
            .setColor(ACCENT)
            .setContentTitle(title)
            .setCategory(NotificationCompat.CATEGORY_STATUS)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setAutoCancel(true)
            .setContentIntent(route(ctx, 9501, null))
        if (!body.isNullOrBlank()) b.setContentText(body).setStyle(NotificationCompat.BigTextStyle().bigText(body))
        actions.forEach { (label, pi) -> b.addAction(0, label, pi) }
        if (actions.isEmpty() && timeoutMs == 0L) b.addAction(0, L.t("Open Smriti"), route(ctx, 9503, null))
        if (timeoutMs > 0L) b.setTimeoutAfter(timeoutMs)
        runCatching { NotificationManagerCompat.from(ctx).notify(NOTIF_ID, b.build()) }
            .onFailure { ReminderLog.add(ctx, "Master Off: notification failed ${it.javaClass.simpleName}") }
        ReminderLog.add(ctx, "Master Off: notified \"$title\"")
    }

    fun cancelNotification(ctx: Context) {
        runCatching { NotificationManagerCompat.from(ctx).cancel(NOTIF_ID) }
    }
}

/** The Master Off alarm and the buttons on its notifications. */
class MasterOffReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            MasterOffCtl.ACTION_ON -> MasterOffCtl.turnOn(context, fromNotification = true)
            MasterOffCtl.ACTION_KEEP -> MasterOffCtl.keepOff(context)
            MasterOffCtl.ACTION_CANCEL -> MasterOffCtl.cancelScheduled(context, fromNotification = true)
            else -> MasterOffCtl.catchUp(context)
        }
    }
}
