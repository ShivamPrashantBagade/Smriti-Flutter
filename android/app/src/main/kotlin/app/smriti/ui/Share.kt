package app.smriti.ui

import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import androidx.core.content.FileProvider
import androidx.core.graphics.drawable.toBitmap
import java.io.ByteArrayOutputStream
import java.io.File

/** Share & inspire: hands the finished picture and message to WhatsApp, Instagram or the phone's share sheet. */
object Share {
    private val WHATSAPP = listOf("com.whatsapp", "com.whatsapp.w4b")
    private val INSTAGRAM = listOf("com.instagram.android")

    /** The launcher icons (PNG) of WhatsApp and Instagram, when they are on the phone. */
    fun apps(ctx: Context): Map<String, ByteArray?> {
        fun icon(pkgs: List<String>): ByteArray? = pkgs.firstNotNullOfOrNull { p ->
            runCatching {
                ByteArrayOutputStream().also { ctx.packageManager.getApplicationIcon(p).toBitmap(144, 144).compress(Bitmap.CompressFormat.PNG, 100, it) }.toByteArray()
            }.getOrNull()
        }
        return mapOf("whatsapp" to icon(WHATSAPP), "instagram" to icon(INSTAGRAM))
    }

    /** Returns false when the asked app is not installed (the share sheet opens instead). */
    fun send(ctx: Context, png: ByteArray, text: String, target: String, title: String): Boolean {
        val dir = File(ctx.cacheDir, "share").apply { mkdirs() }
        dir.listFiles()?.forEach { it.delete() }
        val f = File(dir, "smriti-purusharth-${System.currentTimeMillis() / 1000}.jpg")
        f.outputStream().use { BitmapFactory.decodeByteArray(png, 0, png.size).compress(Bitmap.CompressFormat.JPEG, 95, it) }
        val uri = FileProvider.getUriForFile(ctx, ctx.packageName + ".share", f)
        fun intent() = Intent(Intent.ACTION_SEND).apply {
            type = "image/jpeg"
            putExtra(Intent.EXTRA_STREAM, uri)
            putExtra(Intent.EXTRA_TEXT, text)
            clipData = ClipData.newRawUri("SMRITI", uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        val pkgs = when (target) { "whatsapp", "status" -> WHATSAPP; "instagram" -> INSTAGRAM; else -> emptyList() }
        for (p in pkgs) {
            try {
                ctx.startActivity(intent().setPackage(p).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return true
            } catch (_: ActivityNotFoundException) {
            } catch (_: SecurityException) {
            }
        }
        runCatching { ctx.startActivity(Intent.createChooser(intent(), title).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
        return pkgs.isEmpty()
    }
}
