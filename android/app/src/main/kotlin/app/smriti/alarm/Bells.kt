package app.smriti.alarm

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationChannelGroup
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import app.smriti.R
import app.smriti.data.BellLibrary
import app.smriti.data.BellLogic
import app.smriti.data.BellPrefs
import app.smriti.data.Repo
import app.smriti.data.toEpochMs
import app.smriti.ui.MainActivity
import app.smriti.ui.drill.DrillActivity
import java.time.LocalDateTime

/**
 * Smriti Bells: a soft bell at a regular interval, lined up with the clock ("every 1 hour" rings
 * on the hour). Each ring plays the whole bell recording, then the chosen gap, then the next ring.
 * The bells play from a short foreground service (so they can run as long as they need), stay silent
 * when the phone is on silent or Do Not Disturb, and give way to a drill that rings at the same time.
 */
object Bells {
    private const val ACTION_BELL = "app.smriti.action.BELL"
    private const val CHANNEL_LIVE = "smriti_bells_live"
    private const val CHANNEL_SOUND_PREFIX = "smriti_bells_"
    private const val GROUP = "smriti_bells"
    const val NOTIF_ID = 4242

    /** The next bell strictly after [from], skipping quiet hours; null when bells are off. */
    fun nextAt(b: BellPrefs, from: LocalDateTime = LocalDateTime.now()): LocalDateTime? {
        if (!b.enabled) return null
        val interval = b.intervalMin.coerceIn(10, 12 * 60)
        var day = from.toLocalDate()
        var m = from.hour * 60 + from.minute + 1
        repeat(4000) {
            val slot = ((m + interval - 1) / interval) * interval
            if (slot >= 1440) {
                day = day.plusDays(1); m = 0
            } else if (b.inQuiet(slot)) {
                m = slot + 1
            } else {
                return day.atTime(slot / 60, slot % 60)
            }
        }
        return null
    }

    private fun pending(ctx: Context, flags: Int): PendingIntent? =
        PendingIntent.getBroadcast(ctx, 77, Intent(ctx, BellReceiver::class.java).setAction(ACTION_BELL),
            flags or PendingIntent.FLAG_IMMUTABLE)

    /** Exact timing lets the bell start its player straight from the alarm; it is asked for drills too. */
    fun exactAllowed(ctx: Context): Boolean {
        val am = ctx.getSystemService(AlarmManager::class.java)
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.S || am.canScheduleExactAlarms()
    }

    /** (Re)arms the next bell, or clears it when bells are off. Safe to call any time. */
    fun schedule(ctx: Context) {
        val am = ctx.getSystemService(AlarmManager::class.java)
        val b = Repo.get(ctx).value.bells
        val at = nextAt(b)
        if (at == null) {
            pending(ctx, PendingIntent.FLAG_NO_CREATE)?.let { am.cancel(it); it.cancel() }
            return
        }
        val pi = pending(ctx, PendingIntent.FLAG_UPDATE_CURRENT) ?: return
        val ms = at.toEpochMs()
        try {
            if (exactAllowed(ctx)) am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, ms, pi)
            else am.setWindow(AlarmManager.RTC_WAKEUP, ms, 60_000L, pi)
        } catch (e: SecurityException) {
            am.setWindow(AlarmManager.RTC_WAKEUP, ms, 60_000L, pi)
        }
    }

    fun update(ctx: Context, f: (BellPrefs) -> BellPrefs) {
        Repo.get(ctx).update { it.copy(bells = f(it.bells)) }
        schedule(ctx)
    }

    // ---------- channels ----------

    private fun ensureGroup(nm: NotificationManager) =
        nm.createNotificationChannelGroup(NotificationChannelGroup(GROUP, "Smriti Bells"))

    /** Quiet channel for the bell's card; the sound itself comes from the bell player. */
    fun liveChannel(ctx: Context): String {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        if (nm.getNotificationChannel(CHANNEL_LIVE) == null) {
            ensureGroup(nm)
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL_LIVE, "Smriti Bells", NotificationManager.IMPORTANCE_LOW).apply {
                    description = "Shows \"I am a peaceful soul\" while a bell rings."
                    group = GROUP
                    setSound(null, null)
                    enableVibration(false)
                    setShowBadge(false)
                })
        }
        return CHANNEL_LIVE
    }

    /**
     * Backup channel that plays one full ring as its sound, used only if the phone does not let the
     * bell player start (no exact-alarm access). Old per-ring-count channels from v3 are removed.
     */
    private fun soundChannel(ctx: Context, sound: String): String {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        // "one2": sound referred to by name (the v1 "one_" channels stored a resource number that changes between builds).
        val id = "${CHANNEL_SOUND_PREFIX}one2_$sound"
        if (nm.getNotificationChannel(id) == null) {
            ensureGroup(nm)
            val uri = Notifier.rawSoundUri(ctx, BellLibrary.of(sound).res)
            val attrs = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_NOTIFICATION)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()
            nm.createNotificationChannel(
                NotificationChannel(id, "Smriti Bells (one ring)", NotificationManager.IMPORTANCE_DEFAULT).apply {
                    description = "Used when the phone can't play every ring."
                    group = GROUP
                    setSound(uri, attrs)
                    enableVibration(false)
                    setShowBadge(false)
                })
        }
        cleanChannels(ctx, keep = id)
        return id
    }

    fun cleanChannels(ctx: Context, keep: String? = null) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        nm.notificationChannels
            .filter { it.id.startsWith(CHANNEL_SOUND_PREFIX) && it.id != CHANNEL_LIVE && it.id != keep }
            .forEach { nm.deleteNotificationChannel(it.id) }
    }

    /** This ring's line from the bell messages: a new one each time the bell rings, kept while that ring lasts. */
    @Volatile private var currentLine: String? = null
    fun newLine(ctx: Context) { currentLine = app.smriti.data.BellMessages.next(ctx) }

    fun notification(ctx: Context, channel: String, ringing: Boolean): Notification {
        val line = currentLine ?: app.smriti.data.BellMessages.next(ctx).also { currentLine = it }
        val open = PendingIntent.getActivity(ctx, 78,
            Intent(ctx, MainActivity::class.java)
                .putExtra(MainActivity.EXTRA_ROUTE, "bells")
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val b = NotificationCompat.Builder(ctx, channel)
            .setSmallIcon(R.drawable.ic_smriti_mono)
            .setColor(0xFF2C6A66.toInt())
            .setContentTitle(app.smriti.i18n.tr("Smriti Bell"))
            .setContentText(line)
            .setStyle(NotificationCompat.BigTextStyle().bigText(line))
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setContentIntent(open)
        if (ringing) {
            val stop = PendingIntent.getService(ctx, 79,
                Intent(ctx, BellService::class.java).setAction(BellService.ACTION_STOP),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            b.setOngoing(true).setSilent(true).addAction(0, app.smriti.i18n.tr("Stop bell"), stop)
        } else {
            b.setAutoCancel(true).setTimeoutAfter(10 * 60_000L)
        }
        return b.build()
    }

    // ---------- ringing ----------

    /** Silent mode, vibrate-only or Do Not Disturb: the bell keeps quiet, as a notification would. */
    fun phoneIsQuiet(ctx: Context): Boolean {
        val am = ctx.getSystemService(AudioManager::class.java)
        val nm = ctx.getSystemService(NotificationManager::class.java)
        val dnd = nm.currentInterruptionFilter.let {
            it != NotificationManager.INTERRUPTION_FILTER_ALL && it != NotificationManager.INTERRUPTION_FILTER_UNKNOWN
        }
        return am.ringerMode != AudioManager.RINGER_MODE_NORMAL || dnd ||
            am.getStreamVolume(AudioManager.STREAM_NOTIFICATION) == 0
    }

    private fun canNotify(ctx: Context) = Build.VERSION.SDK_INT < 33 ||
        ContextCompat.checkSelfPermission(ctx, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    /** The bell as it rings right now: in Office mode it rings once, whatever the number of rings set. */
    fun effective(s: app.smriti.data.AppState, at: LocalDateTime = LocalDateTime.now()): BellPrefs =
        if (app.smriti.data.ModeLogic.liveMode(s, at) == app.smriti.data.LiveMode.OFFICE) s.bells.copy(rings = 1) else s.bells

    /** Called at bell time. A drill ringing now always wins: the bell skips this slot. */
    fun ring(ctx: Context) {
        val s = Repo.get(ctx).value
        if (app.smriti.data.MasterOffLogic.isOff(s)) { Wake.release(); return }   // Master Off: no bells
        val b = effective(s)
        if (BellLogic.drillClash(s, LocalDateTime.now(), BellLibrary.totalMs(b), DrillActivity.onScreen)) { Wake.release(); return }
        // Silent, vibrate, Do Not Disturb or zero notification volume: stay completely quiet, no card either.
        // With "Ring on silent" the bell plays at media volume instead, so only a zero media volume keeps it quiet.
        val quiet = if (b.onSilent) ctx.getSystemService(AudioManager::class.java).getStreamVolume(AudioManager.STREAM_MUSIC) == 0
            else phoneIsQuiet(ctx)
        if (quiet) { Wake.release(); return }
        newLine(ctx)
        val started = runCatching {
            ContextCompat.startForegroundService(ctx, Intent(ctx, BellService::class.java).setAction(BellService.ACTION_RING))
        }.isSuccess
        if (!started) {
            Wake.release()
            // The phone did not allow the bell player to start: ring once through a notification instead.
            if (canNotify(ctx)) runCatching {
                NotificationManagerCompat.from(ctx).notify(NOTIF_ID, notification(ctx, soundChannel(ctx, b.sound), ringing = false))
            }
        }
    }

    /**
     * Keeps the phone awake from the moment the bell alarm fires until the bell player has started.
     * Without it, some phones (Motorola, Pixel) fall back into deep sleep before the player starts.
     */
    object Wake {
        private var lock: PowerManager.WakeLock? = null
        @Synchronized fun hold(ctx: Context) {
            if (lock?.isHeld == true) return
            lock = ctx.getSystemService(PowerManager::class.java)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "smriti:bell-start").apply { acquire(20_000L) }
        }
        @Synchronized fun release() {
            lock?.let { if (it.isHeld) it.release() }
            lock = null
        }
    }

    /** A drill is about to ring or open: stop any bell at once. */
    fun stopRinging(ctx: Context) {
        if (!BellService.running) return
        runCatching { ctx.startService(Intent(ctx, BellService::class.java).setAction(BellService.ACTION_STOP)) }
    }
}

/** Plays the bells for one bell time, then stops itself. */
class BellService : Service() {
    private var seq: BellSequence? = null
    private var focus: AudioFocusRequest? = null
    private var wake: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            if (running) finish(showCard = true) else stopSelf()
            return START_NOT_STICKY
        }
        val type = if (Build.VERSION.SDK_INT >= 29) ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK else 0
        try {
            ServiceCompat.startForeground(this, Bells.NOTIF_ID, Bells.notification(this, Bells.liveChannel(this), ringing = true), type)
        } catch (e: Exception) {
            Bells.Wake.release(); stopSelf(); return START_NOT_STICKY
        }
        if (running) { Bells.Wake.release(); return START_NOT_STICKY }
        running = true

        val b = Bells.effective(Repo.get(this).value) // Office mode: a single ring
        wake = getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "smriti:bells")
            .apply { acquire(BellLibrary.totalMs(b) + 15_000L) }
        Bells.Wake.release() // the service's own lock now keeps the phone awake
        val am = getSystemService(AudioManager::class.java)
        // "Ring on silent" plays the bell as media (media volume), so silent mode doesn't stop it.
        val usage = if (b.onSilent) AudioAttributes.USAGE_MEDIA else AudioAttributes.USAGE_NOTIFICATION
        val attrs = AudioAttributes.Builder().setUsage(usage)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()
        // On a call the bell does not ask for audio focus, so the call's sound is never lowered or interrupted.
        if (Build.VERSION.SDK_INT >= 26 && !OnCall.active(this)) {
            focus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK).setAudioAttributes(attrs).build()
                .also { am.requestAudioFocus(it) }
        }
        seq = BellSequence(this, usage).also {
            it.play(b.sound, b.rings, b.gapSec, onDone = { finish(showCard = true) })
        }
        return START_NOT_STICKY
    }

    private fun finish(showCard: Boolean) {
        seq?.stop(); seq = null
        focus?.let { getSystemService(AudioManager::class.java).abandonAudioFocusRequest(it) }
        focus = null
        wake?.let { if (it.isHeld) it.release() }
        wake = null
        running = false
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        if (showCard) runCatching {
            NotificationManagerCompat.from(this).notify(Bells.NOTIF_ID, Bells.notification(this, Bells.liveChannel(this), ringing = false))
        }
        stopSelf()
    }

    override fun onDestroy() {
        if (running) finish(showCard = false)
        super.onDestroy()
    }

    companion object {
        const val ACTION_RING = "app.smriti.action.BELL_RING"
        const val ACTION_STOP = "app.smriti.action.BELL_STOP"
        @Volatile var running = false
    }
}

/** Fires at each bell time: rings (unless it is quiet hours) and arms the next bell. */
class BellReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val s = Repo.get(context).value
        val b = s.bells
        val now = LocalDateTime.now()
        // While Smriti is off (Master Off) the bell keeps its timing but stays silent.
        if (b.enabled && !b.inQuiet(now.hour * 60 + now.minute) && !app.smriti.data.MasterOffLogic.isOff(s)) {
            Bells.Wake.hold(context)
            Bells.ring(context)
        }
        Bells.schedule(context)
    }
}
