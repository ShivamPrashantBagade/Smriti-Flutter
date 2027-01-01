package app.smriti.ui

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.view.WindowManager
import app.smriti.CrashLog
import app.smriti.alarm.Bells
import app.smriti.alarm.MasterOffCtl
import app.smriti.alarm.Notifier
import app.smriti.alarm.PauseTimeout
import app.smriti.alarm.Perms
import app.smriti.alarm.ReminderLog
import app.smriti.alarm.Scheduler
import app.smriti.data.ActiveSession
import app.smriti.data.AppState
import app.smriti.data.History
import app.smriti.data.ModeLogic
import app.smriti.data.Repo
import app.smriti.data.findDrill
import app.smriti.ui.drill.DrillActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** What follows a change, one after the other, for every screen. */
private val follow = java.util.concurrent.Executors.newSingleThreadExecutor()

/**
 * The one channel between the Flutter screens and the phone ("smriti/native").
 *
 * The app's data is one JSON document. A screen changes it and sends the whole document here ("setState"); it is
 * saved, and [Effects] brings alarms, notifications, bells and widgets in step with what changed. When an alarm or a
 * notification button changes the data instead, the new document is sent to every open screen ("state").
 */
class Bridge(private val activity: Activity, engine: FlutterEngine) : MethodChannel.MethodCallHandler {
    var route: String? = null
    var drill: Map<String, Any?>? = null
    private val ctx: Context = activity.applicationContext
    private val main = Handler(Looper.getMainLooper())
    private val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "smriti/native").also { it.setMethodCallHandler(this) }
    private val sounds = Sounds(activity) { kind -> channel.invokeMethod("audioEnded", kind) }
    private var permission: MethodChannel.Result? = null
    private val listener: (AppState, Any?) -> Unit = { _, from ->
        if (from !== this) main.post { channel.invokeMethod("state", Repo.get(ctx).json()) }
    }

    init { Repo.get(ctx).listen(listener) }

    fun dispose() {
        Repo.get(ctx).unlisten(listener)
        channel.setMethodCallHandler(null)
        sounds.release()
    }

    fun sendRoute(r: String) = channel.invokeMethod("route", r)
    fun sendDrill(d: Map<String, Any?>) { drill = d; channel.invokeMethod("drill", d) }

    fun onPermissionResult(code: Int) {
        if (code == REQ) { permission?.success(Perms.notifications(ctx)); permission = null }
    }

    private fun perms() = Perms.state(ctx).let {
        mapOf("notifications" to it.notifications, "exactAlarms" to it.exactAlarms, "fullScreen" to it.fullScreen,
            "battery" to it.battery, "directLaunch" to it.directLaunch)
    }

    private fun version(): String = runCatching { ctx.packageManager.getPackageInfo(ctx.packageName, 0).versionName }.getOrNull() ?: "?"

    private fun start(i: Intent): Boolean = runCatching { activity.startActivity(i) }.isSuccess

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        fun s(k: String) = call.argument<String>(k).orEmpty()
        fun i(k: String) = call.argument<Number>(k)?.toInt() ?: 0
        val done = { result.success(null) }
        when (call.method) {
            "load" -> {
                runCatching { MasterOffCtl.catchUp(ctx); History.catchUp(ctx) }
                val (maker, tips) = Perms.manufacturerTips()
                result.success(mapOf(
                    "platform" to "android", "sdk" to Build.VERSION.SDK_INT, "state" to Repo.get(ctx).json(), "history" to History.raw(ctx),
                    "installed" to History.installDate(ctx).toString(), "version" to version(),
                    "maker" to maker, "tips" to tips, "perms" to perms(), "route" to route, "drill" to drill,
                    "reducedMotion" to (Settings.Global.getFloat(ctx.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f),
                    "crash" to CrashLog.hasPending(ctx),
                ))
                route = null
            }
            "setState" -> {
                val before = Repo.get(ctx).replace(call.arguments as String, this)
                val after = Repo.get(ctx).value
                // Setting some twenty alarms again takes a weak phone a moment; the screen must not wait for it.
                follow.execute { runCatching { Effects.apply(ctx, before, after) }.onFailure { ReminderLog.add(ctx, "following a change failed: $it") } }
                done()
            }
            "history" -> { runCatching { History.catchUp(ctx) }; result.success(History.raw(ctx)) }
            "saveHistory", "plan" -> done()          // the iPhone app's part; Android keeps these itself
            "kvGet" -> result.success(kv().getString(call.arguments as String, null))
            "kvSet" -> { kv().edit().putString(s("k"), s("v")).apply(); done() }

            "perms" -> result.success(perms())
            "askNotifications" -> when {
                Perms.notifications(ctx) -> result.success(true)
                Build.VERSION.SDK_INT >= 33 -> { permission = result; activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQ) }
                else -> { Perms.open(activity, Perms.notificationSettings(ctx)); result.success(false) }
            }
            "openPerm" -> {
                Perms.open(activity, when (call.arguments as String) {
                    "exactAlarms" -> Perms.exactAlarmSettings(ctx)
                    "fullScreen" -> Perms.fullScreenSettings(ctx)
                    "directLaunch" -> Perms.directLaunchSettings(ctx)
                    "battery" -> Perms.batterySettings(ctx)
                    else -> Perms.notificationSettings(ctx)
                })
                done()
            }

            "openDrill" -> {
                activity.startActivity(DrillActivity.intent(activity, s("id"), i("stage"), call.argument<Boolean>("office") == true))
                result.success(true)
            }
            "closeDrill" -> {
                if (call.argument<Boolean>("main") == true) activity.startActivity(Intent(activity, MainActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                    .apply { call.argument<String>("route")?.let { putExtra(MainActivity.EXTRA_ROUTE, it) } })
                activity.finish()
                done()
            }
            "ringing" -> { DrillActivity.ringingStage = call.arguments == true; done() }
            "stopBells" -> { Bells.stopRinging(ctx); done() }
            "screenOn" -> result.success(ctx.getSystemService(PowerManager::class.java)?.isInteractive ?: true)
            "keepOn" -> {
                if (call.arguments == true) activity.window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                else activity.window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                done()
            }
            "log" -> { ReminderLog.add(ctx, call.arguments as String); done() }

            "musicOpen" -> { sounds.musicOpen(call.arguments as String); done() }
            "musicPlay" -> { sounds.musicPlay(call.arguments == true); done() }
            "musicLevel" -> { sounds.musicLevel((call.arguments as Number).toFloat()); done() }
            "musicClose" -> { sounds.musicClose(); done() }
            "previewPlay" -> { sounds.previewPlay(call.arguments as String); done() }
            "previewStop" -> { sounds.previewStop(); done() }
            "bellPlay" -> { sounds.bellPlay(s("sound"), i("rings"), i("gap")); done() }
            "bellStop" -> { sounds.bellStop(); done() }
            "notifPlay" -> { sounds.notifPlay(call.arguments as String); done() }
            "notifStop" -> { sounds.notifStop(); done() }
            "chime" -> { sounds.chime(); done() }
            "celebrate" -> { sounds.celebrate(); done() }
            "haptic" -> { sounds.haptic(call.arguments as String, activity.window?.decorView); done() }

            "health" -> result.success(ReminderLog.health(ctx))
            "reminderLog" -> result.success(ReminderLog.read(ctx))
            "testReminder" -> {
                val st = Repo.get(ctx).value
                val d = st.drills.firstOrNull()
                val mode = ModeLogic.liveMode(st)
                if (d == null) result.success(mapOf("ok" to false, "why" to ""))
                else {
                    ReminderLog.add(ctx, "test notification ($mode mode)")
                    val ok = Notifier.showDrill(ctx, d, mode, st.prefs, withFullScreen = false)
                    result.success(mapOf("ok" to ok, "name" to d.name, "why" to (Notifier.blockReason(ctx, mode, st.prefs) ?: "unknown reason")))
                }
            }
            "emailReminders" -> { CrashLog.sendReminderReport(activity, call.arguments as String); done() }
            "feedback" -> { CrashLog.sendFeedback(activity); done() }
            "crashSend" -> { CrashLog.sendPending(activity); done() }
            "crashDismiss" -> { CrashLog.dismissPending(ctx); done() }
            "testCrash" -> { done(); main.post { throw RuntimeException("SMRITI test crash (Settings › version tapped 7 times)") } }
            "dartError" -> { CrashLog.note(ctx, call.arguments as String); done() }
            "openUrl" -> result.success(start(Intent(Intent.ACTION_VIEW, Uri.parse(call.arguments as String))))

            "shareApps" -> result.success(Share.apps(ctx))
            "share" -> result.success(runCatching {
                Share.send(activity, call.argument<ByteArray>("png")!!, s("text"), s("target"), s("title"))
            }.getOrDefault(false))
            else -> result.notImplemented()
        }
    }

    private fun kv() = ctx.getSharedPreferences("smriti_flutter", Context.MODE_PRIVATE)

    private companion object { const val REQ = 4101 }
}

/** Brings the phone in step with a change made on a screen: alarms, bells, notifications and Master Off. */
object Effects {
    fun apply(ctx: Context, old: AppState, new: AppState) {
        val now = System.currentTimeMillis()
        val was = old.drills.associateBy { it.id }
        val ids = new.drills.map { it.id }.toSet()
        old.drills.filter { it.id !in ids }.forEach { Scheduler.cancelAllFor(ctx, it.id); Notifier.cancelDrill(ctx, it.id) }

        if (old.prefs.notifSound != new.prefs.notifSound || old.prefs.language != new.prefs.language) Notifier.ensureChannels(ctx)

        val moChanged = old.masterOff != new.masterOff
        val all = old.prefs.remindersOn != new.prefs.remindersOn || old.prefs.onboarded != new.prefs.onboarded || moChanged
        new.drills.filter { all || was[it.id] != it }.forEach { Scheduler.schedule(ctx, it) }
        new.drills.filter { !it.scheduled && was[it.id]?.scheduled == true }.forEach { Scheduler.cancelAllFor(ctx, it.id); Notifier.cancelDrill(ctx, it.id) }

        for ((key, until) in new.snoozes) if (old.snoozes[key] != until || all) {
            val id = key.substringAfter('|')
            if (until > now && new.prefs.remindersOn) Scheduler.scheduleSnooze(ctx, id, until)
            Notifier.cancelDrill(ctx, id)
        }
        (old.snoozes.keys - new.snoozes.keys).forEach { Scheduler.cancel(ctx, it.substringAfter('|'), snooze = true) }
        (new.skips - old.skips).forEach { Notifier.cancelDrill(ctx, it.substringAfter('|')) }
        (new.completions - old.completions.toSet()).filter { it.full }.forEach { Notifier.cancelDrill(ctx, it.drillId) }

        if (old.bells != new.bells || moChanged) Bells.schedule(ctx)
        if (moChanged) {
            MasterOffCtl.cancelNotification(ctx)
            MasterOffCtl.arm(ctx)
            if (new.masterOff?.isOff(now) == true) MasterOffCtl.quietNow(ctx)
        }

        val a = new.active
        val b = old.active
        if (a != null && (b == null || a.drillId != b.drillId || a.startedAt != b.startedAt)) {
            Notifier.cancelDrill(ctx, a.drillId)
            Scheduler.cancel(ctx, a.drillId, snooze = true)
            new.findDrill(ctx, a.drillId)?.let { Notifier.showSession(ctx, it, a.office) }
        }
        if (a == null && b != null) Notifier.cancelSession(ctx)
        if (a?.isPaused == true && b?.pausedAt != a.pausedAt) PauseTimeout.arm(ctx, a.pausedAt + ActiveSession.PAUSE_LIMIT_MS)
        else if (a?.isPaused != true && b?.isPaused == true) PauseTimeout.disarm(ctx)
    }
}
