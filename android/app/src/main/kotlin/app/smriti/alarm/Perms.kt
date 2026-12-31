package app.smriti.alarm

import android.annotation.SuppressLint
import android.app.AlarmManager
import android.app.NotificationManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import androidx.core.app.NotificationManagerCompat

data class PermState(
    val notifications: Boolean,
    val exactAlarms: Boolean,
    val fullScreen: Boolean,
    val battery: Boolean,
    val directLaunch: Boolean,
) {
    val anyBlocked: Boolean get() = !notifications || !exactAlarms
}

object Perms {
    fun notifications(ctx: Context): Boolean = NotificationManagerCompat.from(ctx).areNotificationsEnabled()

    fun exactAlarms(ctx: Context): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
            ctx.getSystemService(AlarmManager::class.java).canScheduleExactAlarms()

    fun fullScreen(ctx: Context): Boolean =
        Build.VERSION.SDK_INT < 34 ||
            ctx.getSystemService(NotificationManager::class.java).canUseFullScreenIntent()

    fun battery(ctx: Context): Boolean =
        ctx.getSystemService(PowerManager::class.java).isIgnoringBatteryOptimizations(ctx.packageName)

    /** "Display over other apps": lets a Home-mode drill open full screen by itself, even while the phone is in use. */
    fun directLaunch(ctx: Context): Boolean = Settings.canDrawOverlays(ctx)

    fun state(ctx: Context) = PermState(notifications(ctx), exactAlarms(ctx), fullScreen(ctx), battery(ctx), directLaunch(ctx))

    private fun pkg(ctx: Context): Uri = Uri.parse("package:${ctx.packageName}")

    fun appDetails(ctx: Context) = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, pkg(ctx))

    fun notificationSettings(ctx: Context): Intent =
        Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, ctx.packageName)

    fun exactAlarmSettings(ctx: Context): Intent =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S)
            Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, pkg(ctx))
        else appDetails(ctx)

    fun fullScreenSettings(ctx: Context): Intent =
        if (Build.VERSION.SDK_INT >= 34)
            Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, pkg(ctx))
        else notificationSettings(ctx)

    fun directLaunchSettings(ctx: Context): Intent =
        Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, pkg(ctx))

    /**
     * Battery: opens SMRITI's App info, where the user picks Battery › Unrestricted themselves.
     * (No direct "ignore battery optimisations" request, which Google Play restricts to a few app types.)
     */
    fun batterySettings(ctx: Context): Intent = appDetails(ctx)

    fun open(ctx: Context, intent: Intent) {
        try {
            ctx.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (e: ActivityNotFoundException) {
            ctx.startActivity(appDetails(ctx).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (e: SecurityException) {
            ctx.startActivity(appDetails(ctx).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }

    /** "Don't kill my reminders" tips for the detected manufacturer. */
    fun manufacturerTips(): Pair<String, List<String>> {
        val m = Build.MANUFACTURER.lowercase()
        val name = Build.MANUFACTURER.replaceFirstChar { it.uppercase() }
        val steps = when {
            m.contains("xiaomi") || m.contains("redmi") || m.contains("poco") -> listOf(
                "Open Settings › Apps › Manage apps › SMRITI",
                "Battery saver › No restrictions",
                "Turn on Autostart",
            )
            m.contains("samsung") -> listOf(
                "Open Settings › Apps › SMRITI › Battery",
                "Choose Unrestricted",
                "Remove SMRITI from Sleeping apps, if listed",
            )
            m.contains("oneplus") || m.contains("oppo") || m.contains("realme") -> listOf(
                "Open Settings › Apps › SMRITI › Battery usage",
                "Allow background activity",
                "Allow auto launch, if shown",
            )
            m.contains("vivo") || m.contains("iqoo") -> listOf(
                "Open Settings › Battery › Background power consumption",
                "Allow SMRITI high background usage",
                "Turn on Autostart for SMRITI",
            )
            m.contains("huawei") || m.contains("honor") -> listOf(
                "Open Settings › Battery › App launch",
                "Set SMRITI to Manage manually",
                "Allow auto-launch and run in background",
            )
            else -> listOf(
                "Open Settings › Apps › SMRITI › Battery",
                "Choose Unrestricted",
                "Remove SMRITI from sleeping apps, if listed",
            )
        }
        return name to steps
    }
}
