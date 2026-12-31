package app.smriti

import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.widget.Toast
import java.io.File
import java.io.PrintWriter
import java.io.StringWriter
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter

/**
 * Offline crash reports. A crash is written to a small file on the phone; the next time SMRITI opens,
 * Today offers to send it. Sending opens the user's email app with the report filled in, addressed to
 * [EMAIL]; nothing leaves the phone unless the user sends it.
 */
object CrashLog {
    const val EMAIL = "bkshivam2035@gmail.com"
    private const val MAX_FILE = 16_000
    private const val MAX_MAIL = 9_000

    /** The screen on view (navigation route), written into the report. */
    @Volatile var screen: String = "start"

    private fun dir(ctx: Context) = File(ctx.filesDir, "crash").apply { mkdirs() }
    private fun pendingFile(ctx: Context) = File(dir(ctx), "pending.txt")
    private fun lastFile(ctx: Context) = File(dir(ctx), "last.txt")

    fun install(app: Context) {
        val ctx = app.applicationContext
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, error ->
            runCatching {
                val report = build(ctx, thread, error)
                pendingFile(ctx).writeText(report)
                lastFile(ctx).writeText(report)
            }
            previous?.uncaughtException(thread, error)
        }
    }

    fun deviceInfo(ctx: Context): String {
        val (name, code) = runCatching {
            val p = ctx.packageManager.getPackageInfo(ctx.packageName, 0)
            @Suppress("DEPRECATION")
            val vc = if (Build.VERSION.SDK_INT >= 28) p.longVersionCode else p.versionCode.toLong()
            (p.versionName ?: "?") to vc
        }.getOrDefault("?" to 0L)
        return buildString {
            appendLine("App: SMRITI $name ($code)")
            appendLine("Phone: ${Build.MANUFACTURER} ${Build.MODEL} (${Build.DEVICE})")
            appendLine("Android: ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})")
        }
    }

    private fun build(ctx: Context, thread: Thread, error: Throwable): String {
        val trace = StringWriter().also { error.printStackTrace(PrintWriter(it)) }.toString()
        return buildString {
            appendLine("SMRITI crash report")
            appendLine("Time: ${ZonedDateTime.now().format(DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss xxx"))}")
            append(deviceInfo(ctx))
            appendLine("Screen: $screen")
            appendLine("Thread: ${thread.name}")
            appendLine()
            append(trace)
        }.take(MAX_FILE)
    }

    /** An error inside a Flutter screen (the app carries on): kept for the next "Send feedback". */
    fun note(ctx: Context, text: String) {
        runCatching { lastFile(ctx).writeText(("SMRITI screen error\n" + deviceInfo(ctx) + "Screen: $screen\n\n" + text).take(MAX_FILE)) }
    }

    fun hasPending(ctx: Context): Boolean = pendingFile(ctx).exists()

    fun dismissPending(ctx: Context) { runCatching { pendingFile(ctx).delete() } }

    /** Today › Send: email the waiting report, then clear it. */
    fun sendPending(ctx: Context) {
        val report = runCatching { pendingFile(ctx).readText() }.getOrNull() ?: return
        val first = report.lineSequence().firstOrNull { it.contains("Exception") || it.contains("Error") }?.take(80) ?: "crash"
        email(ctx, "SMRITI crash report · $first",
            "Please send this as it is. It helps fix the problem.\n\n" + report.take(MAX_MAIL))
        dismissPending(ctx)
    }

    /** Settings › Send feedback: an email with the phone details, and the last crash if there was one. */
    fun sendFeedback(ctx: Context) {
        val last = runCatching { lastFile(ctx).takeIf { it.exists() }?.readText() }.getOrNull()
        val body = buildString {
            appendLine("Write your feedback here:")
            appendLine()
            appendLine()
            appendLine("—")
            append(deviceInfo(ctx))
            if (last != null) {
                appendLine()
                appendLine("Last crash on this phone:")
                append(last.take(MAX_MAIL / 2))
            }
        }
        email(ctx, "SMRITI feedback", body)
    }

    /** Settings › Reminder check › Email it. */
    fun sendReminderReport(ctx: Context, report: String) {
        email(ctx, "SMRITI reminder check", deviceInfo(ctx) + "\n" + report.takeLast(MAX_MAIL))
    }

    private fun email(ctx: Context, subject: String, body: String) {
        // ACTION_SEND with a mailto selector: only email apps are offered, and they fill in every field.
        val send = Intent(Intent.ACTION_SEND).apply {
            putExtra(Intent.EXTRA_EMAIL, arrayOf(EMAIL))
            putExtra(Intent.EXTRA_SUBJECT, subject)
            putExtra(Intent.EXTRA_TEXT, body)
            selector = Intent(Intent.ACTION_SENDTO, Uri.parse("mailto:"))
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        try {
            ctx.startActivity(send)
        } catch (_: ActivityNotFoundException) {
            // No email app: copy the report so it can be pasted into any message.
            runCatching {
                (ctx.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager)
                    .setPrimaryClip(ClipData.newPlainText("SMRITI report", "To: $EMAIL\n$subject\n\n$body"))
            }
            Toast.makeText(ctx, app.smriti.i18n.tr("No email app found. The report is copied; paste it in a message to $EMAIL"), Toast.LENGTH_LONG).show()
        }
    }
}
