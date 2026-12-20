package com.workwithafridi.stillwave

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Runtime permissions asked for during onboarding. Channel
 * `stillwave/permissions`. Only notifications (Android 13+), which download
 * progress needs; media playback notifications are exempt.
 */
internal class StillwavePermissions(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, CHANNEL)
    private var pending: MethodChannel.Result? = null

    init {
        channel.setMethodCallHandler(this)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        pending?.success(false)
        pending = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "notificationStatus" -> result.success(status())
            "requestNotifications" -> request(result)
            else -> result.notImplemented()
        }
    }

    /** `granted`, `denied` or `notNeeded` (before Android 13). */
    private fun status(): String {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return "notNeeded"
        return if (activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        ) "granted" else "denied"
    }

    private fun request(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU || status() == "granted") {
            return result.success(true)
        }
        if (pending != null) return result.error("busy", "A permission request is already open", null)
        pending = result
        activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQUEST_CODE)
    }

    /** Returns true when the result was one of ours. */
    fun onRequestPermissionsResult(requestCode: Int, grantResults: IntArray): Boolean {
        if (requestCode != REQUEST_CODE) return false
        val result = pending ?: return true
        pending = null
        result.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
        return true
    }

    private companion object {
        const val CHANNEL = "stillwave/permissions"
        const val REQUEST_CODE = 7310
    }
}
