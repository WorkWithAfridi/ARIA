package com.workwithafridi.aria

import android.content.ComponentName
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.Typeface
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.service.dreams.DreamService
import android.text.TextUtils
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import androidx.media3.common.MediaMetadata
import androidx.media3.common.Player
import androidx.media3.session.MediaController
import androidx.media3.session.SessionToken
import com.google.common.util.concurrent.ListenableFuture
import com.google.common.util.concurrent.MoreExecutors
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import kotlin.random.Random

/**
 * ARIA's screensaver (docs/TV.md T7): the song playing now, large and dim, on
 * black. It reads the Media3 session, so it needs no Flutter engine and works
 * from either APK. With nothing playing it shows the wordmark. The content
 * drifts a little every minute so a TV panel never holds one image.
 */
class AriaDreamService : DreamService() {
    private val main = Handler(Looper.getMainLooper())
    private var loader: ExecutorService? = null
    private var future: ListenableFuture<MediaController>? = null
    private var controller: MediaController? = null
    private var artworkUri: Uri? = null

    private lateinit var content: LinearLayout
    private lateinit var art: ImageView
    private lateinit var title: TextView
    private lateinit var artist: TextView

    private val listener = object : Player.Listener {
        override fun onMediaMetadataChanged(mediaMetadata: MediaMetadata) = show(mediaMetadata)
        override fun onIsPlayingChanged(isPlaying: Boolean) {
            controller?.let { show(it.mediaMetadata) }
        }
    }

    private val drift = object : Runnable {
        override fun run() {
            val range = dp(24f)
            content.animate()
                .translationX(Random.nextFloat() * range * 2 - range)
                .translationY(Random.nextFloat() * range * 2 - range)
                .setDuration(4_000)
                .start()
            main.postDelayed(this, DRIFT_MS)
        }
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        isInteractive = false
        isFullscreen = true
        isScreenBright = false
        setContentView(layout())
    }

    override fun onDreamingStarted() {
        super.onDreamingStarted()
        loader = Executors.newSingleThreadExecutor()
        val token = SessionToken(this, ComponentName(this, AriaPlaybackService::class.java))
        val pending = MediaController.Builder(this, token).buildAsync()
        future = pending
        pending.addListener({
            val ready = runCatching { pending.get() }.getOrNull() ?: return@addListener
            if (future !== pending) {
                ready.release()
                return@addListener
            }
            controller = ready
            ready.addListener(listener)
            show(ready.mediaMetadata)
        }, MoreExecutors.directExecutor())
        main.postDelayed(drift, DRIFT_MS)
    }

    override fun onDreamingStopped() {
        main.removeCallbacks(drift)
        controller?.removeListener(listener)
        controller?.release()
        controller = null
        future?.let { MediaController.releaseFuture(it) }
        future = null
        loader?.shutdownNow()
        loader = null
        super.onDreamingStopped()
    }

    private fun show(metadata: MediaMetadata) {
        val playing = controller?.let { it.isPlaying || it.playbackState == Player.STATE_READY } == true
        val name = metadata.title?.toString().orEmpty()
        if (!playing || name.isBlank()) {
            art.visibility = View.GONE
            title.text = "ARIA"
            title.typeface = Typeface.create(Typeface.SANS_SERIF, Typeface.BOLD)
            artist.text = ""
            artworkUri = null
            return
        }
        title.text = name
        artist.text = metadata.artist?.toString().orEmpty()
        val uri = metadata.artworkUri
        if (uri == null) {
            art.visibility = View.GONE
            artworkUri = null
            return
        }
        if (uri == artworkUri) return
        artworkUri = uri
        val size = dp(320f).toInt()
        loader?.execute {
            val bitmap = runCatching { load(uri, size) }.getOrNull()
            main.post {
                if (artworkUri != uri) return@post
                art.setImageBitmap(bitmap)
                art.visibility = if (bitmap == null) View.GONE else View.VISIBLE
            }
        }
    }

    /** Decodes [uri] (https, file or content) at about [size] pixels. */
    private fun load(uri: Uri, size: Int): Bitmap? {
        val bytes = when (uri.scheme) {
            "http", "https" -> {
                val connection = URL(uri.toString()).openConnection() as HttpURLConnection
                connection.connectTimeout = 10_000
                connection.readTimeout = 10_000
                try {
                    connection.inputStream.use { it.readBytes() }
                } finally {
                    connection.disconnect()
                }
            }
            else -> contentResolver.openInputStream(uri)?.use { it.readBytes() } ?: return null
        }
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        var sample = 1
        while (bounds.outWidth / (sample * 2) >= size && bounds.outHeight / (sample * 2) >= size) {
            sample *= 2
        }
        return BitmapFactory.decodeByteArray(
            bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = sample })
    }

    private fun dp(value: Float) =
        TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, value, resources.displayMetrics)

    private fun layout(): View {
        art = ImageView(this).apply {
            scaleType = ImageView.ScaleType.CENTER_CROP
            clipToOutline = true
            visibility = View.GONE
            alpha = .85f
        }
        title = TextView(this).apply {
            setTextColor(Color.rgb(0xF5, 0xF5, 0xF5))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 40f)
            typeface = Typeface.create(Typeface.SANS_SERIF, Typeface.BOLD)
            maxLines = 2
            ellipsize = TextUtils.TruncateAt.END
            alpha = .85f
        }
        artist = TextView(this).apply {
            setTextColor(Color.rgb(0xA3, 0xA3, 0xA3))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 24f)
            maxLines = 1
            ellipsize = TextUtils.TruncateAt.END
            alpha = .85f
        }
        val text = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            addView(title)
            addView(artist)
        }
        val artSize = dp(320f).toInt()
        content = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            addView(art, LinearLayout.LayoutParams(artSize, artSize).apply {
                marginEnd = dp(48f).toInt()
            })
            addView(text, LinearLayout.LayoutParams(dp(420f).toInt(), LinearLayout.LayoutParams.WRAP_CONTENT))
        }
        return FrameLayout(this).apply {
            setBackgroundColor(Color.BLACK)
            addView(content, FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.WRAP_CONTENT,
                FrameLayout.LayoutParams.WRAP_CONTENT,
                Gravity.CENTER))
        }
    }

    companion object {
        private const val DRIFT_MS = 60_000L
    }
}
