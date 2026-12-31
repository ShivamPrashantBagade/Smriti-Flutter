package app.smriti.data

import android.content.Context
import org.json.JSONArray

/**
 * A list of lines from a JSON file in assets (each a Hindi string, or an object with the line in "hi", "en", "kn",
 * "ta" and "te", shown in the app's language), handed out in a shuffled cycle: every line appears once before any
 * repeats, and the same line never shows twice in a row. The place in the cycle is kept across app restarts.
 */
class MessageCycle(private val asset: String, private val store: String, private val fallback: String) {
    private var cache: List<Map<String, String>>? = null

    private fun all(ctx: Context): List<Map<String, String>> = cache ?: runCatching {
        val a = JSONArray(ctx.assets.open("flutter_assets/assets/" + asset).bufferedReader(Charsets.UTF_8).use { it.readText() })
        (0 until a.length()).map { i ->
            val o = a.optJSONObject(i)
            if (o == null) mapOf("hi" to a.getString(i).trim())
            else o.keys().asSequence().associateWith { o.optString(it).trim() }.filterValues { it.isNotEmpty() }
        }.filter { !it["hi"].isNullOrEmpty() }
    }.getOrDefault(emptyList()).also { cache = it }

    private fun Map<String, String>.inLanguage(): String = this[app.smriti.i18n.I18n.lang] ?: this["hi"].orEmpty()

    /** The next line in the cycle; advances it. */
    @Synchronized
    fun next(ctx: Context): String {
        val lines = all(ctx)
        if (lines.isEmpty()) return fallback
        val sp = ctx.getSharedPreferences(store, Context.MODE_PRIVATE)
        var order = sp.getString("order", "")!!.split(',').mapNotNull { it.toIntOrNull() }.filter { it in lines.indices }
        var pos = sp.getInt("pos", 0)
        if (order.size != lines.size || pos >= order.size) {
            val last = sp.getInt("last", -1)
            order = lines.indices.shuffled()
            if (order.size > 1 && order[0] == last) order = order.drop(1) + order[0]
            pos = 0
        }
        val i = order[pos]
        sp.edit().putString("order", order.joinToString(",")).putInt("pos", pos + 1).putInt("last", i).apply()
        return lines[i].inLanguage()
    }
}

/** The closing line in the last seconds of a drill (assets/messages/end_drill.json). */
val EndMessages = MessageCycle("messages/end_drill.json", "smriti_end_messages", "Gently, come back to the room…")

/** The line on each Smriti Bell notification (assets/messages/bell.json). */
val BellMessages = MessageCycle("messages/bell.json", "smriti_bell_messages", "मैं शान्त आत्मा हूँ")
