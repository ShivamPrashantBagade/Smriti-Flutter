package app.smriti.data

import android.content.Context
import org.json.JSONObject
import java.util.UUID

/** A polished drill offered in Discover (assets/discover/drills.json, shipped with each app update). */
data class CatalogueDrill(
    val id: String,
    val name: String,
    val scene: String,
    val minutes: Int,
    val music: String,
    /** "morning", "anytime" or "evening". */
    val time: String,
    val line: String,
    /** The update that brought it; the newest release carries the New tag. 0 = a starter drill. */
    val release: Int,
    /** Suggested time when added (minute of day), or null to follow [time]. */
    val at: Int? = null,
    val category: Category? = null,
)

object Catalogue {
    /** Drill ids that play a Discover drill once ("Try now") without adding it to My drills. */
    const val TRY_PREFIX = "try:"

    @Volatile private var cache: List<CatalogueDrill>? = null

    fun all(ctx: Context): List<CatalogueDrill> = cache ?: synchronized(this) {
        cache ?: load(ctx).also { cache = it }
    }

    private fun load(ctx: Context): List<CatalogueDrill> = runCatching {
        val root = JSONObject(ctx.assets.open("flutter_assets/assets/discover/drills.json").bufferedReader().use { it.readText() })
        val arr = root.getJSONArray("drills")
        (0 until arr.length()).mapNotNull { i ->
            val o = arr.getJSONObject(i)
            val id = o.optString("id").trim()
            if (id.isEmpty()) return@mapNotNull null
            CatalogueDrill(
                id = id,
                name = o.optString("name", id),
                scene = o.optString("scene", Scenes.all.first().key),
                minutes = o.optInt("minutes", 5).coerceIn(1, 180),
                music = o.optString("music", MusicLibrary.NONE),
                time = o.optString("time", "anytime").lowercase(),
                line = o.optString("line", ""),
                release = o.optInt("release", 1),
                at = o.optString("at", "").let { a ->
                    runCatching { val (h, m) = a.split(":").map { it.trim().toInt() }; (h * 60 + m).takeIf { it in 0 until 24 * 60 } }.getOrNull()
                },
                category = o.optString("category", "").let { c -> Category.entries.firstOrNull { it.name.equals(c, ignoreCase = true) } },
            )
        }
            // Newest first, then as listed.
            .withIndex().sortedWith(compareBy<IndexedValue<CatalogueDrill>>({ -it.value.release }, { it.index })).map { it.value }
    }.getOrDefault(emptyList())

    fun byId(ctx: Context, id: String): CatalogueDrill? = all(ctx).firstOrNull { it.id == id }

    fun latestRelease(ctx: Context): Int = all(ctx).maxOfOrNull { it.release } ?: 0

    fun isNew(ctx: Context, d: CatalogueDrill): Boolean = d.release > 0 && d.release == latestRelease(ctx)

    /** True while Discover has drills from an update the user has not looked at yet. */
    fun hasUnseen(ctx: Context, s: AppState): Boolean = latestRelease(ctx) > s.discoverSeen

    /** A suggested time for a newly added drill, from its time-of-day tag. */
    private fun defaultMinute(time: String): Int = when (time) {
        "morning" -> 6 * 60 + 30
        "evening" -> 19 * 60
        else -> 13 * 60
    }

    /** The drill as it goes into My drills: not scheduled until the user picks a time. */
    fun toDrill(d: CatalogueDrill, id: String = UUID.randomUUID().toString()): Drill {
        val m = d.at ?: defaultMinute(d.time)
        return Drill(
            id = id,
            name = d.name,
            hour = m / 60,
            minute = m % 60,
            durationMin = d.minutes,
            category = d.category ?: if (Scenes.isSakaash(d.scene)) Category.SAKAASH else Category.MEDITATION,
            message = "",
            theme = d.scene,
            music = d.music,
            scheduled = false,
            source = d.id,
            line = d.line,
            tod = d.time,
        )
    }

    /** "Try now": the Discover drill as a one-off drill that is not in My drills. */
    fun trial(ctx: Context, id: String?): Drill? {
        if (id == null || !id.startsWith(TRY_PREFIX)) return null
        val d = byId(ctx, id.removePrefix(TRY_PREFIX)) ?: return null
        return toDrill(d, id)
    }
}

/** A drill by id: one in My drills, or a Discover drill being tried once. */
fun AppState.findDrill(ctx: Context, id: String?): Drill? =
    drills.firstOrNull { it.id == id } ?: Catalogue.trial(ctx, id)

/** The short line for cards: the drill's own, else its scene's description. */
val Drill.shortLine: String get() = line.ifBlank { Scenes.of(theme).description }
