package app.smriti.alarm

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Handler
import android.os.Looper
import app.smriti.data.BellLibrary

/**
 * Plays a bell [rings] times. Every ring plays the whole recording to its end, then waits [gapSec]
 * seconds of silence before the next one. Used by the bell service and by Test bell in the app.
 */
class BellSequence(
    private val ctx: Context,
    private val usage: Int = AudioAttributes.USAGE_NOTIFICATION,
) {
    private val main = Handler(Looper.getMainLooper())
    private var player: MediaPlayer? = null
    private var onDone: (() -> Unit)? = null
    var playing = false
        private set

    fun play(sound: String, rings: Int, gapSec: Int, onRing: (Int) -> Unit = {}, onDone: () -> Unit = {}) {
        stop()
        this.onDone = onDone
        playing = true
        val res = BellLibrary.of(sound).res
        val total = rings.coerceIn(1, 10)
        val gapMs = gapSec.coerceIn(1, 7) * 1000L

        fun ring(i: Int) {
            if (!playing) return
            val mp = runCatching {
                MediaPlayer().apply {
                    setAudioAttributes(AudioAttributes.Builder().setUsage(usage)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
                    ctx.resources.openRawResourceFd(res).use { setDataSource(it.fileDescriptor, it.startOffset, it.length) }
                    prepare()
                }
            }.getOrNull()
            if (mp == null) { finish(); return }
            player?.release()
            player = mp
            onRing(i)
            mp.setOnCompletionListener {
                if (i + 1 >= total) finish() else main.postDelayed({ ring(i + 1) }, gapMs)
            }
            mp.setOnErrorListener { _, _, _ -> finish(); true }
            // On a phone or WhatsApp-style call the bell rings very softly: noticed, never startling.
            if (usage == AudioAttributes.USAGE_NOTIFICATION || usage == AudioAttributes.USAGE_MEDIA)
                OnCall.gain(ctx, if (usage == AudioAttributes.USAGE_MEDIA) AudioManager.STREAM_MUSIC else AudioManager.STREAM_NOTIFICATION)
                    .let { g -> if (g < 1f) mp.setVolume(g, g) }
            mp.start()
        }
        ring(0)
    }

    private fun finish() {
        if (!playing) return
        val done = onDone
        stop()
        done?.invoke()
    }

    fun stop() {
        playing = false
        main.removeCallbacksAndMessages(null)
        player?.let { runCatching { it.stop() }; it.release() }
        player = null
        onDone = null
    }
}

/**
 * Is the user on a call right now (a phone call, or a voice/video call in an app like WhatsApp or Meet)?
 * Checked at every ring, so a call that starts between rings softens the next one.
 */
object OnCall {
    fun active(ctx: Context): Boolean {
        val mode = runCatching { ctx.getSystemService(AudioManager::class.java).mode }.getOrDefault(AudioManager.MODE_NORMAL)
        return mode == AudioManager.MODE_IN_CALL || mode == AudioManager.MODE_IN_COMMUNICATION
    }

    /**
     * Player gain for a bell during a call (1 = normal). The louder the phone's notification volume,
     * the more the bell is turned down, so it always lands at about the same soft level.
     */
    fun gain(ctx: Context, stream: Int = AudioManager.STREAM_NOTIFICATION): Float {
        if (!active(ctx)) return 1f
        val am = ctx.getSystemService(AudioManager::class.java)
        val max = am.getStreamMaxVolume(stream).coerceAtLeast(1)
        val f = am.getStreamVolume(stream).toFloat() / max
        return when {
            f > 0.7f -> 0.06f
            f > 0.4f -> 0.10f
            else -> 0.16f
        }
    }
}
