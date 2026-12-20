package com.example.stillwave.widgets

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Flutter side of the widgets: receives snapshots, returns taps that arrived while it was away. */
internal class StillwaveWidgetBridge(
    private val context: Context,
    engine: FlutterEngine,
) : MethodChannel.MethodCallHandler {
    private val methods = MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)

    init {
        WidgetCommands.attach(methods)
        methods.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "update" -> {
                val json = call.arguments as? String
                if (json != null && WidgetStore.applySnapshot(context, json)) WidgetUpdater.refresh(context)
                result.success(null)
            }
            "takePending" -> result.success(WidgetCommands.takePending())
            "pin" -> result.success(pin(call.arguments as? String))
            else -> result.notImplemented()
        }
    }

    /** Asks the launcher to pin a widget. Returns false when it cannot. */
    private fun pin(widget: String?): Boolean {
        val receiver = when (widget) {
            "nowPlaying" -> NowPlayingWidgetReceiver::class.java
            "start" -> StartWidgetReceiver::class.java
            else -> return false
        }
        val manager = AppWidgetManager.getInstance(context)
        if (!manager.isRequestPinAppWidgetSupported) return false
        return runCatching { manager.requestPinAppWidget(ComponentName(context, receiver), null, null) }.getOrDefault(false)
    }

    private companion object {
        const val CHANNEL = "stillwave/widgets"
    }
}
