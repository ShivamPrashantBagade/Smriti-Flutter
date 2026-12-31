package app.smriti.data

import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

// ---------- formatting ----------

private val TIME_FMT: DateTimeFormatter = DateTimeFormatter.ofPattern("h:mm a", Locale.ENGLISH)
private val TIME_SHORT: DateTimeFormatter = DateTimeFormatter.ofPattern("h:mm", Locale.ENGLISH)

fun fmtTime(minOfDay: Int): String =
    LocalTime.of((minOfDay / 60) % 24, minOfDay % 60).format(TIME_FMT)

fun fmtTime(t: LocalTime): String = t.format(TIME_FMT)

/** "12:00 – 12:12 PM" (or "11:55 AM – 12:07 PM" when the meridiem changes). */
fun fmtRange(startMin: Int, durMin: Int): String {
    val a = LocalTime.of((startMin / 60) % 24, startMin % 60)
    val b = a.plusMinutes(durMin.toLong())
    val sameHalf = (a.hour < 12) == (b.hour < 12)
    return if (sameHalf) "${a.format(TIME_SHORT)} – ${b.format(TIME_FMT)}"
    else "${a.format(TIME_FMT)} – ${b.format(TIME_FMT)}"
}

fun fmtHours(startMin: Int, endMin: Int): String = "${fmtTime(startMin)} – ${fmtTime(endMin)}"

fun epochToLocal(ms: Long): LocalDateTime =
    Instant.ofEpochMilli(ms).atZone(ZoneId.systemDefault()).toLocalDateTime()

fun epochToTime(ms: Long): String = epochToLocal(ms).toLocalTime().format(TIME_FMT)

fun LocalDateTime.toEpochMs(): Long = atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()

private val WORDS = listOf(
    "zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
    "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen",
    "nineteen", "twenty",
)

fun numberWord(n: Int, capital: Boolean = false): String {
    val w = if (n in WORDS.indices) WORDS[n] else n.toString()
    return if (capital) w.replaceFirstChar { it.uppercase() } else w
}

val SHORT_DAYS = listOf("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun")
val LONG_DAYS = listOf("Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday")
val LETTER_DAYS = listOf("M", "T", "W", "T", "F", "S", "S")

fun daysSummary(days: Int): String = when (days) {
    ALL_DAYS -> "Every day"
    0b0011111 -> "Mon–Fri"
    0b1100000 -> "Weekends"
    0 -> "No days"
    else -> (0..6).filter { (days and (1 shl it)) != 0 }.joinToString(", ") { SHORT_DAYS[it] }
}

fun daysLong(days: Int): String {
    val names = (0..6).filter { (days and (1 shl it)) != 0 }.map { LONG_DAYS[it] }
    return when (names.size) {
        0 -> "No office days"
        1 -> names[0]
        else -> names.dropLast(1).joinToString(", ") + " and " + names.last()
    }
}

// ---------- modes ----------

object ModeLogic {
    /** Office hours for this date, or null when the whole day is Home. */
    fun officeWindow(s: AppState, date: LocalDate): Pair<Int, Int>? {
        s.overrides.firstOrNull { it.date == date }?.let {
            return if (it.office) it.startMin to it.endMin else null
        }
        return if ((s.office.days and dayBit(date.dayOfWeek)) != 0) s.office.startMin to s.office.endMin else null
    }

    fun weeklyIsOffice(s: AppState, date: LocalDate): Boolean = (s.office.days and dayBit(date.dayOfWeek)) != 0

    fun overrideFor(s: AppState, date: LocalDate): DateOverride? = s.overrides.firstOrNull { it.date == date }

    fun liveMode(s: AppState, at: LocalDateTime = LocalDateTime.now()): LiveMode = when (s.prefs.mode) {
        PracticeMode.HOME -> LiveMode.HOME
        PracticeMode.OFFICE -> LiveMode.OFFICE
        PracticeMode.AUTO -> {
            val w = officeWindow(s, at.toLocalDate())
            val m = at.hour * 60 + at.minute
            if (w != null && m >= w.first && m < w.second) LiveMode.OFFICE else LiveMode.HOME
        }
    }
}

// ---------- today ----------

enum class RowStatus { DONE, UPCOMING, MISSED, SNOOZED, SKIPPED }

/** [partialSec] = time already given today in sessions that ended before 80%. */
data class TodayItem(val drill: Drill, val status: RowStatus, val snoozeUntil: Long = 0L, val partialSec: Int = 0)

data class NextDrill(val drill: Drill, val at: LocalDateTime, val today: Boolean)

object TodayLogic {
    fun items(s: AppState, now: LocalDateTime): List<TodayItem> {
        val date = now.toLocalDate()
        val todays = s.completions.filter { it.date == date }
        val done = todays.filter { it.full }.map { it.drillId }.toSet()
        val partial = todays.filter { !it.full }.groupBy { it.drillId }.mapValues { e -> e.value.sumOf { it.seconds } }
        val nowMs = now.toEpochMs()
        val nowMin = now.hour * 60 + now.minute
        return s.drills
            .filter { it.enabled && it.runsOn(date) }
            .sortedBy { it.minuteOfDay }
            .map { d ->
                val snooze = s.snoozes[dayKey(date, d.id)] ?: 0L
                val status = when {
                    d.id in done -> RowStatus.DONE
                    dayKey(date, d.id) in s.skips -> RowStatus.SKIPPED
                    snooze > nowMs -> RowStatus.SNOOZED
                    nowMin >= d.minuteOfDay + maxOf(d.durationMin, 10) -> RowStatus.MISSED
                    else -> RowStatus.UPCOMING
                }
                TodayItem(d, status, snooze, partial[d.id] ?: 0)
            }
    }

    fun next(s: AppState, now: LocalDateTime): NextDrill? {
        val date = now.toLocalDate()
        // "Next" is the first drill whose time is still ahead. A drill whose time has just passed is not
        // next any more: it moves to the list below, where it can still be started.
        val nowMinute = now.withSecond(0).withNano(0)
        val candidate = items(s, now)
            .filter { it.status == RowStatus.UPCOMING || it.status == RowStatus.SNOOZED }
            .map {
                val at = if (it.status == RowStatus.SNOOZED) epochToLocal(it.snoozeUntil)
                else date.atTime(it.drill.hour, it.drill.minute)
                it.drill to at
            }
            .filter { !it.second.isBefore(nowMinute) }
            .minByOrNull { it.second }
        if (candidate != null) return NextDrill(candidate.first, candidate.second, true)
        for (i in 1..7) {
            val d = date.plusDays(i.toLong())
            val first = s.drills.filter { it.enabled && it.runsOn(d) }.minByOrNull { it.minuteOfDay } ?: continue
            return NextDrill(first, d.atTime(first.hour, first.minute), false)
        }
        return null
    }

    fun nextEyebrow(n: NextDrill, now: LocalDateTime): String {
        val t = fmtTime(n.at.toLocalTime())
        val days = java.time.temporal.ChronoUnit.DAYS.between(now.toLocalDate(), n.at.toLocalDate())
        return when {
            n.today -> "Next · $t"
            days == 1L -> "Tomorrow · $t"
            else -> "${SHORT_DAYS[n.at.dayOfWeek.value - 1]} · $t"
        }
    }

    fun progressMessage(items: List<TodayItem>, next: NextDrill?): String {
        val total = items.size
        val done = items.count { it.status == RowStatus.DONE }
        val missed = items.count { it.status == RowStatus.MISSED }
        return when {
            total == 0 -> ""
            done >= total -> "Every drill today is complete. Rest in that peace."
            done == 0 && missed > 0 ->
                "${numberWord(missed, true)} ${if (missed == 1) "drill is" else "drills are"} still here when you're ready."
            done == 0 -> next?.let { "Your first drill is at ${fmtTime(it.at.toLocalTime())}." }
                ?: "Your drills are ready when you are."
            else -> {
                val a = "${numberWord(done, true)} moment${if (done == 1) "" else "s"} of remembrance so far."
                val rest = total - done
                if (missed > 0) "$a Whenever you pause, Baba is there."
                else "$a ${numberWord(rest, true)} more ${if (rest == 1) "is" else "are"} waiting gently."
            }
        }
    }
}

// ---------- journey ----------

object Stats {
    fun totalCount(s: AppState): Int = s.archivedCount + s.completions.count { it.full }
    fun totalSeconds(s: AppState): Long = s.archivedSeconds + s.completions.sumOf { it.seconds.toLong() }

    /** (drills this week, distinct days this week), week starting Monday. */
    fun week(s: AppState, today: LocalDate): Pair<Int, Int> {
        val monday = today.with(DayOfWeek.MONDAY)
        val wk = s.completions.filter { it.full && !it.date.isBefore(monday) && !it.date.isAfter(today) }
        return wk.size to wk.map { it.date }.distinct().size
    }

    fun fmtDuration(sec: Long): String {
        val h = sec / 3600
        val m = (sec % 3600) / 60
        return if (h > 0) "${h}h ${m}m" else "${m}m"
    }
}

// ---------- Smriti Bells ----------

object BellLogic {
    /**
     * True when a drill reminder rings at (or during) this bell, so the bell stays silent and the drill
     * has the moment to itself: a reminder is showing or a drill is running (not paused), or a drill or snooze is due from 90 s ago
     * until 30 s after the bell would end.
     */
    fun drillClash(s: AppState, now: LocalDateTime, bellMs: Long, drillOnScreen: Boolean): Boolean {
        // A running drill silences bells; a paused one does not (it may stay paused for a long time).
        val a = s.active
        if (drillOnScreen || (a != null && a.isLive(now.toEpochMs(), s.drills.firstOrNull { it.id == a.drillId }?.durationMin))) return true
        if (!s.prefs.remindersOn) return false
        val nowMs = now.toEpochMs()
        val from = nowMs - 90_000L
        val to = nowMs + bellMs + 30_000L
        val date = now.toLocalDate()
        return TodayLogic.items(s, now).any { item ->
            val at = when (item.status) {
                RowStatus.UPCOMING -> date.atTime(item.drill.hour, item.drill.minute).toEpochMs()
                RowStatus.SNOOZED -> item.snoozeUntil
                else -> return@any false
            }
            at in from..to
        }
    }
}

// ---------- home-screen widget ----------

/** The yogi's five moods, driven only by today's drills. */
enum class Mood { RADIANT, PEACEFUL, NUDGE, WAITING, SAD }

data class WidgetUi(
    val mood: Mood,
    val done: Int,
    val total: Int,
    /** Hindi status line under the yogi. */
    val status: String,
    /** English action chip. */
    val chip: String,
    /** The drill a tap on the yogi or chip starts (oldest waiting drill, else the next one today). */
    val target: Drill?,
    val inProgress: Boolean,
)

object WidgetLogic {
    private fun waiting(st: RowStatus) = st == RowStatus.MISSED || st == RowStatus.SKIPPED

    fun state(s: AppState, now: LocalDateTime): WidgetUi {
        val date = now.toLocalDate()
        val items = TodayLogic.items(s, now)
        val total = items.size
        val done = items.count { it.status == RowStatus.DONE }
        // Master Off: the widget says Smriti is off instead of showing the next drill.
        if (MasterOffLogic.isOff(s, now.toEpochMs())) {
            // The status line is Hindi like the rest of the widget; the chip says it in English, as the other chips do.
            return WidgetUi(Mood.PEACEFUL, done, total, "स्मृति अभी बंद है", "Smriti is off", null, false)
        }
        val open = items.filter { waiting(it.status) }
        val next = TodayLogic.next(s, now)

        // How many of the most recent past drills in a row are waiting; any completion after them resets it.
        val past = items.filter { it.status == RowStatus.DONE || waiting(it.status) }
        val run = past.takeLastWhile { waiting(it.status) }
        val lastDone = s.completions.filter { it.date == date }.maxOfOrNull { it.at } ?: 0L
        val runLatest = run.lastOrNull()?.let { date.atTime(it.drill.hour, it.drill.minute).toEpochMs() } ?: 0L
        val consecutive = if (run.isNotEmpty() && lastDone > runLatest) 0 else run.size

        val mood = when {
            total > 0 && done == total -> Mood.RADIANT
            consecutive >= 2 -> Mood.SAD
            open.size >= 2 -> Mood.WAITING
            open.size == 1 -> Mood.NUDGE
            else -> Mood.PEACEFUL
        }
        val active = s.active?.let { a -> s.drills.firstOrNull { it.id == a.drillId } }
        val nextToday = next?.takeIf { it.today }
        val status = when (mood) {
            Mood.RADIANT -> "आज की सब ड्रिल सम्पन्न"
            Mood.SAD -> "$consecutive ड्रिल लगातार छूटीं — अभी करें"
            Mood.WAITING, Mood.NUDGE -> "${open.size} ड्रिल इंतज़ार में"
            Mood.PEACEFUL -> when {
                total == 0 -> "आज कोई ड्रिल नहीं"
                nextToday != null -> "$done/$total आज · अगली ${fmtTime(nextToday.at.toLocalTime())}"
                else -> "$done/$total आज"
            }
        }
        val target = active ?: open.firstOrNull()?.drill ?: nextToday?.drill
        val chip = when {
            active != null -> "▶ Drill in progress"
            open.isNotEmpty() -> "▶ Start now"
            nextToday != null -> "▶ Next drill ${fmtTime(nextToday.at.toLocalTime())}"
            next != null -> {
                val days = java.time.temporal.ChronoUnit.DAYS.between(date, next.at.toLocalDate())
                val day = if (days == 1L) "Tomorrow" else SHORT_DAYS[next.at.dayOfWeek.value - 1]
                "▶ $day ${fmtTime(next.at.toLocalTime())}"
            }
            s.drills.none { it.enabled } -> "▶ Choose drills"
            else -> "▶ Open SMRITI"
        }
        return WidgetUi(mood, done, total, status, chip, target, active != null)
    }

    /** When the widget next changes on its own: a drill turning "waiting", or the top of the next hour. */
    fun nextChange(s: AppState, now: LocalDateTime): LocalDateTime {
        val hour = now.withMinute(0).withSecond(0).withNano(0).plusHours(1)
        // Master Off with a resume time: redraw when Smriti turns back on.
        s.masterOff?.takeIf { it.endAt > now.toEpochMs() }?.let { m ->
            val back = epochToLocal(m.endAt).plusSeconds(5)
            if (back.isBefore(hour)) return back
        }
        if (MasterOffLogic.isOff(s, now.toEpochMs())) return hour
        val date = now.toLocalDate()
        val missAt = TodayLogic.items(s, now)
            .filter { it.status == RowStatus.UPCOMING }
            .map { date.atTime(it.drill.hour, it.drill.minute).plusMinutes(maxOf(it.drill.durationMin, 10).toLong()) }
            .filter { it.isAfter(now) }
            .minOrNull()
        return if (missAt != null && missAt.isBefore(hour)) missAt.plusSeconds(5) else hour
    }
}

// ---------- Murli point widget: time of day ----------

/** The six parts of the day; each picks one SMRITI drill theme for the Murli point widget. */
enum class DayPeriod(val label: String) {
    AMRIT_VELA("AMRIT VELA"), MORNING("MORNING"), MIDDAY("MIDDAY"),
    AFTERNOON("AFTERNOON"), EVENING("EVENING"), NIGHT("NIGHT"),
}

/** Hour (0–23) → period. The boundaries live only here. Night runs across midnight (8 PM – 2:59 AM). */
fun periodFor(hour: Int): DayPeriod = when (hour) {
    in 3..5 -> DayPeriod.AMRIT_VELA
    in 6..9 -> DayPeriod.MORNING
    in 10..13 -> DayPeriod.MIDDAY
    in 14..17 -> DayPeriod.AFTERNOON
    in 18..19 -> DayPeriod.EVENING
    else -> DayPeriod.NIGHT
}

// ---------- Drills library: schedule labels ----------

private val SHORT_DATE: DateTimeFormatter = DateTimeFormatter.ofPattern("EEE d MMM", Locale.ENGLISH)

object ScheduleText {
    /** "today", "tomorrow" or "Sat 28 Nov". */
    fun dayWord(date: LocalDate, today: LocalDate): String = when (date) {
        today -> "today"
        today.plusDays(1) -> "tomorrow"
        else -> date.format(SHORT_DATE)
    }

    /** How a drill repeats: "Every day", "Mon–Fri", "Once · today". */
    fun repeat(d: Drill, today: LocalDate): String =
        d.once?.let { "Once · ${dayWord(it, today)}" } ?: daysSummary(d.days)

    /** The gold chip on a card: "6:30 AM daily", "7:00 PM · Mon–Fri", "6:30 AM · once today". */
    fun chip(d: Drill, today: LocalDate): String {
        val t = fmtTime(d.minuteOfDay)
        return when {
            d.once != null -> "$t · once ${dayWord(d.once, today)}"
            d.days == ALL_DAYS -> "$t daily"
            else -> "$t · ${daysSummary(d.days)}"
        }
    }

    /** The toast after Save: "Lotus Stage set for 6:30 AM daily". */
    fun saved(name: String, minuteOfDay: Int, days: Int, once: LocalDate?, today: LocalDate): String {
        val t = fmtTime(minuteOfDay)
        return when {
            once != null -> "$name set for $t, once ${dayWord(once, today)}"
            days == ALL_DAYS || days == 0 -> "$name set for $t daily"
            else -> "$name set for $t on ${daysSummary(days)}"
        }
    }

    /** Repeat "Once": today if the time is still ahead, else tomorrow. */
    fun onceDate(minuteOfDay: Int, now: LocalDateTime): LocalDate =
        if (minuteOfDay > now.hour * 60 + now.minute) now.toLocalDate() else now.toLocalDate().plusDays(1)

    fun tagLabel(tag: String): String = when (tag) {
        "morning" -> "Morning"
        "evening" -> "Evening"
        else -> "Anytime"
    }
}

/** The Drills tab's filter chips. */
enum class DrillFilter(val label: String) {
    ALL("All"), MORNING("Morning"), ANYTIME("Anytime"), EVENING("Evening"), SHORT("Under 10 min");

    fun matches(tag: String, minutes: Int): Boolean = when (this) {
        ALL -> true
        MORNING -> tag == "morning"
        ANYTIME -> tag == "anytime"
        EVENING -> tag == "evening"
        SHORT -> minutes < 10
    }
}

/**
 * When an unanswered drill reminder screen closes by itself: 5 minutes before the next drill of the day.
 * With no other drill later that day it closes once the drill's own time has passed (its length + 20 min,
 * when its notification also goes away). It always stays at least a minute. A drill that has begun never closes.
 */
object ReminderExpiry {
    fun closeAt(s: AppState, d: Drill, shownAtMs: Long): Long {
        val at = epochToLocal(shownAtMs)
        val date = at.toLocalDate()
        val next = s.drills
            .filter { it.id != d.id && it.enabled && it.runsOn(date) }
            .map { date.atTime(it.hour, it.minute) }
            .filter { it.isAfter(at) }
            .minOrNull()
        val limit = next?.minusMinutes(5)?.toEpochMs() ?: (shownAtMs + (d.durationMin + 20) * 60_000L)
        return maxOf(limit, shownAtMs + 60_000L)
    }
}
