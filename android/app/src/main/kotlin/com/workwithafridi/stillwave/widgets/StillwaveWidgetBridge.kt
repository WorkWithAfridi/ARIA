package com.workwithafridi.stillwave.widgets

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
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
            "placed" -> result.success(placed())
            "info" -> result.success(
                mapOf(
                    "supported" to AppWidgetManager.getInstance(context).isRequestPinAppWidgetSupported,
                    "manufacturer" to Build.MANUFACTURER.orEmpty().lowercase(),
                ),
            )
            "openPermissions" -> result.success(openPermissions())
            "configure" -> result.success(configure(call.arguments as? String))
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
        // The launcher fires this once the widget is really on the home screen,
        // so the app can say "Added" instead of guessing. Mutable: the system
        // adds the new widget id to it.
        val placedIntent = Intent(context, WidgetActionReceiver::class.java)
            .setAction("com.workwithafridi.stillwave.widget.PINNED.$widget")
            .putExtra(WidgetIntents.EXTRA_COMMAND, "pinned")
            .putExtra(WidgetIntents.EXTRA_ID, widget)
        val mutable = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
        val callback = PendingIntent.getBroadcast(
            context,
            placedIntent.action.hashCode(),
            placedIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or mutable,
        )
        return runCatching { manager.requestPinAppWidget(ComponentName(context, receiver), null, callback) }.getOrDefault(false)
    }

    /** How many of each widget are on the home screen now. */
    private fun placed(): Map<String, Int> {
        val manager = AppWidgetManager.getInstance(context)
        fun count(receiver: Class<*>) =
            runCatching { manager.getAppWidgetIds(ComponentName(context, receiver)).size }.getOrDefault(0)
        return mapOf(
            "nowPlaying" to count(NowPlayingWidgetReceiver::class.java),
            "start" to count(StartWidgetReceiver::class.java),
        )
    }

    /**
     * Some launchers (Xiaomi's among them) silently drop pin requests until the
     * app may add home screen shortcuts. Opens that permission page, or the
     * app's details where there is no such page.
     */
    private fun openPermissions(): Boolean {
        val miui = Intent("miui.intent.action.APP_PERM_EDITOR")
            .putExtra("extra_pkgname", context.packageName)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        val details = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${context.packageName}"))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        for (intent in listOf(miui, details)) {
            if (runCatching { context.startActivity(intent) }.isSuccess) return true
        }
        return false
    }

    /** Opens the settings of the first placed widget of [kind]. */
    private fun configure(kind: String?): Boolean {
        val receiver = when (kind) {
            "nowPlaying" -> NowPlayingWidgetReceiver::class.java
            "start" -> StartWidgetReceiver::class.java
            else -> return false
        }
        val manager = AppWidgetManager.getInstance(context)
        val id = runCatching { manager.getAppWidgetIds(ComponentName(context, receiver)) }
            .getOrNull()?.firstOrNull() ?: return false
        val intent = Intent(context, WidgetConfigActivity::class.java)
            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return runCatching { context.startActivity(intent) }.isSuccess
    }

    private companion object {
        const val CHANNEL = "stillwave/widgets"
    }
}
