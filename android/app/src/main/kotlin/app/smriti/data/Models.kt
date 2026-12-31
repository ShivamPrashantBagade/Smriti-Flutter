package app.smriti.data

import java.time.DayOfWeek
import java.time.LocalDate

enum class Category(val label: String) {
    MEDITATION("Meditation"),
    PEACE("Peace"),
    SWAROOP("Swaroop"),
    SAKAASH("Sakaash"),
    REFLECTION("Reflection"),
    OTHER("Other"),
}

/** What the user chose. AUTO = "Both, on different days" (follows office days). */
enum class PracticeMode { HOME, OFFICE, AUTO }

/** What is in effect right now. */
enum class LiveMode { HOME, OFFICE }

enum class Appearance(val label: String) {
    SYSTEM("Follows system"),
    LIGHT("Dawn (light)"),
    DARK("Night (dark)"),
}

const val ALL_DAYS = 0b1111111

/** A drill ended at or after this share of its time is marked complete. */
const val COMPLETE_FRACTION = 0.8

/** Monday = bit 0 … Sunday = bit 6. */
fun dayBit(day: DayOfWeek): Int = 1 shl (day.value - 1)

data class Drill(
    val id: String,
    val name: String,
    val hour: Int,
    val minute: Int,
    val durationMin: Int,
    val category: Category,
    val message: String,
    val theme: String,
    val days: Int = ALL_DAYS,
    val enabled: Boolean = true,
    val music: String = MusicLibrary.NONE,
    /** False = in My drills but not on the schedule (no reminder). */
    val scheduled: Boolean = true,
    /** Repeat "Once": the single date it rings; null = repeats on [days]. */
    val once: LocalDate? = null,
    /** Reminder type: full screen with chime (true) or a notification only. */
    val fullScreen: Boolean = true,
    /** The Discover drill this came from, or "" for the user's own / starter drills. */
    val source: String = "",
    /** One short line on what the drill is for (cards and detail). */
    val line: String = "",
    /** Time-of-day tag for the filter chips: "morning", "anytime", "evening", or "" to follow the time. */
    val tod: String = "",
) {
    /** Seconds after which an ended session counts as a completed drill (80% of the time). */
    val completeAfterSec: Int get() = (durationMin * 60 * COMPLETE_FRACTION).toInt()
    val minuteOfDay: Int get() = hour * 60 + minute
    fun runsOn(date: LocalDate): Boolean =
        scheduled && (once?.let { it == date } ?: ((days and dayBit(date.dayOfWeek)) != 0))

    /** The filter tag: the drill's own, else from its time (before noon Morning, from 5 PM Evening). */
    val timeTag: String get() = tod.ifBlank {
        when {
            !scheduled -> "anytime"
            hour < 12 -> "morning"
            hour >= 17 -> "evening"
            else -> "anytime"
        }
    }
}

data class OfficeSchedule(
    val days: Int = dayBit(DayOfWeek.MONDAY) or dayBit(DayOfWeek.WEDNESDAY) or dayBit(DayOfWeek.THURSDAY),
    val startMin: Int = 9 * 60 + 30,
    val endMin: Int = 18 * 60 + 30,
)

/** A single-date change: a holiday, leave, or an extra office day. */
data class DateOverride(
    val date: LocalDate,
    val office: Boolean,
    val startMin: Int,
    val endMin: Int,
)

data class Prefs(
    val onboarded: Boolean = false,
    val mode: PracticeMode = PracticeMode.HOME,
    val defaultDuration: Int = 5,
    val remindersOn: Boolean = true,
    val vibration: Boolean = true,
    /** The soft chime with every drill reminder (Home and Office). On unless the user turns it off. */
    val sound: Boolean = true,
    val appearance: Appearance = Appearance.SYSTEM,
    val fullScreenPreferred: Boolean = true,
    /** The user chose "Not now" on the "Open drills directly" card on Today. */
    val directPromptDismissed: Boolean = false,
    /** Gentle vibrations on taps and key moments. */
    val haptics: Boolean = true,
    /** App language: "en" English, "hi" Hindi, "kn" Kannada, "ta" Tamil or "te" Telugu. */
    val language: String = "en",
    /** True once the user has chosen a language (onboarding asks first). */
    val languageChosen: Boolean = false,
    /** The sound of drill reminders: one of [NotifSounds] (Notification sound 1 by default). */
    val notifSound: String = NotifSounds.DEFAULT,
    /** Name printed on shared pictures ("Shared by …"), only when the user turns it on. */
    val shareName: String = "",
)

/** Smriti Bells: a soft bell at a regular interval. Times are minutes from midnight. */
data class BellPrefs(
    val enabled: Boolean = false,
    val sound: String = BellLibrary.STANDARD,
    val intervalMin: Int = 60,
    val rings: Int = 3,
    /** Silence between two rings, 1–7 s. Each ring always plays to its end first. */
    val gapSec: Int = 1,
    val quiet: Boolean = true,
    val quietFrom: Int = 21 * 60,
    val quietTo: Int = 9 * 60,
    /** Ring on silent: play the bell at media volume, so silent mode and muted notifications don't stop it. Off by default. */
    val onSilent: Boolean = false,
) {
    fun inQuiet(minuteOfDay: Int): Boolean {
        if (!quiet || quietFrom == quietTo) return false
        val m = ((minuteOfDay % 1440) + 1440) % 1440
        return if (quietFrom > quietTo) m >= quietFrom || m < quietTo else m >= quietFrom && m < quietTo
    }
}

/** Time spent in a drill. [full] = reached 80% or more, so the drill is done for the day. */
data class Completion(
    val drillId: String,
    val date: LocalDate,
    val seconds: Int,
    val at: Long,
    val full: Boolean = true,
)

data class ActiveSession(
    val drillId: String,
    val startedAt: Long,
    val pausedTotalMs: Long = 0L,
    val pausedAt: Long = 0L,
    val office: Boolean = false,
) {
    val isPaused: Boolean get() = pausedAt > 0L
    fun elapsedMs(now: Long): Long =
        ((if (isPaused) pausedAt else now) - startedAt - pausedTotalMs).coerceAtLeast(0L)

    /**
     * A drill is really running now: not paused, and not left behind (still within its own length
     * plus 15 minutes). A paused or left-behind session must never hold back reminders or bells.
     */
    fun isLive(now: Long, durationMin: Int?): Boolean =
        !isPaused && elapsedMs(now) < ((durationMin ?: 60) + 15) * 60_000L

    /** Paused and not reopened for [PAUSE_LIMIT_MS]: the drill is closed (its minutes kept if 1 min or more). */
    fun pausedTooLong(now: Long): Boolean = isPaused && now - pausedAt >= PAUSE_LIMIT_MS

    companion object {
        const val PAUSE_LIMIT_MS = 60 * 60_000L
    }
}

data class AppState(
    val drills: List<Drill> = emptyList(),
    val prefs: Prefs = Prefs(),
    val office: OfficeSchedule = OfficeSchedule(),
    val overrides: List<DateOverride> = emptyList(),
    val completions: List<Completion> = emptyList(),
    val archivedCount: Int = 0,
    val archivedSeconds: Long = 0L,
    val snoozes: Map<String, Long> = emptyMap(),
    val active: ActiveSession? = null,
    /** Drills cancelled from the reminder screen, as dayKey(date, id): no more reminders that day. */
    val skips: Set<String> = emptySet(),
    /** The day (ISO date) the all-done celebration last played, so it plays once a day. */
    val celebrated: String = "",
    val bells: BellPrefs = BellPrefs(),
    /** The newest Discover release the user has looked at (the gold dot shows while a newer one exists). */
    val discoverSeen: Int = 0,
    /** Golden all-done card: the day it was last earned and how many days it has been earned (picks the design). */
    val goldDay: String = "",
    val goldCount: Int = 0,
    /** The Journey's first day (the install date), saved once. */
    val journeyStart: LocalDate? = null,
    /** Master Off: Smriti is off now, or will be (see [MasterOff]); null = on. */
    val masterOff: MasterOff? = null,
)

fun dayKey(date: LocalDate, drillId: String): String = "$date|$drillId"
