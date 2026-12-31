package app.smriti.widget

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.widget.RemoteViews
import app.smriti.R
import app.smriti.data.LiveMode
import app.smriti.data.ModeLogic
import app.smriti.data.Mood
import app.smriti.data.Repo
import app.smriti.data.Teachings
import app.smriti.data.WidgetLogic
import app.smriti.data.toEpochMs
import app.smriti.ui.MainActivity
import app.smriti.ui.drill.DrillActivity
import java.time.LocalDateTime

/**
 * The two home-screen widgets. Both draw from the same state: the yogi's mood from today's drills,
 * and (main widget only) BapDada's teaching for this hour. They redraw whenever SMRITI's data changes,
 * at the top of each hour, and when a drill starts waiting.
 */
object Widgets {
    private const val ACTION_TICK = "app.smriti.action.WIDGET_TICK"
    private val main = Handler(Looper.getMainLooper())
    private var pending: Runnable? = null

    private fun ids(ctx: Context, cls: Class<*>): IntArray =
        runCatching { AppWidgetManager.getInstance(ctx).getAppWidgetIds(ComponentName(ctx, cls)) }.getOrDefault(IntArray(0))

    /** Redraw soon (several data changes in a row become one redraw). */
    fun refreshSoon(ctx: Context) {
        val app = ctx.applicationContext
        pending?.let { main.removeCallbacks(it) }
        pending = Runnable { refresh(app) }.also { main.postDelayed(it, 400) }
    }

    fun refresh(ctx: Context) {
        val mainIds = ids(ctx, SmritiWidget::class.java)
        val yogiIds = ids(ctx, SmritiYogiWidget::class.java)
        val murliIds = ids(ctx, SmritiMurliWidget::class.java)
        if (mainIds.isEmpty() && yogiIds.isEmpty() && murliIds.isEmpty()) { cancelTick(ctx); return }
        MurliWidget.render(ctx, murliIds)
        val mgr = AppWidgetManager.getInstance(ctx)
        val s = Repo.get(ctx).value
        val now = LocalDateTime.now()
        val ui = WidgetLogic.state(s, now)
        val art = when (ui.mood) {
            Mood.RADIANT -> R.drawable.widget_yogi_radiant
            Mood.PEACEFUL -> R.drawable.widget_yogi_peaceful
            Mood.NUDGE -> R.drawable.widget_yogi_nudge
            Mood.WAITING -> R.drawable.widget_yogi_waiting
            Mood.SAD -> R.drawable.widget_yogi_sad
        }
        val moodWord = when (ui.mood) {
            Mood.RADIANT -> "योगी प्रसन्न है"
            Mood.PEACEFUL -> "योगी शांत है"
            Mood.NUDGE, Mood.WAITING -> "योगी इंतज़ार में है"
            Mood.SAD -> "योगी थोड़ा उदास है"
        }
        val start = startIntent(ctx, ui.target?.id, ModeLogic.liveMode(s) == LiveMode.OFFICE)
        val home = routeIntent(ctx, 9100, "today")

        for (mainId in mainIds) {
            // the teaching for this hour, among the points that fit this widget's teaching area
            val t = MurliWidget.teachingForMainWidget(ctx, mgr, mainId)
            val v = RemoteViews(ctx.packageName, R.layout.widget_main)
            v.setImageViewResource(R.id.yogi, art)
            v.setContentDescription(R.id.yogi, "$moodWord। ${ui.status}")
            v.setTextViewText(R.id.status, ui.status)
            v.setTextViewText(R.id.teaching, t?.text() ?: "कितने भी बिज़ी हो, एक मिनट निकालो।")
            v.setTextViewText(R.id.chip, ui.chip)
            v.setOnClickPendingIntent(R.id.widget_root, home)
            v.setOnClickPendingIntent(R.id.yogi_box, start)
            v.setOnClickPendingIntent(R.id.chip, start)
            v.setOnClickPendingIntent(R.id.teach_box, routeIntent(ctx, 9103, "teaching/${t?.id ?: ""}"))
            mgr.updateAppWidget(mainId, v)
        }
        if (yogiIds.isNotEmpty()) {
            val v = RemoteViews(ctx.packageName, R.layout.widget_yogi)
            v.setImageViewResource(R.id.yogi, art)
            v.setContentDescription(R.id.yogi, "$moodWord। ${ui.status}")
            v.setTextViewText(R.id.status, ui.status)
            v.setOnClickPendingIntent(R.id.widget_root, start)
            mgr.updateAppWidget(yogiIds, v)
        }
        // The Murli point widget changes every half hour (:00 and :30).
        val next = WidgetLogic.nextChange(s, now)
        val halfHour = now.withSecond(0).withNano(0).let { if (it.minute < 30) it.withMinute(30) else it.withMinute(0).plusHours(1) }
        scheduleTick(ctx, if (murliIds.isNotEmpty() && halfHour.isBefore(next)) halfHour else next)
    }

    /** Starts the waiting or next drill straight away; with nothing to start, opens Today. */
    private fun startIntent(ctx: Context, drillId: String?, office: Boolean): PendingIntent {
        if (drillId == null) return routeIntent(ctx, 9101, "today")
        val i = DrillActivity.intent(ctx, drillId, DrillActivity.STAGE_SESSION, office)
        return PendingIntent.getActivity(ctx, 9102, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    private fun routeIntent(ctx: Context, code: Int, route: String): PendingIntent {
        val i = Intent(ctx, MainActivity::class.java)
            .setData(Uri.parse("smriti://route/$route"))
            .putExtra(MainActivity.EXTRA_ROUTE, route)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        return PendingIntent.getActivity(ctx, code, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    private fun tickIntent(ctx: Context, flags: Int): PendingIntent? =
        PendingIntent.getBroadcast(ctx, 9110, Intent(ctx, WidgetTickReceiver::class.java).setAction(ACTION_TICK),
            flags or PendingIntent.FLAG_IMMUTABLE)

    /** A gentle, non-waking alarm: if the phone sleeps through the hour, the widget catches up on wake. */
    private fun scheduleTick(ctx: Context, at: LocalDateTime) {
        val pi = tickIntent(ctx, PendingIntent.FLAG_UPDATE_CURRENT) ?: return
        ctx.getSystemService(AlarmManager::class.java).setWindow(AlarmManager.RTC, at.toEpochMs(), 2 * 60_000L, pi)
    }

    private fun cancelTick(ctx: Context) {
        tickIntent(ctx, PendingIntent.FLAG_NO_CREATE)?.let { ctx.getSystemService(AlarmManager::class.java).cancel(it); it.cancel() }
    }
}

class SmritiWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, appWidgetIds: IntArray) = Widgets.refresh(context)
    override fun onDisabled(context: Context) = Widgets.refresh(context)
}

class SmritiYogiWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, appWidgetIds: IntArray) = Widgets.refresh(context)
    override fun onDisabled(context: Context) = Widgets.refresh(context)
}

class WidgetTickReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == MurliWidget.ACTION_NEXT) {
            val id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
            if (id != AppWidgetManager.INVALID_APPWIDGET_ID) { MurliWidget.next(context, id); return }
        }
        Widgets.refresh(context)
        runCatching { app.smriti.data.History.catchUp(context) }   // freeze yesterday into the Journey history
    }
}
