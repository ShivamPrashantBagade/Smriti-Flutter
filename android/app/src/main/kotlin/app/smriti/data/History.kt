package app.smriti.data

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.temporal.ChronoUnit

/** Latest / earliest of dates (LocalDate is only Comparable<ChronoLocalDate>, so maxOf/minOf would widen the type). */
fun latestOf(vararg d: LocalDate): LocalDate = d.maxByOrNull { it.toEpochDay() }!!
fun earliestOf(vararg d: LocalDate): LocalDate = d.minByOrNull { it.toEpochDay() }!!

/** One drill on a past (or today's) date, as the Journey shows it. */
data class DayDrill(val name: String, val minuteOfDay: Int, val minutes: Int, val done: Boolean, val theme: String)

/**
 * The purusharth of one date: drills scheduled and done, and time in remembrance. A date's summary is
 * frozen once the day is over and kept in its own small file (history.json), so the main data file
 * never grows and the Journey stays fast after years (about 300 bytes a day).
 */
data class DaySummary(
    val date: LocalDate,
    val scheduled: Int,
    val done: Int,
    val seconds: Int,
    val drills: List<DayDrill>,
) {
    val complete: Boolean get() = scheduled > 0 && done >= scheduled
    val restDay: Boolean get() = scheduled == 0
    val minutes: Int get() = (seconds + 30) / 60
}

enum class DayStatus { COMPLETE, SOME, NONE, IN_PROGRESS, REST, NO_RECORD }

/** Pure Journey arithmetic (no Android), so it can be tested. */
object JourneyLogic {
    /** Builds a date's summary from the drills and completions the app keeps (the last 21 days in detail). */
    fun buildDay(s: AppState, date: LocalDate): DaySummary {
        val comps = s.completions.filter { it.date == date }
        val doneIds = comps.filter { it.full }.map { it.drillId }.toSet()
        val scheduled = s.drills.filter { it.enabled && it.runsOn(date) }.sortedBy { it.minuteOfDay }
        val ids = scheduled.map { it.id }.toSet()
        val rows = scheduled.map { DayDrill(it.name, it.minuteOfDay, it.durationMin, it.id in doneIds, it.theme) }
        // Drills done that were not on the schedule that day (started from Drills, or tried from Discover).
        val extra = comps.filter { it.full && it.drillId !in ids }.distinctBy { it.drillId }.map { c ->
            val d = s.drills.firstOrNull { it.id == c.drillId }
            val t = Instant.ofEpochMilli(c.at - c.seconds * 1000L).atZone(ZoneId.systemDefault()).toLocalTime()
            DayDrill(d?.name ?: "Drill", t.hour * 60 + t.minute, (c.seconds + 30) / 60, true, d?.theme ?: "")
        }
        return DaySummary(date, scheduled.size, rows.count { it.done }, comps.sumOf { it.seconds },
            (rows + extra).sortedBy { it.minuteOfDay })
    }

    fun status(d: DaySummary?, today: LocalDate): DayStatus = when {
        d == null -> DayStatus.NO_RECORD
        d.complete -> DayStatus.COMPLETE
        d.date == today && !d.restDay -> DayStatus.IN_PROGRESS
        d.restDay -> DayStatus.REST
        d.done > 0 || d.seconds >= 60 -> DayStatus.SOME
        else -> DayStatus.NONE
    }

    fun dayNumber(start: LocalDate, date: LocalDate): Int = ChronoUnit.DAYS.between(start, date).toInt() + 1

    /**
     * Streaks over complete days. A rest day (nothing scheduled) neither breaks nor adds; a day with no
     * record (before history began) ends a streak. Current = up to yesterday, plus today once complete.
     */
    fun streaks(days: Map<LocalDate, DaySummary>, start: LocalDate, today: LocalDate): Pair<Int, Int> {
        var best = 0; var run = 0
        var d = start
        while (!d.isAfter(today)) {
            val x = days[d]
            when {
                x == null -> run = 0
                x.complete -> { run++; best = maxOf(best, run) }
                x.restDay -> {}
                d == today -> {}            // today not complete yet: doesn't break the streak
                else -> run = 0
            }
            d = d.plusDays(1)
        }
        return run to best
    }

    /** Minutes per 7-day block from the start date (the last [max] blocks), with each block's first date. */
    fun weeks(days: Map<LocalDate, DaySummary>, start: LocalDate, today: LocalDate, max: Int = 12): List<Pair<LocalDate, Int>> {
        val n = (ChronoUnit.DAYS.between(start, today) / 7).toInt() + 1
        return (maxOf(0, n - max) until n).map { w ->
            val from = start.plusDays(w * 7L)
            from to (0 until 7).sumOf { i -> days[from.plusDays(i.toLong())]?.seconds ?: 0 } / 60
        }
    }
}

/** The frozen day summaries (history.json), loaded once and kept in memory. */
object History {
    @Volatile private var _days: Map<LocalDate, DaySummary> = emptyMap()
    @Volatile private var loaded = false

    private fun file(ctx: Context) = File(ctx.filesDir, "history.json")

    private fun load(ctx: Context) {
        if (loaded) return
        synchronized(this) {
            if (loaded) return
            _days = runCatching {
                val arr = JSONArray(file(ctx).readText())
                (0 until arr.length()).associate { i ->
                    val o = arr.getJSONObject(i)
                    val rows = o.optJSONArray("x") ?: JSONArray()
                    val drills = (0 until rows.length()).map { j ->
                        val r = rows.getJSONArray(j)
                        DayDrill(r.optString(0), r.optInt(1), r.optInt(2), r.optInt(3) == 1, r.optString(4))
                    }
                    val date = LocalDate.parse(o.getString("d"))
                    date to DaySummary(date, o.optInt("s"), o.optInt("c"), o.optInt("sec"), drills)
                }
            }.getOrDefault(emptyMap())
            loaded = true
        }
    }

    private fun save(ctx: Context, map: Map<LocalDate, DaySummary>) {
        runCatching {
            val arr = JSONArray()
            map.values.sortedBy { it.date.toEpochDay() }.forEach { d ->
                arr.put(JSONObject().apply {
                    put("d", d.date.toString()); put("s", d.scheduled); put("c", d.done); put("sec", d.seconds)
                    put("x", JSONArray().apply {
                        d.drills.forEach { r -> put(JSONArray().put(r.name).put(r.minuteOfDay).put(r.minutes).put(if (r.done) 1 else 0).put(r.theme)) }
                    })
                })
            }
            val tmp = File(ctx.filesDir, "history.json.tmp")
            tmp.writeText(arr.toString())
            tmp.renameTo(file(ctx))
        }
    }

    /** history.json as it is on disk (the app's screens read it through the bridge). */
    fun raw(ctx: Context): String = runCatching { file(ctx).takeIf { it.exists() }?.readText() }.getOrNull().orEmpty()

    /** The date SMRITI was first installed on this phone (survives updates). */
    fun installDate(ctx: Context): LocalDate = runCatching {
        val t = ctx.packageManager.getPackageInfo(ctx.packageName, 0).firstInstallTime
        Instant.ofEpochMilli(t).atZone(ZoneId.systemDefault()).toLocalDate()
    }.getOrDefault(LocalDate.now())

    /** The journey's first day: saved once, then never changed. */
    fun start(ctx: Context): LocalDate {
        val s = Repo.get(ctx).value
        s.journeyStart?.let { return it }
        val d = earliestOf(installDate(ctx), LocalDate.now())
        Repo.get(ctx).update { it.copy(journeyStart = it.journeyStart ?: d) }
        return d
    }

    /**
     * Freezes every finished day not yet in history, from what the app still holds in detail (the last
     * 21 days). Cheap when there is nothing to do; called when the app opens, at the widgets' hourly
     * tick and when a Journey screen opens.
     */
    fun catchUp(ctx: Context) {
        load(ctx)
        val s = Repo.get(ctx).value
        val today = LocalDate.now()
        val start = start(ctx)
        val have = _days
        val last = have.keys.maxByOrNull { it.toEpochDay() }
        var d = latestOf(start, today.minusDays(20), last?.plusDays(1) ?: start)
        if (!d.isBefore(today)) return
        val add = mutableMapOf<LocalDate, DaySummary>()
        while (d.isBefore(today)) {
            if (d !in have) add[d] = JourneyLogic.buildDay(s, d)
            d = d.plusDays(1)
        }
        if (add.isEmpty()) return
        val all = have + add
        _days = all
        save(ctx, all)
    }

    /** A date's summary: today is built live; finished days come from history (or are rebuilt if recent). */
    fun day(ctx: Context, s: AppState, date: LocalDate): DaySummary? {
        load(ctx)
        val today = LocalDate.now()
        if (date.isAfter(today)) return null
        if (date == today) return JourneyLogic.buildDay(s, date)
        _days[date]?.let { return it }
        return if (!date.isBefore(today.minusDays(20)) && !date.isBefore(s.journeyStart ?: today)) JourneyLogic.buildDay(s, date) else null
    }

    /** History plus today, for totals and charts. */
    fun allWithToday(ctx: Context, s: AppState): Map<LocalDate, DaySummary> {
        load(ctx)
        val today = LocalDate.now()
        return _days + (today to JourneyLogic.buildDay(s, today))
    }
}
