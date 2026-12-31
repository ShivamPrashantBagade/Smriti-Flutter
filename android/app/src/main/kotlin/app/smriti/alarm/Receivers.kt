package app.smriti.alarm

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import app.smriti.data.LiveMode
import app.smriti.data.ModeLogic
import app.smriti.data.Repo
import app.smriti.ui.drill.DrillActivity
import java.time.LocalDate
import java.time.LocalDateTime

/** Fires at drill time (or when a snooze ends) and shows the right kind of reminder. */
class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getStringExtra(Scheduler.EXTRA_ID) ?: return
        try {
            fire(context, id, intent.getBooleanExtra(Scheduler.EXTRA_SNOOZE, false))
        } catch (e: Exception) {
            ReminderLog.add(context, "  ERROR at drill time: ${e.javaClass.simpleName} ${e.message}")
            // Last resort: still try to show the notification.
            runCatching {
                val s = Repo.get(context).value
                s.drills.firstOrNull { it.id == id }?.let { Notifier.showDrill(context, it, ModeLogic.liveMode(s), s.prefs) }
            }
        }
    }

    private fun fire(context: Context, id: String, snooze: Boolean) {
        // A Master Off whose resume time has passed ends first, so this drill can ring.
        runCatching { MasterOffCtl.catchUp(context) }
        val s = Repo.get(context).value
        val drill = s.drills.firstOrNull { it.id == id }
        if (drill == null) { ReminderLog.add(context, "fired for a drill that no longer exists ($id)"); return }
        ReminderLog.add(context, "fired: ${drill.name}${if (snooze) " (after snooze)" else ""}")

        app.smriti.widget.Widgets.refreshSoon(context)
        // Keep the chain going: schedule this drill's next occurrence first.
        if (!snooze) Scheduler.scheduleNext(context, drill, LocalDateTime.now().plusMinutes(1))

        fun skip(why: String) = ReminderLog.add(context, "  skipped: $why")
        if (app.smriti.data.MasterOffLogic.isOff(s)) return skip("Smriti is off (Master Off)")
        if (!s.prefs.remindersOn) return skip("reminders are off")
        if (!drill.enabled) return skip("drill is paused in My schedule")
        if (!drill.scheduled) return skip("drill is not scheduled")
        val today = LocalDate.now()
        if (s.completions.any { it.date == today && it.drillId == id && it.full }) return skip("already done today")
        if (app.smriti.data.dayKey(today, id) in s.skips) return skip("cancelled for today")
        // Don't interrupt a drill that is really running. A paused drill (for example one left with the
        // Home button) or a left-behind session no longer holds back other drills' reminders.
        val a = s.active
        if (a != null && a.isLive(System.currentTimeMillis(), s.drills.firstOrNull { it.id == a.drillId }?.durationMin)) {
            return skip("another drill is running now")
        }

        // The drill has priority over Smriti Bells: silence any bell that is ringing right now.
        Bells.stopRinging(context)

        val mode = ModeLogic.liveMode(s)
        ReminderLog.add(context, "  mode: $mode")
        if (mode == LiveMode.HOME && s.prefs.fullScreenPreferred && Perms.directLaunch(context)) {
            // Home mode: the notification (with its chime) AND the full-screen drill straight away.
            val shown = Notifier.showDrill(context, drill, mode, s.prefs, withFullScreen = false)
            val started = runCatching {
                // The notification already gives the chime; the screen only adds its own cue if it could not.
                context.startActivity(DrillActivity.intent(context, id, DrillActivity.STAGE_REMINDER, office = false, direct = !shown))
            }.isSuccess
            ReminderLog.add(context, "  full screen opened: $started")
            if (!started && !shown) Notifier.showDrill(context, drill, mode, s.prefs)
            return
        }
        if (Notifier.showDrill(context, drill, mode, s.prefs)) return
        // The notification could not be shown (notifications off or this channel blocked): rather than
        // lose the drill, open its reminder screen directly. In Office mode it is silent.
        if (Perms.directLaunch(context)) {
            val ok = runCatching {
                context.startActivity(DrillActivity.intent(context, id, DrillActivity.STAGE_REMINDER,
                    office = mode == LiveMode.OFFICE, direct = mode != LiveMode.OFFICE))
            }.isSuccess
            ReminderLog.add(context, "  opened the drill screen instead: $ok")
        }
    }
}

/** "In 10 min" on the notification. */
class ActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getStringExtra(Scheduler.EXTRA_ID) ?: return
        when (intent.action) {
            ACTION_SNOOZE -> Actions.snooze(context, id, 10)
            ACTION_CANCEL -> Actions.skipToday(context, id)
        }
    }

    companion object {
        const val ACTION_SNOOZE = "app.smriti.action.SNOOZE"
        const val ACTION_CANCEL = "app.smriti.action.CANCEL"
    }
}

/** Alarms are wiped on reboot, app update, and clock changes — put them back. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        // Master Off: a resume time that passed while the phone was off turns Smriti back on now;
        // otherwise the bells stay paused and its notifications are armed again.
        runCatching { MasterOffCtl.catchUp(context) }
        Scheduler.rescheduleAll(context)
        // A drill left paused before the restart still closes an hour after its pause.
        Repo.get(context).value.active?.takeIf { it.isPaused }?.let {
            PauseTimeout.arm(context, it.pausedAt + app.smriti.data.ActiveSession.PAUSE_LIMIT_MS)
        }
        Bells.schedule(context)
        app.smriti.widget.Widgets.refresh(context)
    }
}
