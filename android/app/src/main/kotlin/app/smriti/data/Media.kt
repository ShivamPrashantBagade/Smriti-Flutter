package app.smriti.data

import androidx.annotation.RawRes
import app.smriti.R

/**
 * What plays on screen when a drill begins. Most scenes are drawn live by their own code
 * (app/src/main/assets/live/scenes/<live>.html, shown in a WebView). A scene may also be a video file.
 * Stored on the drill as its `theme` key.
 */
data class Scene(
    val key: String,
    val label: String,
    val description: String,
    /** Picture name under assets/posters (a Flutter asset). */
    val poster: String,
    /** Live scene page id under assets/live/scenes/, or null for a video. */
    val live: String? = null,
    @RawRes val video: Int? = null,
    /** For a video scene: the moment (seconds) its card thumbnail is taken from. */
    val thumbAtSec: Int = 4,
    /** Where the 16:9 card crop sits on the tall poster: -1 top, 0 middle, 1 bottom. */
    val thumbFocus: Float = 0f,
)

object Scenes {
    val all: List<Scene> = listOf(
        Scene("panch", "Panch Swarup 1", "Five living paintings: Paramdham, Lakshmi-Narayan, Ganesha, meditation and the angel of light",
            "panch", live = "panch", thumbFocus = -0.35f),
        Scene("panch2", "Panch Swarup 2", "Five living paintings: Paramdham, Lakshmi-Narayan, Shiva Puja, meditation and the angel of light",
            "panch2", live = "panch2", thumbFocus = -0.2f),
        Scene("supremesoul", "Soul Consciousness", "The Supreme point of light, breathing on a saffron glow",
            "supremesoul", live = "supremesoul"),
        Scene("paramdham", "Paramdham Meditation", "Souls receiving power from the Supreme",
            "paramdham", live = "paramdham", thumbFocus = -0.25f),
        Scene("3swaroop", "3 Swarup", "Paramdham, Lakshmi-Narayan and the angel of light, a minute each",
            "3swaroop", live = "3swaroop", thumbFocus = -0.45f),
        Scene("sakash", "Sakash", "Rays from the Supreme onto the turning Earth",
            "sakash", live = "sakash", thumbFocus = 0.35f),
        Scene("farishta", "Farishta Brahma Drishti", "The point of light above Brahma Baba, ripples of light and a glowing aura",
            "farishta", live = "farishta", thumbFocus = -0.1f),
    )

    /** v1/v2 keys, so drills made before v3 open a matching scene. */
    private val aliases = mapOf(
        "video-paramdham" to "supremesoul",
        "video-sakaash" to "sakash",
        "video-angel-light" to "3swaroop",
        "video-angel-peace" to "3swaroop",
        // v4.3 scenes that were replaced in v4.4
        "3swarupdrill" to "3swaroop",
        "farishta1" to "3swaroop",
        "farishta2" to "3swaroop",
        "lakshminarayan" to "3swaroop",
        "tree" to "supremesoul",
        "sakaash" to "sakash",
        "candle" to "supremesoul",
        "night-sky" to "supremesoul",
        "calm-water" to "supremesoul",
        "lotus" to "supremesoul",
        "sunrise" to "supremesoul",
        "divine-light" to "supremesoul",
        // v4.4.34: Energise the Soul (moonlit lake) was removed
        "nightlake" to "supremesoul",
    )

    fun of(key: String?): Scene =
        all.firstOrNull { it.key == key }
            ?: aliases[key]?.let { a -> all.first { it.key == a } }
            ?: all.first()

    fun isSakaash(key: String?): Boolean = of(key).key == "sakash"
}

/** Background music for a drill. Tracks were loudness-matched when they were encoded. */
data class MusicTrack(
    val key: String,
    val label: String,
    val description: String,
    @RawRes val res: Int?,
    val gain: Float = 0.9f,
)

object MusicLibrary {
    const val NONE = "none"

    val tracks: List<MusicTrack> = listOf(
        MusicTrack(NONE, "No music", "Silence", null),
        MusicTrack("light_within", "Light Within", "6 min, loops", R.raw.music_light_within),
        MusicTrack("limitless_peace", "Limitless Peace", "6 min, loops", R.raw.music_limitless_peace),
        MusicTrack("heavenly_choir_piano", "Heavenly Choir & Piano", "2 min, loops", R.raw.music_heavenly_choir_piano),
        MusicTrack("infinite_love", "Infinite Love", "4 min, loops", R.raw.music_infinite_love),
        MusicTrack("still_water_temple", "Still Water Temple", "5½ min, loops", R.raw.music_still_water_temple),
    )

    /** v2 track keys → the v3 tracks that replaced them. */
    private val aliases = mapOf(
        "music_1" to "still_water_temple",
        "music_2" to "limitless_peace",
        "music_3" to "infinite_love",
        "drone" to "infinite_love",
    )

    fun of(key: String?): MusicTrack =
        tracks.firstOrNull { it.key == key }
            ?: aliases[key]?.let { a -> tracks.first { it.key == a } }
            ?: tracks.first()
}

/**
 * Smriti Bells sounds. Each is one full recording that always plays to its very end;
 * the app repeats it for the chosen number of rings with the chosen gap in between.
 */
data class BellSound(val key: String, val label: String, val description: String, @RawRes val res: Int, val lengthMs: Long)

object BellLibrary {
    const val DEFAULT = "default"
    /** The bell chosen when nothing else is: "Bell 1". */
    const val STANDARD = "bell1"

    val sounds: List<BellSound> = listOf(
        // Swapped in 4.4: the clear, bright bell is now "Default bell" (first, and chosen by default);
        // the old SMRITI bell is now "Bell 1". Keys stay with their sounds, so saved choices are kept.
        BellSound("bell1", "Default bell", "Clear and bright", R.raw.bell1, 8_000),
        BellSound(DEFAULT, "Bell 1", "Soft and clear · the SMRITI bell", R.raw.bell_default, 12_167),
        BellSound("bell2", "Bell 2", "Warm and mellow", R.raw.bell2, 8_000),
        BellSound("bell3", "Bell 3", "Deep and resonant", R.raw.bell3, 8_000),
        BellSound("bell4", "Bell 4", "Deep, with a long hum", R.raw.bell4, 10_000),
        BellSound("bell5", "Bell 5", "High and sparkling", R.raw.bell5, 10_000),
        BellSound("bell6", "Bell 6", "Clear temple bell", R.raw.bell6, 10_000),
        BellSound("bell7", "Bell 7", "Light and bright", R.raw.bell7, 10_000),
        BellSound("bell8", "Bell 8", "Bright and ringing", R.raw.bell8, 10_000),
        BellSound("bell9", "Bell 9", "Warm, with a long glow", R.raw.bell9, 13_125),
    )

    fun of(key: String?): BellSound = sounds.firstOrNull { it.key == key } ?: sounds.first()

    /** How long one bell takes: every ring to its end, plus the gaps between rings. */
    fun totalMs(b: BellPrefs): Long {
        val r = b.rings.coerceIn(1, 10)
        return of(b.sound).lengthMs * r + b.gapSec.coerceIn(1, 7) * 1000L * (r - 1)
    }
}


/** A sound for drill reminders (the notification), chosen in Settings. */
data class NotifSound(val key: String, val label: String, val desc: String, @androidx.annotation.RawRes val res: Int)

object NotifSounds {
    const val DEFAULT = "ns1"
    val all = listOf(
        NotifSound("ns1", "Notification sound 1", "3 sec · WAV, full quality", R.raw.notif_sound_1),
        NotifSound("ns2", "Notification sound 2", "3 sec · WAV, full quality", R.raw.notif_sound_2),
        NotifSound("ns3", "Notification sound 3", "3 sec · WAV, full quality", R.raw.notif_sound_3),
    )
    fun of(key: String?): NotifSound = all.firstOrNull { it.key == key } ?: all.first()
}
