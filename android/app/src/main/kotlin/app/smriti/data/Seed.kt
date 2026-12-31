package app.smriti.data

import java.time.LocalDate

object Seed {
    /** Starter drill ids before v4.4 (replaced by the new starter set on update). */
    val OLD_IDS = setOf("seed-soul-am", "seed-3swarup", "seed-soul-pm", "seed-farishta")

    /**
     * Scene and music each starter drill had before v4.4.34. On update, a starter drill still on these
     * gets the new scene and music; one the user changed keeps the user's choice.
     */
    val BEFORE_4434: Map<String, Pair<String, String>> = mapOf(
        "seed-panch-am" to ("panch" to "infinite_love"),
        "seed-soul-noon" to ("supremesoul" to "still_water_temple"),
        "seed-paramdham" to ("paramdham" to "infinite_love"),
        "seed-3swarup-pm" to ("3swaroop" to "limitless_peace"),
        "seed-panch-pm" to ("panch" to "infinite_love"),
        "seed-soul-eve" to ("supremesoul" to "limitless_peace"),
        "seed-sakash" to ("sakash" to "still_water_temple"),
        "seed-3swarup-night" to ("3swaroop" to "limitless_peace"),
    )

    /** Starter drills for a new install (also used by Settings › Restore starter drills). */
    fun drills(): List<Drill> = listOf(
        Drill("seed-panch-am", "Panch Swarup Drill", 11, 15, 5, Category.SWAROOP, "", "panch",
            music = "light_within", line = "Five forms of the soul, one after another"),
        Drill("seed-soul-noon", "Soul Consciousness Drill", 12, 15, 3, Category.MEDITATION, "", "supremesoul",
            music = "limitless_peace", line = "See yourself as a soul, a point of light"),
        Drill("seed-paramdham", "Paramdham Meditation Drill", 13, 15, 3, Category.MEDITATION, "", "paramdham",
            music = "heavenly_choir_piano", line = "Rest as a soul in the home of light"),
        Drill("seed-3swarup-pm", "3 Swarup Drill", 15, 15, 3, Category.SWAROOP, "", "3swaroop",
            music = "infinite_love", line = "Soul, angel and deity, a minute each"),
        Drill("seed-panch-pm", "Panch Swarup Drill", 16, 15, 5, Category.SWAROOP, "", "panch2",
            music = "still_water_temple", line = "Five forms of the soul, one after another"),
        Drill("seed-soul-eve", "Soul Consciousness Drill", 17, 15, 3, Category.MEDITATION, "", "supremesoul",
            music = "heavenly_choir_piano", line = "See yourself as a soul, a point of light"),
        Drill("seed-sakash", "Sakash Drill", 18, 15, 4, Category.SAKAASH, "", "sakash",
            music = "infinite_love", line = "Give rays of peace to the whole world"),
        Drill("seed-3swarup-night", "3 Swarup Drill", 21, 15, 3, Category.SWAROOP, "", "3swaroop",
            music = "limitless_peace", line = "Soul, angel and deity, a minute each"),
    ).map { it.copy(source = it.id) }   // the same drills are offered in Discover when not picked

    private val affirmations = listOf(
        "Every remembrance is a step forward. Your Purusharth continues from here.",
        "I am a peaceful soul. A point of light.",
        "Whenever you pause, Baba is there.",
        "I am a soul, the master of this body.",
        "Peace is my original nature.",
        "I spread rays of peace to the whole world.",
        "One moment of remembrance makes the whole day light.",
    )

    /** Rotates daily, not per open. */
    fun affirmationFor(date: LocalDate): String = affirmations[date.dayOfYear % affirmations.size]
}
