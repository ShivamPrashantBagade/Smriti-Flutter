package app.smriti.ui

import android.app.NotificationManager
import android.content.Context
import android.media.AudioManager
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.view.HapticFeedbackConstants
import android.view.View
import androidx.annotation.RawRes
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import app.smriti.R
import app.smriti.alarm.BellSequence
import app.smriti.data.MusicLibrary
import app.smriti.data.NotifSounds
import app.smriti.data.Repo

/** Everything the screens play or make the phone feel: drill music, previews, test bells, chimes and haptics. */
class Sounds(private val ctx: Context, private val onEnded: (kind: String) -> Unit) {
    private val main = Handler(Looper.getMainLooper())
    private var music: ExoPlayer? = null
    private var musicGain = 0.9f
    private var preview: ExoPlayer? = null
    private var notif: MediaPlayer? = null
    private val bell = BellSequence(ctx, android.media.AudioAttributes.USAGE_MEDIA)

    private fun player(@RawRes res: Int, loop: Boolean): ExoPlayer = ExoPlayer.Builder(ctx).build().apply {
        setAudioAttributes(AudioAttributes.Builder().setUsage(C.USAGE_MEDIA).setContentType(C.AUDIO_CONTENT_TYPE_MUSIC).build(), true)
        setMediaItem(MediaItem.fromUri(Uri.parse("android.resource://${ctx.packageName}/$res")))
        repeatMode = if (loop) Player.REPEAT_MODE_ONE else Player.REPEAT_MODE_OFF
        prepare()
    }

    // ---- the drill's music: loops, its level is driven by the drill screen (fades, mute) ----
    fun musicOpen(key: String) {
        musicClose()
        val t = MusicLibrary.of(key)
        val res = t.res ?: return
        musicGain = t.gain
        music = player(res, loop = true).apply { volume = 0f }
    }
    fun musicPlay(on: Boolean) { music?.playWhenReady = on }
    fun musicLevel(v: Float) { music?.volume = v.coerceIn(0f, 1f) * musicGain }
    fun musicClose() { music?.release(); music = null }

    // ---- previews ----
    fun previewPlay(key: String) {
        previewStop()
        val t = MusicLibrary.of(key)
        val res = t.res ?: return
        preview = player(res, loop = false).apply {
            volume = t.gain
            addListener(object : Player.Listener {
                override fun onPlaybackStateChanged(state: Int) { if (state == Player.STATE_ENDED) { previewStop(); onEnded("preview") } }
            })
            playWhenReady = true
        }
    }
    fun previewStop() { preview?.release(); preview = null }

    fun bellPlay(sound: String, rings: Int, gap: Int) = bell.play(sound, rings, gap, onDone = { onEnded("bell") })
    fun bellStop() = bell.stop()

    /** Settings › Notification sound: played at notification volume, exactly as a reminder sounds. */
    fun notifPlay(key: String) {
        notifStop()
        runCatching {
            val mp = MediaPlayer()
            mp.setAudioAttributes(android.media.AudioAttributes.Builder().setUsage(android.media.AudioAttributes.USAGE_NOTIFICATION)
                .setContentType(android.media.AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
            ctx.resources.openRawResourceFd(NotifSounds.of(key).res).use { mp.setDataSource(it.fileDescriptor, it.startOffset, it.length) }
            mp.setOnCompletionListener { notifStop(); onEnded("notif") }
            mp.prepare(); mp.start()
            notif = mp
        }
    }
    fun notifStop() { runCatching { notif?.release() }; notif = null }

    /** A soft chime: the reminder's cue when no notification could give it, and the close of a drill. */
    fun chime() {
        runCatching {
            MediaPlayer.create(ctx, NotifSounds.of(Repo.get(ctx).value.prefs.notifSound).res)?.apply {
                setVolume(0.5f, 0.5f)
                setOnCompletionListener { it.release() }
                start()
            }
        }
    }

    /** The all-done sound: only in normal ringer mode, not in Do Not Disturb, with media volume up. */
    fun celebrate() {
        val am = ctx.getSystemService(AudioManager::class.java) ?: return
        val dnd = ctx.getSystemService(NotificationManager::class.java)?.currentInterruptionFilter?.let {
            it != NotificationManager.INTERRUPTION_FILTER_ALL && it != NotificationManager.INTERRUPTION_FILTER_UNKNOWN
        } ?: false
        if (am.ringerMode != AudioManager.RINGER_MODE_NORMAL || dnd || am.getStreamVolume(AudioManager.STREAM_MUSIC) == 0) return
        val mp = runCatching { MediaPlayer.create(ctx, R.raw.celebrate) }.getOrNull() ?: return
        mp.setOnCompletionListener { it.release() }
        mp.setVolume(0f, 0f)
        mp.start()
        for (i in 1..6) main.postDelayed({ val v = 0.32f * i / 6; runCatching { mp.setVolume(v, v) } }, i * 20L)
    }

    // ---- haptics ----
    fun haptic(kind: String, view: View?) {
        val v = ctx.getSystemService(Vibrator::class.java)?.takeIf { it.hasVibrator() }
        runCatching {
            when (kind) {
                "tick" -> view?.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_PRESS)
                "click" -> v?.vibrate(if (Build.VERSION.SDK_INT >= 29) VibrationEffect.createPredefined(VibrationEffect.EFFECT_CLICK)
                    else VibrationEffect.createOneShot(20L, VibrationEffect.DEFAULT_AMPLITUDE))
                "heavy" -> v?.vibrate(if (Build.VERSION.SDK_INT >= 29) VibrationEffect.createPredefined(VibrationEffect.EFFECT_HEAVY_CLICK)
                    else VibrationEffect.createOneShot(40L, VibrationEffect.DEFAULT_AMPLITUDE))
                "taps" -> v?.vibrate(VibrationEffect.createWaveform(longArrayOf(0, 40, 120, 40), -1))
                "pulse", "pulseLong" -> v?.vibrate(VibrationEffect.createOneShot(if (kind == "pulse") 180L else 400L,
                    if (v.hasAmplitudeControl()) 90 else VibrationEffect.DEFAULT_AMPLITUDE))
                "celebrate" -> v?.let { celebrateHaptic(it) }
            }
        }
    }

    private fun celebrateHaptic(v: Vibrator) {
        if (Build.VERSION.SDK_INT >= 30 && v.areAllPrimitivesSupported(
                VibrationEffect.Composition.PRIMITIVE_CLICK, VibrationEffect.Composition.PRIMITIVE_TICK)) {
            v.vibrate(VibrationEffect.startComposition()
                .addPrimitive(VibrationEffect.Composition.PRIMITIVE_CLICK, 0.45f)
                .addPrimitive(VibrationEffect.Composition.PRIMITIVE_TICK, 0.3f, 110)
                .addPrimitive(VibrationEffect.Composition.PRIMITIVE_TICK, 0.2f, 120)
                .addPrimitive(VibrationEffect.Composition.PRIMITIVE_TICK, 0.12f, 140)
                .compose())
        } else v.vibrate(VibrationEffect.createOneShot(25, VibrationEffect.DEFAULT_AMPLITUDE))
    }

    fun release() { musicClose(); previewStop(); notifStop(); bell.stop(); main.removeCallbacksAndMessages(null) }
}
