package app.smriti.data

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.time.LocalDate

/**
 * Single source of truth. Everything lives in one small JSON file in the app's
 * private storage — fully offline, no accounts. Older completions are folded into
 * running totals so the file stays tiny for years.
 */
class Repo private constructor(context: Context) {

    private val appContext: Context = context.applicationContext

    private val dir: File = context.filesDir
    private val file = File(dir, "smriti.json")
    private val backup = File(dir, "smriti.json.bak")

    @Volatile private var _state: AppState = load().also { app.smriti.i18n.I18n.lang = it.prefs.language }
    val value: AppState get() = _state

    /** Told after every change with the new state and who made it (a bridge, or null for the alarms and receivers). */
    private val listeners = java.util.concurrent.CopyOnWriteArrayList<(AppState, Any?) -> Unit>()
    fun listen(l: (AppState, Any?) -> Unit) { listeners.add(l) }
    fun unlisten(l: (AppState, Any?) -> Unit) { listeners.remove(l) }

    /** The state as the Flutter screens read it. */
    fun json(): String = toJson(_state).toString()

    /** Replaces the whole state with the one a Flutter screen sends. Returns the state before it. */
    fun replace(json: String, from: Any?): AppState {
        val before = _state
        val next = fromJson(JSONObject(json))
        update(from) { next }
        return before
    }

    @Synchronized
    fun update(from: Any? = null, block: (AppState) -> AppState) {
        val next = compact(block(_state))
        app.smriti.i18n.I18n.lang = next.prefs.language   // before the UI sees the new state
        _state = next
        save(next)
        listeners.forEach { runCatching { it(next, from) } }
        app.smriti.widget.Widgets.refreshSoon(appContext) // the home-screen yogi follows every change
    }

    private fun load(): AppState {
        val parsed = readFrom(file) ?: readFrom(backup)
        return compact(parsed ?: AppState(drills = Seed.drills()))
    }

    private fun readFrom(f: File): AppState? = runCatching {
        if (!f.exists()) null else fromJson(JSONObject(f.readText()))
    }.getOrNull()

    private fun save(s: AppState) {
        runCatching {
            val tmp = File(dir, "smriti.json.tmp")
            tmp.writeText(toJson(s).toString())
            if (file.exists()) file.copyTo(backup, overwrite = true)
            if (!tmp.renameTo(file)) {
                file.writeText(tmp.readText())
                tmp.delete()
            }
        }
    }

    private fun compact(raw: AppState): AppState {
        val today = LocalDate.now()
        // A drill paused and not reopened within an hour, or one left open from an earlier day, is closed.
        // Its time counts if it reached 1 minute (and it is complete if it reached 80%).
        val nowMs = System.currentTimeMillis()
        val input = raw.active?.let { a ->
            val started = java.time.Instant.ofEpochMilli(a.startedAt).atZone(java.time.ZoneId.systemDefault()).toLocalDate()
            val paused = a.pausedTooLong(nowMs)
            if (!paused && !started.isBefore(today)) raw
            else {
                val sec = (a.elapsedMs(nowMs) / 1000).toInt()
                val need = raw.drills.firstOrNull { it.id == a.drillId }?.completeAfterSec ?: Int.MAX_VALUE
                val full = paused && sec >= need
                val keep = if (sec >= 60) raw.completions + Completion(a.drillId, started, sec, nowMs, full = full) else raw.completions
                raw.copy(active = null, completions = keep,
                    snoozes = if (full) raw.snoozes - dayKey(started, a.drillId) else raw.snoozes)
            }
        } ?: raw
        // A "Once" drill whose day has passed leaves the schedule (it stays in My drills).
        val s = if (input.drills.none { it.once != null && it.once.isBefore(today) }) input
        else input.copy(drills = input.drills.map { if (it.once != null && it.once.isBefore(today)) it.copy(scheduled = false, once = null) else it })
        val cutoff = today.minusDays(21)
        val old = s.completions.filter { it.date.isBefore(cutoff) }
        val snoozes = s.snoozes.filterKeys { it.startsWith("$today|") }
        val overrides = s.overrides.filter { !it.date.isBefore(today.minusDays(31)) }
        val skips = s.skips.filter { it.startsWith("$today|") }.toSet()
        if (old.isEmpty() && snoozes.size == s.snoozes.size && overrides.size == s.overrides.size &&
            skips.size == s.skips.size) return s
        return s.copy(
            completions = s.completions.filter { !it.date.isBefore(cutoff) },
            archivedCount = s.archivedCount + old.count { it.full },
            archivedSeconds = s.archivedSeconds + old.sumOf { it.seconds.toLong() },
            snoozes = snoozes,
            overrides = overrides,
            skips = skips,
        )
    }

    companion object {
        @Volatile private var instance: Repo? = null

        fun get(context: Context): Repo =
            instance ?: synchronized(this) {
                instance ?: Repo(context.applicationContext).also { instance = it }
            }
    }
}

// ---------- JSON ----------

private inline fun <reified T : Enum<T>> enumOr(name: String?, fallback: T): T =
    runCatching { enumValueOf<T>(name ?: "") }.getOrDefault(fallback)

private fun toJson(s: AppState): JSONObject {
    val root = JSONObject()
    root.put("v", 11)

    val drills = JSONArray()
    for (d in s.drills) {
        val o = JSONObject()
        o.put("id", d.id)
        o.put("name", d.name)
        o.put("hour", d.hour)
        o.put("minute", d.minute)
        o.put("dur", d.durationMin)
        o.put("cat", d.category.name)
        o.put("msg", d.message)
        o.put("theme", d.theme)
        o.put("days", d.days)
        o.put("on", d.enabled)
        o.put("music", d.music)
        o.put("sched", d.scheduled)
        if (d.once != null) o.put("once", d.once.toString())
        o.put("fs", d.fullScreen)
        o.put("src", d.source)
        o.put("line", d.line)
        o.put("tod", d.tod)
        drills.put(o)
    }
    root.put("drills", drills)

    val p = JSONObject()
    p.put("onboarded", s.prefs.onboarded)
    p.put("mode", s.prefs.mode.name)
    p.put("defDur", s.prefs.defaultDuration)
    p.put("reminders", s.prefs.remindersOn)
    p.put("vib", s.prefs.vibration)
    p.put("sound", s.prefs.sound)
    p.put("notifSound", s.prefs.notifSound)
    p.put("shareName", s.prefs.shareName)
    p.put("lang", s.prefs.language)
    p.put("langChosen", s.prefs.languageChosen)
    p.put("appearance", s.prefs.appearance.name)
    p.put("fsi", s.prefs.fullScreenPreferred)
    p.put("directDismissed", s.prefs.directPromptDismissed)
    p.put("haptics", s.prefs.haptics)
    root.put("prefs", p)

    val off = JSONObject()
    off.put("days", s.office.days)
    off.put("start", s.office.startMin)
    off.put("end", s.office.endMin)
    root.put("office", off)

    val ovs = JSONArray()
    for (ov in s.overrides) {
        val o = JSONObject()
        o.put("date", ov.date.toString())
        o.put("office", ov.office)
        o.put("start", ov.startMin)
        o.put("end", ov.endMin)
        ovs.put(o)
    }
    root.put("overrides", ovs)

    val cs = JSONArray()
    for (c in s.completions) {
        val o = JSONObject()
        o.put("id", c.drillId)
        o.put("date", c.date.toString())
        o.put("sec", c.seconds)
        o.put("at", c.at)
        o.put("full", c.full)
        cs.put(o)
    }
    root.put("completions", cs)
    root.put("archCount", s.archivedCount)
    root.put("archSec", s.archivedSeconds)

    val sn = JSONObject()
    for ((k, v) in s.snoozes) sn.put(k, v)
    root.put("snoozes", sn)

    root.put("skips", JSONArray(s.skips.toList()))
    root.put("celebrated", s.celebrated)
    root.put("discoverSeen", s.discoverSeen)
    root.put("goldDay", s.goldDay)
    root.put("goldCount", s.goldCount)
    s.journeyStart?.let { root.put("journeyStart", it.toString()) }
    s.masterOff?.let { m ->
        root.put("masterOff", JSONObject().put("start", m.startAt).put("end", m.endAt).put("reason", m.reason).put("handled", m.handledTo))
    }

    val b = JSONObject()
    b.put("enabled", s.bells.enabled)
    b.put("sound", s.bells.sound)
    b.put("interval", s.bells.intervalMin)
    b.put("rings", s.bells.rings)
    b.put("gap", s.bells.gapSec)
    b.put("quiet", s.bells.quiet)
    b.put("quietFrom", s.bells.quietFrom)
    b.put("quietTo", s.bells.quietTo)
    b.put("onSilent", s.bells.onSilent)
    root.put("bells", b)

    val a = s.active
    if (a != null) {
        val o = JSONObject()
        o.put("id", a.drillId)
        o.put("start", a.startedAt)
        o.put("pausedTotal", a.pausedTotalMs)
        o.put("pausedAt", a.pausedAt)
        o.put("office", a.office)
        root.put("active", o)
    }
    return root
}

private fun fromJson(root: JSONObject): AppState {
    val p = root.optJSONObject("prefs")
    val prefs = if (p == null) Prefs() else Prefs(
        onboarded = p.optBoolean("onboarded", false),
        mode = enumOr(p.optString("mode"), PracticeMode.HOME),
        // v9: new drills default to 5 min; an untouched old default (10) moves to 5
        defaultDuration = p.optInt("defDur", 5).let { if (root.optInt("v", 0) < 9 && it == 10) 5 else it },
        remindersOn = p.optBoolean("reminders", true),
        vibration = p.optBoolean("vib", true),
        // Before v6 the chime was off by default (so reminders only vibrated); everyone starts with it on.
        sound = if (root.optInt("v", 0) < 6) true else p.optBoolean("sound", true),
        notifSound = p.optString("notifSound", NotifSounds.DEFAULT),
        shareName = p.optString("shareName", ""),
        language = p.optString("lang", "en"),
        // Anyone already using the app keeps English without being asked again.
        languageChosen = p.optBoolean("langChosen", p.optBoolean("onboarded", false)),
        appearance = enumOr(p.optString("appearance"), Appearance.SYSTEM),
        fullScreenPreferred = p.optBoolean("fsi", true),
        directPromptDismissed = p.optBoolean("directDismissed", false),
        haptics = p.optBoolean("haptics", true),
    )

    val drills = root.optJSONArray("drills")?.let { arr ->
        (0 until arr.length()).map { i ->
            val o = arr.getJSONObject(i)
            Drill(
                id = o.getString("id"),
                name = o.optString("name"),
                hour = o.optInt("hour", 7),
                minute = o.optInt("minute", 0),
                durationMin = o.optInt("dur", 12),
                category = enumOr(o.optString("cat"), Category.OTHER),
                message = o.optString("msg"),
                theme = o.optString("theme", "sunrise"),
                days = o.optInt("days", ALL_DAYS),
                enabled = o.optBoolean("on", true),
                // v1 drills had no music choice: they played the soft drone only when Sound was on.
                music = if (o.has("music")) o.optString("music", MusicLibrary.NONE)
                else if (p?.optBoolean("sound", false) == true) "drone" else MusicLibrary.NONE,
                scheduled = o.optBoolean("sched", true),
                once = o.optString("once", "").takeIf { it.isNotBlank() }?.let { runCatching { LocalDate.parse(it) }.getOrNull() },
                fullScreen = o.optBoolean("fs", true),
                // Starter drills are also offered in Discover under their own id.
                source = o.optString("src", "").ifBlank { o.getString("id").takeIf { it.startsWith("seed-") } ?: "" },
                line = o.optString("line", ""),
                tod = o.optString("tod", ""),
            )
        }
    }?.let { list ->
        // v8 (app 4.4): the starter drills were replaced by a new set; the old ones make way for it.
        if (root.optInt("v", 0) in 1..7) list.filterNot { it.id.startsWith("seed-") } + Seed.drills() else list
    }?.let { list ->
        // v11 (app 4.4.34): new drill scenes and music. A starter drill still on its old scene or music
        // moves to the new one; times, days, durations and anything the user changed are kept.
        if (root.optInt("v", 0) in 1..10) {
            val fresh = Seed.drills().associateBy { it.id }
            list.map { d ->
                val key = if (d.id in Seed.BEFORE_4434) d.id else d.source
                val was = Seed.BEFORE_4434[key]
                val now = fresh[key]
                if (was == null || now == null) d
                else d.copy(
                    theme = if (d.theme == was.first) now.theme else d.theme,
                    music = if (d.music == was.second) now.music else d.music,
                )
            }
        } else list
    } ?: Seed.drills()

    val off = root.optJSONObject("office")
    val office = if (off == null) OfficeSchedule() else OfficeSchedule(
        days = off.optInt("days", OfficeSchedule().days),
        startMin = off.optInt("start", 570),
        endMin = off.optInt("end", 1110),
    )

    val overrides = root.optJSONArray("overrides")?.let { arr ->
        (0 until arr.length()).mapNotNull { i ->
            val o = arr.getJSONObject(i)
            runCatching {
                DateOverride(
                    date = LocalDate.parse(o.getString("date")),
                    office = o.optBoolean("office", false),
                    startMin = o.optInt("start", 570),
                    endMin = o.optInt("end", 1110),
                )
            }.getOrNull()
        }
    } ?: emptyList()

    val completions = root.optJSONArray("completions")?.let { arr ->
        (0 until arr.length()).mapNotNull { i ->
            val o = arr.getJSONObject(i)
            runCatching {
                Completion(
                    drillId = o.getString("id"),
                    date = LocalDate.parse(o.getString("date")),
                    seconds = o.optInt("sec", 0),
                    at = o.optLong("at", 0L),
                    full = o.optBoolean("full", true),
                )
            }.getOrNull()
        }
    } ?: emptyList()

    val snoozes = mutableMapOf<String, Long>()
    root.optJSONObject("snoozes")?.let { o ->
        val keys = o.keys()
        while (keys.hasNext()) {
            val k = keys.next()
            snoozes[k] = o.optLong(k, 0L)
        }
    }

    val active = root.optJSONObject("active")?.let { o ->
        ActiveSession(
            drillId = o.getString("id"),
            startedAt = o.optLong("start", 0L),
            pausedTotalMs = o.optLong("pausedTotal", 0L),
            pausedAt = o.optLong("pausedAt", 0L),
            office = o.optBoolean("office", false),
        )
    }

    val skips = root.optJSONArray("skips")?.let { arr -> (0 until arr.length()).map { arr.optString(it) }.toSet() } ?: emptySet()

    val bj = root.optJSONObject("bells")
    val bells = if (bj == null) BellPrefs() else BellPrefs(
        enabled = bj.optBoolean("enabled", false),
        // v3 defaulted to Bell 1; from v4 the Default bell is the default.
        // v7: Bell 1 is the default bell; anyone still on the old default moves to it.
        sound = bj.optString("sound", BellLibrary.STANDARD).let {
            val v = root.optInt("v", 0)
            if (v < 7 && (it == BellLibrary.DEFAULT || (v < 4 && it == "bell1"))) BellLibrary.STANDARD else it
        },
        intervalMin = bj.optInt("interval", 60).coerceIn(10, 12 * 60),
        rings = bj.optInt("rings", 3).coerceIn(1, 10),
        gapSec = bj.optInt("gap", 1).coerceIn(1, 7),
        onSilent = bj.optBoolean("onSilent", false),
        quiet = bj.optBoolean("quiet", true),
        quietFrom = bj.optInt("quietFrom", 21 * 60),
        // v10: quiet hours end at 9 AM by default; an untouched old default (9 PM – 7 AM) moves to 9 AM
        quietTo = bj.optInt("quietTo", 9 * 60).let {
            if (root.optInt("v", 0) < 10 && it == 7 * 60 && bj.optInt("quietFrom", 21 * 60) == 21 * 60) 9 * 60 else it
        },
    )

    return AppState(
        drills = drills,
        prefs = prefs,
        office = office,
        overrides = overrides,
        completions = completions,
        archivedCount = root.optInt("archCount", 0),
        archivedSeconds = root.optLong("archSec", 0L),
        snoozes = snoozes,
        active = active,
        skips = skips,
        celebrated = root.optString("celebrated", ""),
        discoverSeen = root.optInt("discoverSeen", 0),
        goldDay = root.optString("goldDay", ""),
        goldCount = root.optInt("goldCount", 0),
        journeyStart = root.optString("journeyStart", "").takeIf { it.isNotBlank() }?.let { runCatching { LocalDate.parse(it) }.getOrNull() },
        bells = bells,
        masterOff = root.optJSONObject("masterOff")?.let { o ->
            MasterOff(
                startAt = o.optLong("start", 0L),
                endAt = o.optLong("end", 0L),
                reason = o.optString("reason", ""),
                handledTo = o.optLong("handled", 0L),
            ).takeIf { it.startAt > 0L }
        },
    )
}
