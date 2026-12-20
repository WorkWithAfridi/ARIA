package com.workwithafridi.stillwave.widgets

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.util.Log
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.launch

/**
 * Redraws every placed widget from [WidgetStore], straight through
 * AppWidgetManager. There is no WorkManager or composition in the path, so a
 * play/pause flips at once even while the process is in the background. Widgets
 * never poll; bursts of requests collapse into one redraw.
 */
internal object WidgetUpdater {
    private const val TAG = "StillwaveWidgets"
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val requests = Channel<Context>(Channel.CONFLATED)

    init {
        scope.launch {
            for (context in requests) runCatching { redraw(context) }.onFailure { Log.w(TAG, "redraw failed", it) }
        }
    }

    /** Publishes the picker previews once per app update; safe to call on every start. */
    fun publishPreviews(context: Context) {
        val app = context.applicationContext
        scope.launch { WidgetPreviews.publish(app) }
    }

    fun refresh(context: Context) {
        requests.trySend(context.applicationContext)
    }

    private suspend fun redraw(context: Context) {
        val manager = AppWidgetManager.getInstance(context)
        val nowPlaying = manager.getAppWidgetIds(ComponentName(context, NowPlayingWidgetReceiver::class.java))
        val start = manager.getAppWidgetIds(ComponentName(context, StartWidgetReceiver::class.java))
        if (nowPlaying.isEmpty() && start.isEmpty()) return
        val state = WidgetStore.read(context)
        // Pass one uses only art already on disk so the controls respond immediately.
        // Pass two downloads what is missing and draws again.
        var missing = false
        for (pass in 0..1) {
            val network = pass == 1
            if (network && !missing) break
            for (id in nowPlaying) {
                val (width, height) = WidgetRenderer.sizeDp(context, manager, id)
                val views = WidgetRenderer.nowPlaying(context, width, height, WidgetStore.config(context, id), state, network) { missing = true }
                manager.updateAppWidget(id, views)
            }
            for (id in start) {
                val (width, height) = WidgetRenderer.sizeDp(context, manager, id)
                val views = WidgetRenderer.start(context, width, height, WidgetStore.config(context, id), state, network) { missing = true }
                manager.updateAppWidget(id, views)
            }
        }
    }
}
