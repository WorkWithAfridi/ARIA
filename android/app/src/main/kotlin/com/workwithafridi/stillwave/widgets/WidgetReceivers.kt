package com.workwithafridi.stillwave.widgets

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.os.Bundle

/** Now playing. Everything is drawn by [WidgetRenderer]; the provider only asks for a redraw. */
class NowPlayingWidgetReceiver : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) = WidgetUpdater.refresh(context)
    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) =
        WidgetUpdater.refresh(context)
    override fun onDeleted(context: Context, ids: IntArray) = WidgetStore.deleteConfig(context, ids)
}

/** Start listening. */
class StartWidgetReceiver : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) = WidgetUpdater.refresh(context)
    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) =
        WidgetUpdater.refresh(context)
    override fun onDeleted(context: Context, ids: IntArray) = WidgetStore.deleteConfig(context, ids)
}
