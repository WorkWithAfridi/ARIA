package com.workwithafridi.stillwave.widgets

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.res.Configuration
import android.graphics.Bitmap
import android.view.View
import android.widget.RemoteViews
import androidx.core.graphics.ColorUtils
import com.workwithafridi.stillwave.R
import kotlin.math.min

/**
 * Builds the RemoteViews for both widgets. Layouts are chosen from the size the
 * launcher reports, in dp and never in cells, because launchers disagree on how
 * many dp a cell is.
 */
internal object WidgetRenderer {
    private enum class NowPlayingSize { Pill, Strip, Square, Card, Tall }

    private fun classify(widthDp: Int, heightDp: Int) = when {
        widthDp >= 180 && heightDp >= 170 -> NowPlayingSize.Tall
        widthDp >= 180 && heightDp >= 96 -> NowPlayingSize.Card
        widthDp >= 180 -> NowPlayingSize.Strip
        widthDp >= 96 && heightDp >= 96 -> NowPlayingSize.Square
        else -> NowPlayingSize.Pill
    }

    /** The widget's size in dp as the launcher reports it for the current orientation. */
    fun sizeDp(context: Context, manager: AppWidgetManager, id: Int): Pair<Int, Int> {
        val options = manager.getAppWidgetOptions(id)
        val landscape = context.resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE
        val width = options.getInt(if (landscape) AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH else AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0)
        val height = options.getInt(if (landscape) AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT else AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 0)
        // Some launchers report nothing before the first layout; assume the default 4x2.
        return (if (width > 0) width else 250) to (if (height > 0) height else 110)
    }

    private fun px(context: Context, dp: Float) = dp * context.resources.displayMetrics.density

    /** Artwork at [targetDp], drawn from disk first and the network only on a second pass. */
    private suspend fun art(
        context: Context,
        url: String?,
        sourcePx: Int,
        targetDp: Float,
        radiusDp: Float,
        network: Boolean,
        onMissing: () -> Unit,
    ): Bitmap? {
        if (url.isNullOrBlank()) return null
        val bitmap = WidgetArtworkCache.cached(context, url, sourcePx)
            ?: if (network) WidgetArtworkCache.load(context, url, sourcePx) else null
        if (bitmap == null) {
            if (!network) onMissing()
            return null
        }
        val target = px(context, targetDp).toInt().coerceAtLeast(1)
        val scaled = if (bitmap.width == target) bitmap else Bitmap.createScaledBitmap(bitmap, target, target, true)
        return WidgetArtworkCache.rounded(scaled, px(context, radiusDp))
    }

    private fun setArt(views: RemoteViews, id: Int, bitmap: Bitmap?) {
        if (bitmap != null) views.setImageViewBitmap(id, bitmap) else views.setImageViewResource(id, R.drawable.widget_art_placeholder)
    }

    /**
     * The artwork colour for the play button and the liked heart, nudged toward the
     * text colour until it stands out from the widget surface. A dark cover on a dark
     * widget would otherwise vanish. Returns the colour and the icon colour on top of it.
     */
    private fun accent(context: Context, seedColor: Int?): Pair<Int, Int> {
        if (seedColor == null) return context.getColor(R.color.widget_accent) to context.getColor(R.color.widget_on_accent)
        val surface = context.getColor(R.color.widget_surface)
        val toward = context.getColor(R.color.widget_on_surface)
        var color = seedColor or 0xFF000000.toInt()
        var step = 0
        while (ColorUtils.calculateContrast(color, surface) < 3.0 && step < 10) {
            step++
            color = ColorUtils.blendARGB(seedColor or 0xFF000000.toInt(), toward, step / 10f)
        }
        val on = if (ColorUtils.calculateLuminance(color) > 0.45) 0xFF000000.toInt() else 0xFFFFFFFF.toInt()
        return color to on
    }

    private fun tint(views: RemoteViews, id: Int, color: Int) = views.setInt(id, "setColorFilter", color)

    private fun formatTime(ms: Long): String {
        val total = ms / 1000
        val hours = total / 3600
        val minutes = total % 3600 / 60
        val seconds = total % 60
        // Matches the Chronometer, which always pads minutes to two digits.
        return if (hours > 0) "%d:%02d:%02d".format(hours, minutes, seconds) else "%02d:%02d".format(minutes, seconds)
    }

    suspend fun nowPlaying(
        context: Context,
        width: Int,
        height: Int,
        config: WidgetConfig,
        state: WidgetState,
        network: Boolean,
        onMissing: () -> Unit,
    ): RemoteViews {
        val size = classify(width, height)
        val layout = when (size) {
            NowPlayingSize.Pill -> R.layout.widget_np_pill
            NowPlayingSize.Strip -> R.layout.widget_np_strip
            NowPlayingSize.Square -> R.layout.widget_np_square
            NowPlayingSize.Card, NowPlayingSize.Tall -> R.layout.widget_np_card
        }
        val views = RemoteViews(context.packageName, layout)
        val now = state.nowPlaying
        val onSurface = context.getColor(R.color.widget_on_surface)
        val variant = context.getColor(R.color.widget_variant)
        val open = WidgetIntents.open(context, "player")
        views.setOnClickPendingIntent(R.id.widget_root, open)

        if (now == null) {
            views.setTextViewText(R.id.widget_title, "Pick something to play")
            views.setTextViewText(R.id.widget_artist, "Open Stillwave")
            setArt(views, R.id.widget_art, null)
            for (hidden in intArrayOf(R.id.widget_prev, R.id.widget_next, R.id.widget_like, R.id.widget_play, R.id.widget_time)) {
                views.setViewVisibility(hidden, View.GONE)
            }
            return views
        }

        val (accent, onAccent) = accent(context, state.seedColor.takeIf { config.artworkColor })
        val artDp = when (size) {
            NowPlayingSize.Pill, NowPlayingSize.Strip -> 40f
            NowPlayingSize.Square -> min(width, height).toFloat().coerceAtLeast(96f)
            NowPlayingSize.Card, NowPlayingSize.Tall -> 86f
        }
        val radius = when (size) {
            NowPlayingSize.Pill, NowPlayingSize.Strip -> 8f
            NowPlayingSize.Square -> 20f
            else -> 12f
        }
        setArt(views, R.id.widget_art, art(context, now.song.artworkUrl, if (artDp > 100f) 256 else 128, artDp, radius, network, onMissing))
        views.setTextViewText(R.id.widget_title, now.song.title)
        // A two-line title pushes the controls out of a short card.
        if (size == NowPlayingSize.Card && height < 140) views.setInt(R.id.widget_title, "setMaxLines", 1)
        views.setTextViewText(R.id.widget_artist, if (!now.playable && state.offline) "Unavailable offline" else now.song.artist)
        views.setOnClickPendingIntent(R.id.widget_art, open)
        views.setOnClickPendingIntent(R.id.widget_open, open)

        views.setImageViewResource(R.id.widget_play_icon, if (state.playing) R.drawable.ic_widget_pause else R.drawable.ic_widget_play)
        views.setContentDescription(R.id.widget_play, if (state.playing) "Pause" else "Play")
        tint(views, R.id.widget_play_bg, accent)
        tint(views, R.id.widget_play_icon, onAccent)
        views.setOnClickPendingIntent(R.id.widget_play, WidgetIntents.toggle(context))

        views.setOnClickPendingIntent(R.id.widget_prev, WidgetIntents.command(context, "previous"))
        views.setOnClickPendingIntent(R.id.widget_next, WidgetIntents.command(context, "next"))
        tint(views, R.id.widget_prev, onSurface)
        tint(views, R.id.widget_next, onSurface)

        if (size == NowPlayingSize.Card || size == NowPlayingSize.Tall) {
            views.setImageViewResource(R.id.widget_like, if (now.liked) R.drawable.ic_widget_heart_fill else R.drawable.ic_widget_heart)
            views.setContentDescription(R.id.widget_like, if (now.liked) "Remove from liked songs" else "Like")
            tint(views, R.id.widget_like, if (now.liked) accent else variant)
            views.setOnClickPendingIntent(R.id.widget_like, WidgetIntents.command(context, "like", now.song.id, liked = !now.liked))
            elapsed(views, state, now)
        }
        if (size == NowPlayingSize.Tall) queue(context, views, state, height, network, onMissing)
        return views
    }

    /** Elapsed / duration. While playing the system ticks the chronometer, so nothing redraws per second. */
    private fun elapsed(views: RemoteViews, state: WidgetState, now: WidgetNowPlaying) {
        if (now.durationMs <= 0L) {
            views.setViewVisibility(R.id.widget_time, View.INVISIBLE)
            return
        }
        views.setViewVisibility(R.id.widget_time, View.VISIBLE)
        views.setTextViewText(R.id.widget_duration, " / ${formatTime(now.durationMs)}")
        if (state.playing) {
            views.setViewVisibility(R.id.widget_elapsed_static, View.GONE)
            views.setViewVisibility(R.id.widget_elapsed, View.VISIBLE)
            views.setChronometer(R.id.widget_elapsed, state.chronometerBase, null, true)
        } else {
            // A stopped chronometer drifts while the widget sits unrendered, so paused shows plain text.
            val position = (android.os.SystemClock.elapsedRealtime() - state.chronometerBase).coerceAtLeast(0L)
            views.setViewVisibility(R.id.widget_elapsed, View.GONE)
            views.setViewVisibility(R.id.widget_elapsed_static, View.VISIBLE)
            views.setTextViewText(R.id.widget_elapsed_static, formatTime(position))
        }
    }

    private suspend fun queue(context: Context, views: RemoteViews, state: WidgetState, heightDp: Int, network: Boolean, onMissing: () -> Unit) {
        val rows = ((heightDp - 118) / 44).coerceIn(1, 4).coerceAtMost(state.upNext.size)
        if (rows == 0) return
        views.setViewVisibility(R.id.widget_queue, View.VISIBLE)
        val ids = arrayOf(
            intArrayOf(R.id.widget_q0, R.id.widget_q0_art, R.id.widget_q0_title, R.id.widget_q0_artist),
            intArrayOf(R.id.widget_q1, R.id.widget_q1_art, R.id.widget_q1_title, R.id.widget_q1_artist),
            intArrayOf(R.id.widget_q2, R.id.widget_q2_art, R.id.widget_q2_title, R.id.widget_q2_artist),
            intArrayOf(R.id.widget_q3, R.id.widget_q3_art, R.id.widget_q3_title, R.id.widget_q3_artist),
        )
        for (index in 0 until rows) {
            val song = state.upNext[index]
            val (row, art, title, artist) = ids[index]
            views.setViewVisibility(row, View.VISIBLE)
            setArt(views, art, art(context, song.artworkUrl, 128, 36f, 6f, network, onMissing))
            views.setTextViewText(title, song.title)
            views.setTextViewText(artist, song.artist)
            views.setOnClickPendingIntent(row, WidgetIntents.command(context, "jump", song.id))
        }
    }

    suspend fun start(
        context: Context,
        width: Int,
        height: Int,
        config: WidgetConfig,
        state: WidgetState,
        network: Boolean,
        onMissing: () -> Unit,
    ): RemoteViews {
        val small = width < 180
        val columns = if (small) 2 else 4
        val rows = when {
            small -> if (height >= 170) 3 else 2
            height >= 250 -> 3
            height >= 170 -> 2
            else -> 1
        }
        val header = !small
        val labels = !small
        val views = RemoteViews(context.packageName, R.layout.widget_start)
        views.setOnClickPendingIntent(R.id.widget_root, WidgetIntents.open(context, "player"))
        if (!header) views.setViewVisibility(R.id.widget_header, View.GONE)
        val onSurface = context.getColor(R.color.widget_on_surface)
        tint(views, R.id.widget_search, onSurface)
        tint(views, R.id.widget_shuffle, onSurface)
        views.setOnClickPendingIntent(R.id.widget_search, WidgetIntents.open(context, "search"))
        views.setOnClickPendingIntent(R.id.widget_shuffle, WidgetIntents.command(context, "shuffleLiked"))
        views.setOnClickPendingIntent(R.id.widget_header_title, WidgetIntents.open(context, "player"))

        val list = config.source.takeIf { it == "liked" || it == "downloads" }
        val source = if (config.source == "home") state.picks else state.sources[config.source].orEmpty()
        val picks = source.take(columns * rows)
        if (picks.isEmpty()) {
            views.setViewVisibility(R.id.widget_grid, View.GONE)
            views.setViewVisibility(R.id.widget_empty, View.VISIBLE)
            views.setTextViewText(R.id.widget_empty, emptyText(context, config.source))
            return views
        }
        // Launchers report a little less than they draw, so tiles are sized from the
        // reported size and centred in their column rather than stretched to fill it.
        val labelDp = if (labels) 18f else 0f
        val rowDp = (height - 16 - (if (header) 40 else 0)) / rows.toFloat()
        val columnDp = (width - 16) / columns.toFloat() - 6f
        val artDp = min(columnDp, rowDp - labelDp - 4f).coerceAtLeast(32f)
        views.removeAllViews(R.id.widget_grid)
        for (row in 0 until rows) {
            val rowViews = RemoteViews(context.packageName, R.layout.widget_start_row)
            for (column in 0 until columns) {
                val pick = picks.getOrNull(row * columns + column)
                rowViews.addView(R.id.widget_row, tile(context, pick, list, artDp, labels, network, onMissing))
            }
            views.addView(R.id.widget_grid, rowViews)
        }
        return views
    }

    private fun emptyText(context: Context, source: String): String = when (source) {
        "liked" -> "Like a few songs and they show up here"
        "downloads" -> "Download songs to play them offline"
        "playlists" -> "Create a playlist in Stillwave"
        else -> context.getString(R.string.widget_start_empty)
    }

    private suspend fun tile(context: Context, pick: WidgetPick?, list: String?, artDp: Float, label: Boolean, network: Boolean, onMissing: () -> Unit): RemoteViews {
        val tile = RemoteViews(context.packageName, R.layout.widget_start_tile)
        if (pick == null) {
            tile.setViewVisibility(R.id.widget_tile_art, View.INVISIBLE)
            tile.setViewVisibility(R.id.widget_tile_label, View.GONE)
            return tile
        }
        setArt(tile, R.id.widget_tile_art, art(context, pick.artworkUrl, 128, artDp, 10f, network, onMissing))
        tile.setContentDescription(R.id.widget_tile, pick.title)
        if (label) tile.setTextViewText(R.id.widget_tile_label, pick.title) else tile.setViewVisibility(R.id.widget_tile_label, View.GONE)
        tile.setOnClickPendingIntent(
            R.id.widget_tile,
            when (pick.kind) {
                "resume" -> WidgetIntents.toggle(context, onlyPlay = true)
                "mix" -> WidgetIntents.command(context, "playMix")
                "collection" -> WidgetIntents.open(context, "collection:${pick.id}")
                "playlist" -> WidgetIntents.open(context, "playlist:${pick.id}")
                else -> WidgetIntents.command(context, "playSong", pick.id, list = list)
            },
        )
        return tile
    }
}
