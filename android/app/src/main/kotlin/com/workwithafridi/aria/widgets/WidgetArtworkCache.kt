package com.workwithafridi.aria.widgets

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.TimeUnit

/**
 * Downloads artwork for widgets at the size they draw it. RemoteViews are capped
 * by the system's bitmap budget, so full-size art must never reach them. Files
 * are cached on disk by URL and size; the oldest go first past [MAX_BYTES].
 */
internal object WidgetArtworkCache {
    private const val MAX_BYTES = 10L * 1024 * 1024
    private val client by lazy {
        OkHttpClient.Builder()
            .connectTimeout(8, TimeUnit.SECONDS)
            .readTimeout(8, TimeUnit.SECONDS)
            .build()
    }

    /** Like [load] but never touches the network: whatever is already on disk, else null. */
    suspend fun cached(context: Context, url: String?, sizePx: Int): Bitmap? {
        if (url.isNullOrBlank()) return null
        return withContext(Dispatchers.IO) {
            runCatching {
                val file = File(File(context.cacheDir, "widget_art"), "${hash(url)}_$sizePx")
                if (file.exists()) BitmapFactory.decodeFile(file.path) else null
            }.getOrNull()
        }
    }

    /** A square bitmap of about [sizePx], or null when the art is missing or unreachable. */
    suspend fun load(context: Context, url: String?, sizePx: Int): Bitmap? {
        if (url.isNullOrBlank()) return null
        return withContext(Dispatchers.IO) {
            runCatching {
                val dir = File(context.cacheDir, "widget_art").apply { mkdirs() }
                val file = File(dir, "${hash(url)}_$sizePx")
                if (!file.exists()) {
                    val bytes = download(url) ?: return@runCatching null
                    val scaled = decode(bytes, sizePx) ?: return@runCatching null
                    file.outputStream().use { scaled.compress(Bitmap.CompressFormat.JPEG, 88, it) }
                    trim(dir)
                    return@runCatching scaled
                }
                file.setLastModified(System.currentTimeMillis())
                BitmapFactory.decodeFile(file.path)
            }.getOrNull()
        }
    }

    /** [source] with rounded corners. RemoteViews cannot clip an ImageView, so the bitmap is clipped instead. */
    fun rounded(source: Bitmap, radiusPx: Float): Bitmap {
        val out = Bitmap.createBitmap(source.width, source.height, Bitmap.Config.ARGB_8888)
        val canvas = android.graphics.Canvas(out)
        val paint = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG)
        canvas.drawRoundRect(android.graphics.RectF(0f, 0f, source.width.toFloat(), source.height.toFloat()), radiusPx, radiusPx, paint)
        paint.xfermode = android.graphics.PorterDuffXfermode(android.graphics.PorterDuff.Mode.SRC_IN)
        canvas.drawBitmap(source, 0f, 0f, paint)
        return out
    }

    private fun download(url: String): ByteArray? {
        // Local files' covers are saved in the app cache (AriaLocalLibrary).
        if (url.startsWith("file://")) {
            val path = android.net.Uri.parse(url).path ?: return null
            return File(path).takeIf { it.isFile }?.readBytes()
        }
        if (!url.startsWith("http")) return null
        client.newCall(Request.Builder().url(url).build()).execute().use { response ->
            if (!response.isSuccessful) return null
            return response.body.bytes()
        }
    }

    /** Decodes with subsampling, then centre-crops to a square of [sizePx]. */
    private fun decode(bytes: ByteArray, sizePx: Int): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
        var sample = 1
        while (bounds.outWidth / (sample * 2) >= sizePx && bounds.outHeight / (sample * 2) >= sizePx) sample *= 2
        val decoded = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = sample })
            ?: return null
        val side = minOf(decoded.width, decoded.height)
        val square = Bitmap.createBitmap(decoded, (decoded.width - side) / 2, (decoded.height - side) / 2, side, side)
        if (square !== decoded) decoded.recycle()
        if (side <= sizePx) return square
        return Bitmap.createScaledBitmap(square, sizePx, sizePx, true).also { if (it !== square) square.recycle() }
    }

    private fun trim(dir: File) {
        val files = dir.listFiles() ?: return
        var total = files.sumOf { it.length() }
        for (file in files.sortedBy { it.lastModified() }) {
            if (total <= MAX_BYTES) break
            total -= file.length()
            file.delete()
        }
    }

    private fun hash(value: String): String =
        MessageDigest.getInstance("SHA-1").digest(value.toByteArray()).joinToString("") { "%02x".format(it) }
}
