package app.smriti.data

import java.time.Instant
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

/**
 * Master Off: Smriti rests for a while (for example at Madhuban). While it is off nothing rings: no Smriti Bells,
 * no drill reminders. It can start now or later, and end on a date (Smriti turns itself back on) or when the user
 * turns it on (Smriti checks in after 3 days, 7 days, then once a week).
 *
 * [startAt] and [endAt] are epoch ms; [endAt] 0 = until the user turns it on. [handledTo]: every Master Off
 * notification up to this time has been sent or passed over (set to the moment the user saves, so nothing from
 * before the change is sent). [reason]: one of [REASONS] or "".
 */
data class MasterOff(
    val startAt: Long,
    val endAt: Long = 0L,
    val reason: String = "",
    val handledTo: Long = 0L,
) {
    fun isOff(now: Long): Boolean = now >= startAt && (endAt == 0L || now < endAt)
    fun isScheduled(now: Long): Boolean = now < startAt
    fun hasEnded(now: Long): Boolean = endAt != 0L && now >= endAt

    companion object {
        val REASONS = listOf("madhuban", "travel", "retreat", "other")
    }
}

/** The Master Off notifications, in the order they can come. */
enum class OffEvent { EVE_START, START, EVE_END, END, CHECK_3, CHECK_7, CHECK_WEEK }

object MasterOffLogic {
    private val zone: ZoneId get() = ZoneId.systemDefault()
    private fun local(ms: Long): LocalDateTime = LocalDateTime.ofInstant(Instant.ofEpochMilli(ms), zone)

    /** Smriti is resting right now: nothing may ring. */
    fun isOff(s: AppState, now: Long = System.currentTimeMillis()): Boolean = s.masterOff?.isOff(now) == true

    fun isScheduled(s: AppState, now: Long = System.currentTimeMillis()): Boolean = s.masterOff?.isScheduled(now) == true

    /** "The evening before" a time: 8 PM on the day before it. */
    private fun eveBefore(ms: Long): Long = local(ms).toLocalDate().minusDays(1).atTime(20, 0).toEpochMs()

    /**
     * Check-in [n] (0 = after 3 days, 1 = after 7 days, then 14, 21, 28 … days) for an open-ended Master Off:
     * the same time of day as the start, moved to 10 AM if it would come at night.
     */
    private fun checkIn(m: MasterOff, n: Int): Long {
        val days = when (n) { 0 -> 3L; 1 -> 7L; else -> 7L * n }
        var t = local(m.startAt).plusDays(days)
        if (t.hour < 8) t = t.withHour(10).withMinute(0)
        else if (t.hour >= 22) t = t.plusDays(1).withHour(10).withMinute(0)
        return t.withSecond(0).withNano(0).toEpochMs()
    }

    /** The events of [m] in time order, with check-ins up to [until] (open-ended Master Off only). */
    fun events(m: MasterOff, until: Long): List<Pair<Long, OffEvent>> {
        val out = mutableListOf<Pair<Long, OffEvent>>()
        val eveStart = eveBefore(m.startAt)
        if (eveStart < m.startAt) out += eveStart to OffEvent.EVE_START
        out += m.startAt to OffEvent.START
        if (m.endAt != 0L) {
            val eveEnd = eveBefore(m.endAt)
            if (eveEnd > m.startAt && eveEnd < m.endAt) out += eveEnd to OffEvent.EVE_END
            out += m.endAt to OffEvent.END
        } else {
            var n = 0
            while (true) {
                val t = checkIn(m, n)
                out += t to when (n) { 0 -> OffEvent.CHECK_3; 1 -> OffEvent.CHECK_7; else -> OffEvent.CHECK_WEEK }
                if (t > until || n > 600) break
                n++
            }
        }
        return out.sortedBy { it.first }
    }

    /** The next event still to come (after [MasterOff.handledTo] and after [now]), or null. */
    fun nextEvent(m: MasterOff, now: Long): Pair<Long, OffEvent>? {
        val after = maxOf(m.handledTo, now)
        return events(m, after).firstOrNull { it.first > after }
    }

    /** Events that are due now and not yet handled, in time order. */
    fun dueEvents(m: MasterOff, now: Long): List<Pair<Long, OffEvent>> =
        events(m, now).filter { it.first > m.handledTo && it.first <= now }

    private val WHEN_FMT: DateTimeFormatter = DateTimeFormatter.ofPattern("EEE d MMM, h:mm a", Locale.ENGLISH)

    /** "Sun 10 Jan, 9:30 PM", in the app's language. */
    fun whenText(ms: Long): String = app.smriti.i18n.tr(local(ms).format(WHEN_FMT))

    /** "9:30 AM". */
    fun timeText(ms: Long): String = fmtTime(local(ms).toLocalTime())

    /** The friendly line for the reason, such as "Enjoy Madhuban 🙏". */
    fun greeting(reason: String): String = app.smriti.i18n.L.t(when (reason) {
        "madhuban" -> "Enjoy Madhuban 🙏"
        "travel" -> "Safe travels 🙏"
        "retreat" -> "Enjoy your retreat 🙏"
        else -> "Om Shanti 🙏"
    })

    fun reasonLabel(reason: String): String = app.smriti.i18n.L.t(when (reason) {
        "madhuban" -> "Madhuban"; "travel" -> "Travelling"; "retreat" -> "Retreat"; else -> "Other"
    })

    /** "Your next drill is Soul Consciousness at 10:00 AM." (today or tomorrow), or "" when there is none soon. */
    fun nextDrillLine(s: AppState, now: LocalDateTime = LocalDateTime.now()): String {
        val n = TodayLogic.next(s.copy(masterOff = null), now) ?: return ""
        val t = fmtTime(n.at.toLocalTime())
        return when (n.at.toLocalDate()) {
            now.toLocalDate() -> app.smriti.i18n.L.t("Your next drill is {1} at {2}.", app.smriti.i18n.tr(n.drill.name), t)
            now.toLocalDate().plusDays(1) -> app.smriti.i18n.L.t("Your next drill is {1} tomorrow at {2}.", app.smriti.i18n.tr(n.drill.name), t)
            else -> ""
        }
    }
}
