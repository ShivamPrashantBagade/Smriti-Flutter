package app.smriti.data

import android.content.Context
import org.json.JSONObject

/**
 * One of BapDada's teachings on drill, shown on the widget (one per hour) and in the app. [hi] is the original;
 * [byLang] holds the same point in English, Kannada, Tamil and Telugu.
 */
data class Teaching(val id: String, val hi: String, val en: String, val tag: String, val source: String,
                    val byLang: Map<String, String> = emptyMap()) {
    /** The point in the app's language (the Hindi original when there is no translation). */
    fun text(lang: String = app.smriti.i18n.I18n.lang): String =
        if (lang == "hi") hi else (if (lang == "en") en else byLang[lang]).orEmpty().ifBlank { hi }
}

object Teachings {
    @Volatile private var cache: List<Teaching>? = null
    var label: String = "भावार्थ"
        private set

    fun all(ctx: Context): List<Teaching> = cache ?: synchronized(this) {
        cache ?: runCatching {
            val root = JSONObject(ctx.assets.open("flutter_assets/assets/widget/drill_points_hi.json").bufferedReader().use { it.readText() })
            label = root.optString("label", label)
            val arr = root.getJSONArray("points")
            (0 until arr.length()).map { i ->
                val o = arr.getJSONObject(i)
                Teaching(o.getString("id"), o.getString("hi"), o.optString("en"), o.optString("tag"), o.optString("source"),
                    listOf("kn", "ta", "te").associateWith { o.optString(it) }.filterValues { it.isNotBlank() })
            }.filter { it.hi.isNotBlank() }
        }.getOrDefault(emptyList()).also { cache = it }
    }

    /** Everyone sees the same line in the same hour; it needs no stored state. */
    fun forHour(ctx: Context, ms: Long = System.currentTimeMillis()): Teaching? {
        val list = all(ctx)
        if (list.isEmpty()) return null
        val hour = (ms + java.util.TimeZone.getDefault().getOffset(ms)) / 3_600_000L
        return list[(hour % list.size).toInt()]
    }

    fun byId(ctx: Context, id: String?): Teaching? = all(ctx).firstOrNull { it.id == id }

    /** Journey: one Murli point per day, the next one each day. */
    fun forDay(ctx: Context, date: java.time.LocalDate): Teaching? {
        val list = all(ctx)
        if (list.isEmpty()) return null
        return list[Math.floorMod(date.toEpochDay(), list.size.toLong()).toInt()]
    }

    /** After a drill: the [n]th completion gets the [n]th point, so each drill shows a different one. */
    fun forCompletion(ctx: Context, n: Int): Teaching? {
        val list = all(ctx)
        if (list.isEmpty()) return null
        // Offset by half the list so it rarely matches the Journey point of the day.
        return list[Math.floorMod(n + list.size / 2, list.size)]
    }
}
