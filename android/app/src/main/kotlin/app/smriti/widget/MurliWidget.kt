package app.smriti.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.graphics.Typeface
import android.text.StaticLayout
import android.text.TextPaint
import android.util.TypedValue
import android.widget.RemoteViews
import androidx.annotation.DrawableRes
import androidx.core.content.res.ResourcesCompat
import app.smriti.R
import app.smriti.data.DayPeriod
import app.smriti.data.Teachings
import app.smriti.data.periodFor
import java.time.LocalTime

/**
 * The 4×2 Murli point widget. A new point every hour; its theme (background, corner mark, colours)
 * follows the time of day in six periods, and never the phone's light or dark setting. A tap shows the
 * next point. Points too long to fit this widget at the smallest size (17 sp) are skipped, measured on
 * the phone itself at the widget's real size.
 */
object MurliWidget {
    const val ACTION_NEXT = "app.smriti.action.MURLI_NEXT"
    private const val PREFS = "smriti_widgets"

    private class Theme(@DrawableRes val bg: Int, @DrawableRes val mark: Int, val point: Int, val eyebrow: Int)

    /** One table for the six looks (from the design doc). */
    private val THEMES = mapOf(
        DayPeriod.AMRIT_VELA to Theme(R.drawable.murli_bg_amrit, R.drawable.murli_mark_amrit, 0xFFFFF8EC.toInt(), 0xFFE7C27C.toInt()),
        DayPeriod.MORNING to Theme(R.drawable.murli_bg_morning, R.drawable.murli_mark_morning, 0xFF3A1E08.toInt(), 0xFF6E3510.toInt()),
        DayPeriod.MIDDAY to Theme(R.drawable.murli_bg_midday, R.drawable.murli_mark_midday, 0xFF3A2228.toInt(), 0xFF8A4B57.toInt()),
        DayPeriod.AFTERNOON to Theme(R.drawable.murli_bg_afternoon, R.drawable.murli_mark_afternoon, 0xFFFFFFFF.toInt(), 0xFFE6FAF7.toInt()),
        DayPeriod.EVENING to Theme(R.drawable.murli_bg_evening, R.drawable.murli_mark_evening, 0xFFFFF8EC.toInt(), 0xFFFFE7C9.toInt()),
        DayPeriod.NIGHT to Theme(R.drawable.murli_bg_night, R.drawable.murli_mark_night, 0xFFFFF8EC.toInt(), 0xFFE7C27C.toInt()),
    )

    fun render(ctx: Context, ids: IntArray) {
        if (ids.isEmpty()) return
        app.smriti.data.Repo.get(ctx)   // loads the app language for the point and its labels
        val all = Teachings.all(ctx)
        if (all.isEmpty()) return
        val mgr = AppWidgetManager.getInstance(ctx)
        val period = periodFor(LocalTime.now().hour)
        val theme = THEMES.getValue(period)
        val slot = halfHoursSinceEpochLocal()
        for (id in ids) {
            val fitting = fittingIndices(ctx, mgr, id, all.map { it.text() })
            val list = if (fitting.isNotEmpty()) fitting else listOf(all.indices.minBy { all[it].text().length })
            val offset = prefs(ctx).getInt("murli_tap_$id", 0)
            val point = all[list[Math.floorMod(slot + offset, list.size.toLong()).toInt()]]
            val v = RemoteViews(ctx.packageName, R.layout.widget_murli)
            v.setInt(R.id.murli_root, "setBackgroundResource", theme.bg)
            v.setImageViewResource(R.id.murli_mark, theme.mark)
            v.setTextViewText(R.id.murli_eyebrow, app.smriti.i18n.tr("MURLI POINT · ${period.label}"))
            v.setTextColor(R.id.murli_eyebrow, theme.eyebrow)
            v.setTextViewText(R.id.murli_point, point.text())
            v.setTextColor(R.id.murli_point, theme.point)
            v.setContentDescription(R.id.murli_root, "Murli point. ${point.text()}. Tap for the next point.")
            v.setOnClickPendingIntent(R.id.murli_root, nextIntent(ctx, id))
            mgr.updateAppWidget(id, v)
        }
    }

    /** Tap: the next point (only the point changes, never the period). */
    fun next(ctx: Context, id: Int) {
        val p = prefs(ctx)
        p.edit().putInt("murli_tap_$id", p.getInt("murli_tap_$id", 0) + 1).apply()
        render(ctx, intArrayOf(id))
    }

    fun forget(ctx: Context, ids: IntArray) {
        val e = prefs(ctx).edit()
        ids.forEach { e.remove("murli_tap_$it") }
        e.apply()
    }

    private fun prefs(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun nextIntent(ctx: Context, id: Int): PendingIntent =
        PendingIntent.getBroadcast(ctx, 9300 + id,
            Intent(ctx, WidgetTickReceiver::class.java).setAction(ACTION_NEXT).putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    /** The Murli point changes every 30 minutes, on the hour and the half hour (local time). */
    private fun halfHoursSinceEpochLocal(): Long {
        val ms = System.currentTimeMillis()
        return (ms + java.util.TimeZone.getDefault().getOffset(ms)) / 1_800_000L
    }

    private fun hoursSinceEpochLocal(): Long {
        val ms = System.currentTimeMillis()
        return (ms + java.util.TimeZone.getDefault().getOffset(ms)) / 3_600_000L
    }

    // ---------- does a point fit? ----------

    private val cache = HashMap<String, List<Int>>()
    private var mukta: Typeface? = null

    /** Portrait size of a widget in dp: min width × max height; falls back to a typical 4×2. */
    private fun sizeDp(mgr: AppWidgetManager, id: Int): Pair<Int, Int> {
        val o = mgr.getAppWidgetOptions(id)
        val w = o.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH).takeIf { it > 0 } ?: 320
        val h = o.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT).takeIf { it > 0 } ?: 150
        return w to h
    }

    /**
     * Indices of the [texts] that fit a box of [boxW] × [boxH] px at [sp] in [face] (and in at most
     * [maxLines] lines, if given). Results are cached per widget size and font scale.
     */
    private fun fitting(ctx: Context, key: String, texts: List<String>, face: Typeface, sp: Float,
                        boxW: Int, boxH: Float, maxLines: Int = 0, spacing: Float = 1f): List<Int> {
        val k = "$key @ ${ctx.resources.configuration.fontScale} / ${texts.size} / ${app.smriti.i18n.I18n.lang}"
        cache[k]?.let { return it }
        val paint = TextPaint(TextPaint.ANTI_ALIAS_FLAG).apply {
            typeface = face
            textSize = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, sp, ctx.resources.displayMetrics)
        }
        val fits = texts.indices.filter { i ->
            val t = texts[i]
            val l = StaticLayout.Builder.obtain(t, 0, t.length, paint, boxW.coerceAtLeast(1)).setIncludePad(true)
                .setLineSpacing(0f, spacing).build()
            l.height <= boxH * 0.96f && (maxLines <= 0 || l.lineCount <= maxLines)   // a little room to spare
        }
        cache[k] = fits
        return fits
    }

    private fun dp(ctx: Context, v: Float) = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, ctx.resources.displayMetrics)
    private fun sp(ctx: Context, v: Float) = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, v, ctx.resources.displayMetrics)

    /** Murli point widget: the point box below the eyebrow, at the smallest size (18 sp Mukta Medium, lines × 1.1). */
    private fun fittingIndices(ctx: Context, mgr: AppWidgetManager, id: Int, texts: List<String>): List<Int> {
        val (wDp, hDp) = sizeDp(mgr, id)
        val face = mukta ?: runCatching { ResourcesCompat.getFont(ctx, R.font.mukta_medium) }.getOrNull()
            ?.also { mukta = it } ?: Typeface.DEFAULT
        val boxW = (dp(ctx, wDp.toFloat()) - dp(ctx, 36f)).toInt()
        val boxH = dp(ctx, hDp.toFloat()) - dp(ctx, 16f + 14f + 6f) - sp(ctx, 11f) * 1.45f
        return fitting(ctx, "murli2 $wDp x $hDp", texts, face, 18f, boxW, boxH, spacing = 1.1f)
    }

    /**
     * Main (yogi + teaching) widget: this hour's teaching among the points that fit its smaller teaching
     * area (12 sp Mukta, at most 3 lines). Longer points still appear in the Murli point widget and in the app.
     */
    fun teachingForMainWidget(ctx: Context, mgr: AppWidgetManager, id: Int): app.smriti.data.Teaching? {
        val all = Teachings.all(ctx)
        if (all.isEmpty()) return null
        val (wDp, hDp) = sizeDp(mgr, id)
        val tile = (hDp - 16).toFloat()                       // the yogi tile is square, as tall as the card's inside
        val boxW = (dp(ctx, wDp - 16f - tile - 18f)).toInt()
        val boxH = dp(ctx, hDp - 16f - 8f - 4f - 36f) - sp(ctx, 11f) * 1.45f
        val face = mukta ?: runCatching { ResourcesCompat.getFont(ctx, R.font.mukta_medium) }.getOrNull()
            ?.also { mukta = it } ?: Typeface.DEFAULT
        val fit = fitting(ctx, "main2 $wDp x $hDp", all.map { it.text() }, face, 12f, boxW, boxH, maxLines = 3, spacing = 1.15f)
        val list = if (fit.isNotEmpty()) fit else listOf(all.indices.minBy { all[it].text().length })
        return all[list[Math.floorMod(hoursSinceEpochLocal(), list.size.toLong()).toInt()]]
    }
}

class SmritiMurliWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, appWidgetIds: IntArray) = Widgets.refresh(context)
    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, appWidgetId: Int, newOptions: android.os.Bundle) =
        Widgets.refresh(context)
    override fun onDeleted(context: Context, appWidgetIds: IntArray) = MurliWidget.forget(context, appWidgetIds)
    override fun onDisabled(context: Context) = Widgets.refresh(context)
}
