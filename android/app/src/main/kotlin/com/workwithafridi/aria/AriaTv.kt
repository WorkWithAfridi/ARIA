package com.workwithafridi.aria

import android.app.ActivityManager
import android.app.UiModeManager
import android.content.Context
import android.content.pm.PackageManager
import android.content.res.Configuration
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * The `aria/tv` channel (docs/TV.md §5.8). `deviceSignals` tells Flutter
 * whether this device is a TV before the first frame, so the TV form factor
 * and its features are settled once.
 */
class AriaTv(context: Context, messenger: BinaryMessenger) {
    private val appContext = context.applicationContext
    private val channel = MethodChannel(messenger, "aria/tv")

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "deviceSignals" -> result.success(deviceSignals(appContext))
                else -> result.notImplemented()
            }
        }
    }

    fun dispose() = channel.setMethodCallHandler(null)

    companion object {
        fun deviceSignals(context: Context): Map<String, Boolean> {
            val packages = context.packageManager
            val uiMode = context.getSystemService(Context.UI_MODE_SERVICE) as? UiModeManager
            val activities = context.getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
            return mapOf(
                "televisionMode" to
                    (uiMode?.currentModeType == Configuration.UI_MODE_TYPE_TELEVISION),
                "leanback" to packages.hasSystemFeature(PackageManager.FEATURE_LEANBACK),
                "touchscreen" to packages.hasSystemFeature(PackageManager.FEATURE_TOUCHSCREEN),
                "lowRam" to (activities?.isLowRamDevice == true),
            )
        }
    }
}
