package app.smriti.i18n

import java.util.concurrent.ConcurrentHashMap

/**
 * SMRITI in English, Hindi, Kannada, Tamil or Telugu. Every text on screen goes through [tr]: it is looked up
 * (exact text, then by parts split at " · ", then by patterns for texts with numbers, times and names),
 * and anything not yet translated stays in English. Set from the user's choice (Settings › Language).
 */
object I18n {
    /** The app's languages: code → its own name. English first; the rest as offered in Settings. */
    val LANGUAGES: List<Pair<String, String>> = listOf(
        "en" to "English", "hi" to "हिन्दी", "kn" to "ಕನ್ನಡ", "ta" to "தமிழ்", "te" to "తెలుగు",
    )
    fun nameOf(code: String): String = LANGUAGES.firstOrNull { it.first == code }?.second ?: "English"

    /** Current language code: "en", "hi", "kn", "ta" or "te". */
    @Volatile var lang: String = "en"
        set(v) {
            val c = if (LANGUAGES.any { it.first == v }) v else "en"
            if (field != c) { field = c; cache.clear() }
        }
    val hindi: Boolean get() = lang == "hi"

    /** Which slot of the regional arrays (Tamil, Telugu, Kannada) the current language uses, or -1. */
    private val slot: Int get() = when (lang) { "ta" -> 0; "te" -> 1; "kn" -> 2; else -> -1 }

    private val cache = ConcurrentHashMap<String, String>()
    private val exactHi: Map<String, String> by lazy { HI.entries.associate { it.key.lowercase() to it.value } }
    private val exactTa: Map<String, String> by lazy { TA.entries.associate { it.key.lowercase() to it.value } }
    private val exactTe: Map<String, String> by lazy { TE.entries.associate { it.key.lowercase() to it.value } }
    private val exactKn: Map<String, String> by lazy { KN.entries.associate { it.key.lowercase() to it.value } }
    private fun exact(): Map<String, String> = when (lang) { "hi" -> exactHi; "ta" -> exactTa; "te" -> exactTe; "kn" -> exactKn; else -> emptyMap() }

    fun tr(s: String): String {
        if (lang == "en" || s.isBlank()) return s
        val key = lang + "\u0000" + s
        cache[key]?.let { return it }
        val r = translate(s)
        if (cache.size < 6000) cache[key] = r
        return r
    }

    private fun translate(s: String): String {
        val lead = s.takeWhile { it == ' ' }; val trail = s.takeLastWhile { it == ' ' }
        val t = s.trim()
        if (t.isEmpty()) return s
        exact()[t.lowercase()]?.let { return lead + it + trail }
        // Parts joined by " · " are translated one by one.
        if (" · " in t) return lead + t.split(" · ").joinToString(" · ") { tr(it) } + trail
        val sl = slot
        if (sl >= 0) {
            for ((re, tpl) in REGIONAL_PATTERNS) {
                val m = re.matchEntire(t) ?: continue
                return lead + fill(tpl[sl], m.groupValues) + trail
            }
        } else {
            for ((re, f) in PATTERNS) {
                val m = re.matchEntire(t) ?: continue
                return lead + f(m.groupValues) + trail
            }
        }
        if (t.any { it.isDigit() }) return lead + tokens(t) + trail
        return s
    }

    private val PLACE = Regex("\\{([tksn]?)(\\d)\\}")
    /** Fills a regional template (see [REGIONAL_PATTERNS]) with the matched parts. */
    private fun fill(tpl: String, g: List<String>): String =
        PLACE.replace(tpl) { m ->
            val v = g.getOrElse(m.groupValues[2].toInt()) { "" }
            val out = when (m.groupValues[1]) {
                "t" -> tr(v)
                "k" -> tokens(v.trim())
                "n" -> n(v)
                "s" -> if (v.isBlank()) "" else " " + tr(v.trim())
                else -> v
            }
            Regex.escapeReplacement(out)
        }.replace("  ", " ").trim()

    /** Weekday and month names, and a few words, inside texts with numbers (dates, times). */
    private fun tokens(t: String): String {
        var r = t
        val sl = slot
        if (sl >= 0) for ((en, a) in REGIONAL_TOKENS) r = r.replace(Regex("\\b$en\\b"), a[sl])
        else for ((en, hi) in TOKENS) r = r.replace(Regex("\\b$en\\b"), hi)
        return r
    }

    private val NUM_WORDS = mapOf("one" to 1, "two" to 2, "three" to 3, "four" to 4, "five" to 5, "six" to 6,
        "seven" to 7, "eight" to 8, "nine" to 9, "ten" to 10)
    private fun n(w: String): String = NUM_WORDS[w.lowercase()]?.toString() ?: w

    private val TOKENS = listOf(
        "Monday" to "सोमवार", "Tuesday" to "मंगलवार", "Wednesday" to "बुधवार", "Thursday" to "गुरुवार",
        "Friday" to "शुक्रवार", "Saturday" to "शनिवार", "Sunday" to "रविवार",
        "Mon" to "सोम", "Tue" to "मंगल", "Wed" to "बुध", "Thu" to "गुरु", "Fri" to "शुक्र", "Sat" to "शनि", "Sun" to "रवि",
        "January" to "जनवरी", "February" to "फ़रवरी", "March" to "मार्च", "April" to "अप्रैल", "June" to "जून",
        "July" to "जुलाई", "August" to "अगस्त", "September" to "सितंबर", "October" to "अक्टूबर",
        "November" to "नवंबर", "December" to "दिसंबर",
        "Jan" to "जन", "Feb" to "फ़र", "Mar" to "मार्च", "Apr" to "अप्रै", "May" to "मई", "Jun" to "जून", "Jul" to "जुला",
        "Aug" to "अग", "Sep" to "सित", "Oct" to "अक्टू", "Nov" to "नवं", "Dec" to "दिसं",
        "today" to "आज", "tomorrow" to "कल", "Today" to "आज", "Tomorrow" to "कल", "daily" to "रोज़",
        "min" to "मिनट", "sec" to "सेकंड", "hours" to "घंटे", "hour" to "घंटा", "days" to "दिन",
    )

    private val PATTERNS: List<Pair<Regex, (List<String>) -> String>> = listOf(
        Regex("(\\d+) min") to { g -> "${g[1]} मिनट" },
        Regex("(\\d+) minutes?") to { g -> "${g[1]} मिनट" },
        Regex("(\\d+) sec") to { g -> "${g[1]} सेकंड" },
        Regex("(\\d+) hours?") to { g -> "${g[1]} घंटे" },
        Regex("(\\d+) h") to { g -> "${g[1]} घंटे" },
        Regex("(\\d+) hr (\\d+) min") to { g -> "${g[1]} घंटा ${g[2]} मिनट" },
        Regex("(\\d+) days?") to { g -> "${g[1]} दिन" },
        Regex("Day (\\d+)") to { g -> "दिन ${g[1]}" },
        Regex("(\\d+) rings?") to { g -> "${g[1]} बार" },
        Regex("(\\d+) drills?") to { g -> "${g[1]} ड्रिल" },
        Regex("(\\d+) drills? scheduled(.*)") to { g -> "${g[1]} ड्रिल निर्धारित" + tr(g[2]) },
        Regex("(\\d+) drills? to go") to { g -> "${g[1]} ड्रिल बाकी" },
        Regex("(\\d+) of (\\d+) drills done today") to { g -> "आज ${g[2]} में से ${g[1]} ड्रिल पूरी" },
        Regex("(\\d+) of (\\d+) drills done") to { g -> "${g[2]} में से ${g[1]} ड्रिल पूरी" },
        Regex("(\\d+) of (\\d+) drills") to { g -> "${g[2]} में से ${g[1]} ड्रिल" },
        Regex("(\\d+) of (\\d+)") to { g -> "${g[2]} में से ${g[1]}" },
        Regex("(\\d+) OF (\\d+) COMPLETE") to { g -> "${g[2]} में से ${g[1]} पूरी" },
        Regex("✦ (.+) ✦") to { g -> "✦ ${tr(g[1])} ✦" },
        Regex("(\\d+) of (\\d+) done\\. (.+)") to { g -> "${g[2]} में से ${g[1]} पूरी। " + tr(g[3]) },
        Regex("(\\d+) min in remembrance") to { g -> "${g[1]} मिनट याद में" },
        Regex("(\\d+) min in remembrance today\\.(.*)") to { g -> "आज ${g[1]} मिनट याद में।" + (if (g[2].isBlank()) "" else " " + tr(g[2].trim())) },
        Regex("(\\d+) min so far") to { g -> "अब तक ${g[1]} मिनट" },
        Regex("(\\d+) minutes remaining") to { g -> "${g[1]} मिनट बाकी" },
        Regex("(\\d+) of (\\d+) today\\. Om Shanti\\.(.*)") to { g -> "आज ${g[2]} में से ${g[1]}। ओम शान्ति।" + (if (g[3].isBlank()) "" else " " + tr(g[3].trim())) },
        Regex("(\\w+) drills? (?:is|are) waiting gently\\.") to { g -> "${n(g[1])} ड्रिल धीरज से इंतज़ार कर रही है।" },
        Regex("(\\w+) drills? (?:is|are) still here when you're ready\\.") to { g -> "${n(g[1])} ड्रिल अभी भी आपका इंतज़ार कर रही है।" },
        Regex("(\\w+) moments? of remembrance so far\\.(.*)") to { g -> "अब तक याद के ${n(g[1])} पल।" + (if (g[2].isBlank()) "" else " " + tr(g[2].trim())) },
        Regex("(\\w+) more (?:is|are) waiting gently\\.") to { g -> "${n(g[1])} और इंतज़ार में हैं।" },
        Regex("Your first drill is at (.+)\\.") to { g -> "आपकी पहली ड्रिल ${g[1]} पर है।" },
        Regex("First reminder today at (.+)") to { g -> "पहला रिमाइंडर आज ${g[1]} पर" },
        Regex("First reminder tomorrow at (.+)") to { g -> "पहला रिमाइंडर कल ${g[1]} पर" },
        Regex("First reminder (\\w+) at (.+)") to { g -> "पहला रिमाइंडर ${tokens(g[1])} ${g[2]} पर" },
        Regex("(.+) set for (.+) daily") to { g -> "${tr(g[1])}: रोज़ ${g[2]}" },
        Regex("(.+) set for (.+), once (.+)") to { g -> "${tr(g[1])}: एक बार, ${tokens(g[3])} ${g[2]}" },
        Regex("(.+) set for (.+) on (.+)") to { g -> "${tr(g[1])}: ${g[2]}, ${tr(g[3])}" },
        Regex("(.+) added to My drills") to { g -> "${tr(g[1])} मेरी ड्रिल्स में जोड़ी गई" },
        Regex("(.+) added") to { g -> "${tr(g[1])} जोड़ी गई" },
        Regex("(.+) removed from your schedule") to { g -> "${tr(g[1])} शेड्यूल से हटाई गई" },
        Regex("(.+) is in My drills") to { g -> "${tr(g[1])} मेरी ड्रिल्स में है" },
        Regex("(\\d{1,2}:\\d{2} [AP]M) daily") to { g -> "रोज़ ${g[1]}" },
        Regex("once (.+)") to { g -> "एक बार ${tokens(g[1])}" },
        Regex("back at (.+)") to { g -> "${g[1]} पर वापस" },
        Regex("next at (.+)") to { g -> "अगली ${g[1]} पर" },
        Regex("since (.+)") to { g -> "${tokens(g[1])} से" },
        Regex("on your journey") to { _ -> "आपकी यात्रा में" },
        Regex("Every (.+)") to { g -> "हर ${tr(g[1])}" },
        Regex("On · every (.+)") to { g -> "चालू · हर ${tr(g[1])}" },
        Regex("Rings once, (\\w+) at (.+)\\.") to { g -> "एक बार बजेगी, ${tokens(g[1])} ${g[2]} पर।" },
        Regex("Stay (\\d+) min in total \\(80%\\) to mark it complete\\.") to { g -> "पूरा मानने के लिए कुल ${g[1]} मिनट (80%) रहें।" },
        Regex("You've given (\\d+)% of the time\\. It will be marked complete\\.") to { g -> "आपने ${g[1]}% समय दिया। यह पूरी मानी जाएगी।" },
        Regex("Your (\\d+) minutes? still counts?\\.(.*)") to { g -> "आपके ${g[1]} मिनट गिने जाएँगे।" + (if (g[2].isBlank()) "" else " " + tr(g[2].trim())) },
        Regex("Your (\\d+) (?:minute|minutes) (.*)") to { g -> "आपके ${g[1]} मिनट " + tr(g[2]) },
        Regex("Begin (.+)") to { g -> "शुरू करें: ${tr(g[1])}" },
        Regex("Scheduled for (.+)") to { g -> "${g[1]} के लिए निर्धारित" },
        Regex("you can start it now\\.") to { _ -> "आप इसे अभी शुरू कर सकते हैं।" },
        Regex("Custom") to { _ -> "अपनी पसंद" },
        Regex("Marked complete at 80%") to { _ -> "80% पर पूरी मानी जाएगी" },
        Regex("after (\\d+) min (\\d+) sec") to { g -> "${g[1]} मिनट ${g[2]} सेकंड बाद" },
        Regex("after (\\d+) min") to { g -> "${g[1]} मिनट बाद" },
        Regex("after (\\d+) sec") to { g -> "${g[1]} सेकंड बाद" },
        Regex("Choose 1 to (\\d+) minutes\\.") to { g -> "1 से ${g[1]} मिनट चुनें।" },
        Regex("Practice mode: (.+)") to { g -> "अभ्यास मोड: ${tr(g[1])}" },
        Regex("Next bell (.*)at (.+)") to { g -> "अगली बेल ${tokens(g[1]).trim()} ${g[2]} पर".replace("  ", " ") },
        Regex("rings once \\(Office mode\\)") to { _ -> "एक बार बजेगी (ऑफिस मोड)" },
        Regex("rings (\\d+)×") to { g -> "${g[1]} बार बजेगी" },
        Regex("Hear (\\d+) rings?") to { g -> "${g[1]} बार सुनें" },
        Regex("Each ring plays to its end, then (\\d+) sec of silence before the next\\.") to { g -> "हर घंटी पूरी बजती है, फिर अगली से पहले ${g[1]} सेकंड का मौन।" },
        Regex("(\\d+) rings? of (.+) take about (\\d+) sec in all\\.") to { g -> "${tr(g[2])} की ${g[1]} घंटियाँ कुल लगभग ${g[3]} सेकंड लेती हैं।" },
        Regex("Fewer (.+)") to { g -> "कम ${tr(g[1])}" },
        Regex("More (.+)") to { g -> "ज़्यादा ${tr(g[1])}" },
        Regex("Play (.+) now") to { g -> "${tr(g[1])} अभी चलाएँ" },
        Regex("Play (.+)") to { g -> "${tr(g[1])} चलाएँ" },
        Regex("Preview (.+)") to { g -> "${tr(g[1])} का पूर्वावलोकन" },
        Regex("Schedule (.+)") to { g -> "${tr(g[1])} शेड्यूल करें" },
        Regex("Add (.+) to My drills") to { g -> "${tr(g[1])} मेरी ड्रिल्स में जोड़ें" },
        Regex("Office on (.+)") to { g -> "ऑफिस: ${tokens(g[1])}" },
        Regex("Office, (.+)") to { g -> "ऑफिस, ${g[1]}" },
        Regex("Office (.+)") to { g -> "ऑफिस ${tokens(g[1])}" },
        Regex("Only (.+)") to { g -> "केवल ${tokens(g[1])}" },
        Regex("On this phone") to { _ -> "इस फ़ोन पर" },
        Regex("Version (.+)") to { g -> "संस्करण ${g[1]}" },
        Regex("works fully offline") to { _ -> "पूरी तरह ऑफ़लाइन चलता है" },
        Regex("(\\d+) more taps for a test crash") to { g -> "टेस्ट क्रैश के लिए ${g[1]} बार और टैप करें" },
        Regex("Test sent: a notification for (.+) should appear now, with the chime if Sound is on\\.") to { g -> "टेस्ट भेजा गया: ${tr(g[1])} की सूचना अभी आनी चाहिए, और आवाज़ चालू हो तो उसकी ध्वनि भी।" },
        Regex("Android did not show it: (.+)") to { g -> "Android ने इसे नहीं दिखाया: ${g[1]}" },
        Regex("In remembrance") to { _ -> "याद में" },
        Regex("Today's Purusharth") to { _ -> "आज का पुरुषार्थ" },
        Regex("Drill reminders") to { _ -> "ड्रिल रिमाइंडर" },
        Regex("(.+), no vibration") to { g -> "${tr(g[1])}, बिना कंपन" },
        Regex("Changed for this date") to { _ -> "इस तारीख के लिए बदला गया" },
        Regex("(\\d+) min · (.+)") to { g -> "${g[1]} मिनट · ${tr(g[2])}" },
        Regex("Paused") to { _ -> "रुका हुआ" },
        Regex("Scheduled") to { _ -> "निर्धारित" },
        Regex("Snoozed") to { _ -> "बाद के लिए टाला" },
        Regex("Next") to { _ -> "अगली" },
        Regex("MURLI POINT") to { _ -> "मुरली पॉइंट" },
    )
}

/** Shorthand used across the app. */
fun tr(s: String): String = I18n.tr(s)
