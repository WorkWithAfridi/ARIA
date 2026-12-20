package com.workwithafridi.stillwave.widgets

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProviderInfo
import android.content.ComponentName
import android.content.Context
import android.os.Build
import android.util.Log

/**
 * Android 15+ shows a generated preview in the widget picker. This draws the real
 * layouts with sample content, once per app update, so the picker matches what the
 * widget will look like. Older versions use the static previewLayout in the XML.
 */
internal object WidgetPreviews {
    private const val TAG = "StillwaveWidgets"

    private val sampleSongs = listOf(
        WidgetSong("1", "Midnight drive", "Neon Harbor", null),
        WidgetSong("2", "Slow tide", "Aria Vale", null),
        WidgetSong("3", "Paper lanterns", "Kiro", null),
        WidgetSong("4", "Golden hour", "The Quiet Hours", null),
    )

    private val sample = WidgetState(
        nowPlaying = WidgetNowPlaying(sampleSongs[0], liked = true, durationMs = 214_000L, playable = true),
        upNext = sampleSongs.drop(1),
        picks = sampleSongs.mapIndexed { index, song ->
            WidgetPick(if (index == 0) "resume" else "song", song.id, song.title, song.artist, null)
        } + listOf(
            WidgetPick("mix", "mix", "Your mix", "Made for you", null),
            WidgetPick("song", "5", "Echoes", "Mira", null),
            WidgetPick("song", "6", "Soft static", "Lowlight", null),
            WidgetPick("song", "7", "Harbor lights", "Neon Harbor", null),
        ),
        sources = emptyMap(),
        offline = false,
        seedColor = null,
        playing = true,
        chronometerBase = android.os.SystemClock.elapsedRealtime() - 74_000L,
    )

    suspend fun publish(context: Context) {
        if (Build.VERSION.SDK_INT < 35) return
        runCatching {
            val prefs = context.getSharedPreferences("stillwave_widget_previews", Context.MODE_PRIVATE)
            val stamp = context.packageManager.getPackageInfo(context.packageName, 0).lastUpdateTime
            if (prefs.getLong("stamp", 0L) == stamp) return
            val manager = AppWidgetManager.getInstance(context)
            val config = WidgetConfig()
            val nowPlaying = WidgetRenderer.nowPlaying(context, 250, 110, config, sample, false) {}
            val start = WidgetRenderer.start(context, 250, 180, config, sample, false) {}
            val ok = manager.setWidgetPreview(
                ComponentName(context, NowPlayingWidgetReceiver::class.java),
                AppWidgetProviderInfo.WIDGET_CATEGORY_HOME_SCREEN,
                nowPlaying,
            ) && manager.setWidgetPreview(
                ComponentName(context, StartWidgetReceiver::class.java),
                AppWidgetProviderInfo.WIDGET_CATEGORY_HOME_SCREEN,
                start,
            )
            if (ok) prefs.edit().putLong("stamp", stamp).apply()
        }.onFailure { Log.w(TAG, "preview failed", it) }
    }
}

