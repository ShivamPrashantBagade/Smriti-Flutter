package app.smriti.alarm

import android.content.Context
import app.smriti.data.ActiveSession
import app.smriti.data.Completion
import app.smriti.data.Drill
import app.smriti.data.Prefs
import app.smriti.data.Repo
import app.smriti.data.dayKey
import app.smriti.data.findDrill
import java.time.LocalDate

/** State changes that also need alarms or notifications kept in step. */
object Actions {

    fun saveDrill(ctx: Context, d: Drill) {
        Repo.get(ctx).update { s ->
            val drills = if (s.drills.any { it.id == d.id }) s.drills.map { if (it.id == d.id) d else it } else s.drills + d
            s.copy(drills = drills)
        }
        Scheduler.schedule(ctx, d)
    }

    fun setEnabled(ctx: Context, id: String, on: Boolean) {
        val d = Repo.get(ctx).value.drills.firstOrNull { it.id == id } ?: return
        saveDrill(ctx, d.copy(enabled = on))
    }

    /** Discover › Add to My drills: the drill joins My drills, not yet scheduled. Returns its new id. */
    fun addFromCatalogue(ctx: Context, d: app.smriti.data.CatalogueDrill): String {
        val existing = Repo.get(ctx).value.drills.firstOrNull { it.source == d.id }
        if (existing != null) return existing.id
        val drill = app.smriti.data.Catalogue.toDrill(d)
        Repo.get(ctx).update { s -> s.copy(drills = s.drills + drill) }
        return drill.id
    }

    /** Schedule sheet › Save. [once] = the single date for Repeat "Once"; otherwise it repeats on [days]. */
    fun setSchedule(ctx: Context, id: String, minuteOfDay: Int, days: Int, once: LocalDate?) {
        val d = Repo.get(ctx).value.drills.firstOrNull { it.id == id } ?: return
        saveDrill(ctx, d.copy(
            hour = minuteOfDay / 60, minute = minuteOfDay % 60,
            days = if (days == 0) app.smriti.data.ALL_DAYS else days, once = once,
            fullScreen = true, scheduled = true, enabled = true,
        ))
    }

    /** My schedule › swipe: the drill leaves the schedule but stays in My drills. */
    fun unschedule(ctx: Context, id: String) {
        val d = Repo.get(ctx).value.drills.firstOrNull { it.id == id } ?: return
        saveDrill(ctx, d.copy(scheduled = false, once = null))
        Scheduler.cancelAllFor(ctx, id)
        Notifier.cancelDrill(ctx, id)
    }

    fun markDiscoverSeen(ctx: Context) {
        val latest = app.smriti.data.Catalogue.latestRelease(ctx)
        if (Repo.get(ctx).value.discoverSeen < latest) Repo.get(ctx).update { it.copy(discoverSeen = latest) }
    }

    /** End of onboarding: the starter drills the user switched off are left out of My drills. */
    fun finishOnboarding(ctx: Context) {
        val off = Repo.get(ctx).value.drills.filter { !it.enabled && it.id.startsWith("seed-") }
        off.forEach { Scheduler.cancelAllFor(ctx, it.id) }
        Repo.get(ctx).update { s ->
            s.copy(drills = s.drills.filter { d -> off.none { it.id == d.id } }, prefs = s.prefs.copy(onboarded = true))
        }
        Scheduler.rescheduleAll(ctx)
    }

    fun deleteDrill(ctx: Context, id: String) {
        Repo.get(ctx).update { s -> s.copy(drills = s.drills.filter { it.id != id }) }
        Scheduler.cancelAllFor(ctx, id)
        Notifier.cancelDrill(ctx, id)
    }

    fun updatePrefs(ctx: Context, f: (Prefs) -> Prefs) {
        Repo.get(ctx).update { it.copy(prefs = f(it.prefs)) }
        Scheduler.rescheduleAll(ctx)
    }

    fun snooze(ctx: Context, drillId: String, minutes: Int = 10) {
        val until = System.currentTimeMillis() + minutes * 60_000L
        Repo.get(ctx).update { it.copy(snoozes = it.snoozes + (dayKey(LocalDate.now(), drillId) to until)) }
        Scheduler.scheduleSnooze(ctx, drillId, until)
        Notifier.cancelDrill(ctx, drillId)
    }

    /**
     * "Cancel drill" on the reminder: no more reminders or snoozes for this drill today.
     * The drill stays on Today ("Skipped · start anytime") and can still be started from there.
     */
    fun skipToday(ctx: Context, drillId: String) {
        val key = dayKey(LocalDate.now(), drillId)
        Repo.get(ctx).update { s -> s.copy(skips = s.skips + key, snoozes = s.snoozes - key) }
        Scheduler.cancel(ctx, drillId, snooze = true)
        Notifier.cancelDrill(ctx, drillId)
    }

    /** Settings › Restore starter drills: replaces the drill list; the journey is kept. */
    fun restoreStarterDrills(ctx: Context) {
        val old = Repo.get(ctx).value.drills
        old.forEach { Scheduler.cancelAllFor(ctx, it.id); Notifier.cancelDrill(ctx, it.id) }
        Repo.get(ctx).update { it.copy(drills = app.smriti.data.Seed.drills()) }
        Scheduler.rescheduleAll(ctx)
    }

    fun startSession(ctx: Context, drill: Drill, office: Boolean) {
        val now = System.currentTimeMillis()
        Repo.get(ctx).update { s ->
            var completions = s.completions
            val prev = s.active
            // A different drill was still running: keep the time it had (partial time still counts).
            if (prev != null && prev.drillId != drill.id) {
                val sec = (prev.elapsedMs(now) / 1000).toInt()
                val need = s.findDrill(ctx, prev.drillId)?.completeAfterSec ?: Int.MAX_VALUE
                if (sec >= 60) completions = completions + Completion(prev.drillId, LocalDate.now(), sec, now, full = sec >= need)
            }
            s.copy(
                completions = completions,
                active = ActiveSession(drillId = drill.id, startedAt = now, office = office),
                snoozes = s.snoozes - dayKey(LocalDate.now(), drill.id),
            )
        }
        Notifier.cancelDrill(ctx, drill.id)
        Scheduler.cancel(ctx, drill.id, snooze = true)
        PauseTimeout.disarm(ctx)
        Notifier.showSession(ctx, drill, office)
    }

    fun pause(ctx: Context) {
        Repo.get(ctx).update { s ->
            val a = s.active ?: return@update s
            if (a.isPaused) s else s.copy(active = a.copy(pausedAt = System.currentTimeMillis()))
        }
        // Not reopened within an hour: the paused drill is closed then (see PauseTimeoutReceiver).
        PauseTimeout.arm(ctx, System.currentTimeMillis() + app.smriti.data.ActiveSession.PAUSE_LIMIT_MS)
    }

    fun resume(ctx: Context) {
        Repo.get(ctx).update { s ->
            val a = s.active ?: return@update s
            if (!a.isPaused) s
            else s.copy(active = a.copy(pausedTotalMs = a.pausedTotalMs + (System.currentTimeMillis() - a.pausedAt), pausedAt = 0L))
        }
        PauseTimeout.disarm(ctx)
    }

    /**
     * Ends the running session and records its time. [full] = the drill reached 80% or more of its
     * time and is done for today; otherwise the minutes still count but the drill stays on the day.
     */
    fun completeSession(ctx: Context, drillId: String, seconds: Int, full: Boolean = true) {
        Repo.get(ctx).update { s ->
            val today = LocalDate.now()
            s.copy(
                completions = s.completions + Completion(drillId, today, seconds, System.currentTimeMillis(), full),
                snoozes = if (full) s.snoozes - dayKey(today, drillId) else s.snoozes,
                active = null,
            )
        }
        Notifier.cancelSession(ctx)
        PauseTimeout.disarm(ctx)
        if (full) Notifier.cancelDrill(ctx, drillId)
    }

    fun abandonSession(ctx: Context) {
        Repo.get(ctx).update { it.copy(active = null) }
        Notifier.cancelSession(ctx)
        PauseTimeout.disarm(ctx)
    }
}
