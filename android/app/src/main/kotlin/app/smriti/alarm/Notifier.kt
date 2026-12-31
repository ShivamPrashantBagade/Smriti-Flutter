package app.smriti.alarm

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.AudioAttributes
import android.net.Uri
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import app.smriti.R
import app.smriti.data.Drill
import app.smriti.data.LiveMode
import app.smriti.data.Prefs
import app.smriti.data.Scenes
import app.smriti.ui.MainActivity
import app.smriti.ui.drill.DrillActivity

/**
 * Notification channels (a channel's sound/vibration is fixed once created, so each
 * combination of the Sound and Vibration settings has its own channel):
 *  - drill_discreet: Sound off in Settings: no sound, two soft taps.
 *  - drill_quiet: no sound, no vibration.
 *  - drill_chime_v2: Sound on (Home and Office): soft chime + two taps.
 *  - drill_chime_novib_v2: soft chime, no vibration.
 *  - drill_session: ongoing session, silent.
 */
object Notifier {
    const val CH_TAPS = "drill_discreet"
    const val CH_QUIET = "drill_quiet"
    // v2: the sound is referred to by name. The old channels stored the chime by resource number,
    // which changes between builds, so on updated phones they pointed at nothing and stayed silent.
    // A channel's sound can never be changed, hence new channel ids.
    /** One channel per reminder sound (a channel's sound can never change), with and without vibration. */
    // "v44": the three sounds were replaced by WAV files in app 4.4 (a channel's sound can't change).
    private const val SOUND_PREFIX = "drill_snd44_"
    private const val OLD_SOUND_PREFIX = "drill_sound_"
    fun soundChannel(soundKey: String, vibrate: Boolean) = SOUND_PREFIX + soundKey + if (vibrate) "" else "_novib"
    private val OLD_CHANNELS = listOf("drill_immersive_sound", "drill_immersive_sound_novib", "drill_chime_v2", "drill_chime_novib_v2")
    const val CH_SESSION = "drill_session"
    private const val SESSION_ID = 7777
    private const val ACCENT = 0xFF2C6A66.toInt()

    fun ensureChannels(ctx: Context) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        val picked = app.smriti.data.NotifSounds.of(app.smriti.data.Repo.get(ctx).value.prefs.notifSound)
        val chime = rawSoundUri(ctx, picked.res)
        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        val taps = longArrayOf(0, 40, 120, 40)

        fun channel(id: String, name: String, desc: String, sound: Boolean, vibrate: Boolean,
                    importance: Int = NotificationManager.IMPORTANCE_HIGH) =
            NotificationChannel(id, app.smriti.i18n.tr(name), importance).apply {
                description = app.smriti.i18n.tr(desc)
                if (sound) setSound(chime, attrs) else setSound(null, null)
                enableVibration(vibrate)
                if (vibrate) vibrationPattern = taps
                lockscreenVisibility = Notification.VISIBILITY_PRIVATE
                setShowBadge(false)
            }

        OLD_CHANNELS.forEach { nm.deleteNotificationChannel(it) }
        // Only the chosen sound's channels stay; the others are removed so Android settings stay tidy.
        val keep = setOf(soundChannel(picked.key, true), soundChannel(picked.key, false))
        nm.notificationChannels.filter { (it.id.startsWith(SOUND_PREFIX) && it.id !in keep) || it.id.startsWith(OLD_SOUND_PREFIX) }
            .forEach { nm.deleteNotificationChannel(it.id) }
        nm.createNotificationChannels(listOf(
            channel(CH_TAPS, "Drill reminders · gentle taps", "Reminders with two soft taps and no sound (Sound off in SMRITI settings).", sound = false, vibrate = true),
            channel(CH_QUIET, "Drill reminders · silent", "Silent reminders without vibration.", sound = false, vibrate = false),
            channel(soundChannel(picked.key, true), "Drill reminders · ${picked.label}", "Drill reminders with ${picked.label}. Change it in SMRITI › Settings.", sound = true, vibrate = true),
            channel(soundChannel(picked.key, false), "Drill reminders · ${picked.label}, no vibration", "Drill reminders with ${picked.label}, without vibration.", sound = true, vibrate = false),
            channel(CH_SESSION, "Drill in progress", "Shown while a drill session is running.", sound = false, vibrate = false,
                importance = NotificationManager.IMPORTANCE_LOW),
        ))
    }

    /** A raw sound by name (android.resource://package/raw/name): stays valid across app updates. */
    fun rawSoundUri(ctx: Context, res: Int): Uri =
        Uri.parse("android.resource://${ctx.packageName}/raw/${ctx.resources.getResourceEntryName(res)}")

    fun permissionOk(ctx: Context): Boolean = canPost(ctx)

    private fun canPost(ctx: Context): Boolean =
        Build.VERSION.SDK_INT < 33 ||
            ContextCompat.checkSelfPermission(ctx, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    fun notifId(drillId: String): Int = (drillId.hashCode() and 0x0FFFFFFF) + 1000

    private fun req(drillId: String, slot: Int): Int = (drillId.hashCode() and 0x00FFFFFF) * 8 + slot

    /** True when SMRITI may show notifications and the drill channel for [mode] is not switched off. */
    fun canShowDrill(ctx: Context, mode: LiveMode, prefs: Prefs): Boolean = blockReason(ctx, mode, prefs) == null

    /** Why a drill notification can't be shown right now, or null when it can. */
    fun blockReason(ctx: Context, mode: LiveMode, prefs: Prefs): String? {
        if (!canPost(ctx)) return "notification permission not granted"
        if (!NotificationManagerCompat.from(ctx).areNotificationsEnabled()) return "SMRITI notifications are turned off"
        ensureChannels(ctx)
        val id = channelFor(mode, prefs)
        val ch = ctx.getSystemService(NotificationManager::class.java).getNotificationChannel(id)
        if (ch != null && ch.importance == NotificationManager.IMPORTANCE_NONE) return "category '${ch.name}' is turned off"
        return null
    }

    /**
     * Home and Office reminders both sound the soft notification chime (unless Sound is off in Settings).
     * The difference is what follows: Home opens the drill full screen; Office shows only the notification,
     * and the drill it opens plays without sound.
     */
    @Suppress("UNUSED_PARAMETER")
    private fun channelFor(mode: LiveMode, prefs: Prefs): String = when {
        !prefs.sound -> if (prefs.vibration) CH_TAPS else CH_QUIET
        else -> soundChannel(app.smriti.data.NotifSounds.of(prefs.notifSound).key, prefs.vibration)
    }

    /** Posts the drill reminder. Returns false when it could not be shown (notifications off or blocked). */
    fun showDrill(ctx: Context, d: Drill, mode: LiveMode, prefs: Prefs, withFullScreen: Boolean = true): Boolean {
        blockReason(ctx, mode, prefs)?.let { ReminderLog.add(ctx, "  notification NOT shown for ${d.name}: $it"); return false }
        val office = mode == LiveMode.OFFICE
        val channel = channelFor(mode, prefs)
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE

        val beginPi = PendingIntent.getActivity(ctx, req(d.id, 1),
            DrillActivity.intent(ctx, d.id, DrillActivity.STAGE_SESSION, office), flags)
        val snoozePi = PendingIntent.getBroadcast(ctx, req(d.id, 2),
            Intent(ctx, ActionReceiver::class.java)
                .setAction(ActionReceiver.ACTION_SNOOZE)
                .setData(Uri.parse("smriti://snooze/${d.id}"))
                .putExtra(Scheduler.EXTRA_ID, d.id), flags)
        val cancelPi = PendingIntent.getBroadcast(ctx, req(d.id, 5),
            Intent(ctx, ActionReceiver::class.java)
                .setAction(ActionReceiver.ACTION_CANCEL)
                .setData(Uri.parse("smriti://cancel/${d.id}"))
                .putExtra(Scheduler.EXTRA_ID, d.id), flags)
        val reminderPi = PendingIntent.getActivity(ctx, req(d.id, 3),
            DrillActivity.intent(ctx, d.id, DrillActivity.STAGE_REMINDER, office), flags)
        val openAppPi = PendingIntent.getActivity(ctx, req(d.id, 4),
            Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP), flags)

        val public = NotificationCompat.Builder(ctx, channel)
            .setSmallIcon(R.drawable.ic_smriti_mono)
            .setColor(ACCENT)
            .setContentTitle(app.smriti.i18n.tr("SMRITI"))
            .setContentText(app.smriti.i18n.tr("A moment for remembrance"))
            .build()

        val b = NotificationCompat.Builder(ctx, channel)
            .setSmallIcon(R.drawable.ic_smriti_mono)
            .setColor(ACCENT)
            .setContentTitle(app.smriti.i18n.tr("${d.name} · ${d.durationMin} min"))
            .setContentText(app.smriti.i18n.tr(d.message.ifBlank { d.line.ifBlank { "A moment for remembrance" } }))
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setPublicVersion(public)
            .setAutoCancel(true)
            // Tapping opens the drill full screen; in Office mode it stays silent (the drill knows the mode).
            .setContentIntent(reminderPi)
            .addAction(0, app.smriti.i18n.tr("Begin"), beginPi)
            .addAction(0, app.smriti.i18n.tr("In 10 min"), snoozePi)
            .addAction(0, app.smriti.i18n.tr("Cancel"), cancelPi)
            .setTimeoutAfter((d.durationMin + 20) * 60_000L)

        if (!office) {
            artBitmap(ctx, d.theme)?.let { b.setLargeIcon(it) }
            if (withFullScreen && prefs.fullScreenPreferred && Perms.fullScreen(ctx)) b.setFullScreenIntent(reminderPi, true)
        }
        return try {
            NotificationManagerCompat.from(ctx).notify(notifId(d.id), b.build())
            val imp = ctx.getSystemService(NotificationManager::class.java).getNotificationChannel(channel)?.importance
            ReminderLog.add(ctx, "  notification shown for ${d.name} on '$channel' (importance $imp)")
            true
        } catch (e: Exception) {
            // Notifications were revoked between the check and the post; Permission Health will show it.
            ReminderLog.add(ctx, "  notification FAILED for ${d.name}: ${e.javaClass.simpleName} ${e.message}")
            false
        }
    }

    fun cancelDrill(ctx: Context, drillId: String) {
        NotificationManagerCompat.from(ctx).cancel(notifId(drillId))
    }

    fun showSession(ctx: Context, d: Drill, office: Boolean) {
        if (!canPost(ctx)) return
        val pi = PendingIntent.getActivity(ctx, 9001,
            DrillActivity.intent(ctx, d.id, DrillActivity.STAGE_RESUME, office),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val n = NotificationCompat.Builder(ctx, CH_SESSION)
            .setSmallIcon(R.drawable.ic_smriti_mono)
            .setColor(ACCENT)
            .setContentTitle(app.smriti.i18n.tr("In remembrance · ${d.name}"))
            .setContentText(app.smriti.i18n.tr("Tap to return to your drill"))
            .setOngoing(true)
            .setSilent(true)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setContentIntent(pi)
            .build()
        try {
            NotificationManagerCompat.from(ctx).notify(SESSION_ID, n)
        } catch (e: SecurityException) { }
    }

    fun cancelSession(ctx: Context) {
        NotificationManagerCompat.from(ctx).cancel(SESSION_ID)
    }

    /** The drill's picture, cropped square, for the heads-up large icon. */
    private fun artBitmap(ctx: Context, themeKey: String): Bitmap? = runCatching {
        val src = ctx.assets.open("flutter_assets/assets/posters/${Scenes.of(themeKey).poster}.webp").use { BitmapFactory.decodeStream(it) }
        val side = minOf(src.width, src.height)
        val sq = Bitmap.createBitmap(src, (src.width - side) / 2, (src.height - side) / 2, side, side)
        Bitmap.createScaledBitmap(sq, 192, 192, true)
    }.getOrNull()
}
