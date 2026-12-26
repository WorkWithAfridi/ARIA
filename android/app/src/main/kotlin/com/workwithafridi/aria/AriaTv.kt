package com.workwithafridi.aria

import android.app.Activity
import android.app.ActivityManager
import android.app.UiModeManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.speech.RecognizerIntent
import android.view.WindowManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.lang.ref.WeakReference

/**
 * The `aria/tv` channel (docs/TV.md §5.8), in every Android build.
 * - `deviceSignals` tells Flutter whether this device is a TV before the first
 *   frame, so the TV form factor and its features are settled once.
 * - `voiceSearch` asks the system speech recognizer for a search query (the
 *   remote's mic), and answers null when there is none or it was cancelled.
 * - `keepScreenOn` holds the screen on while the ambient player shows.
 *
 * The channel lives on the shared engine, which can start without an activity
 * (the playback service); [MainActivity] attaches itself for the last two.
 */
class AriaTv(context: Context, messenger: BinaryMessenger) {
    private val appContext = context.applicationContext
    private val channel = MethodChannel(messenger, "aria/tv")
    private var activity: WeakReference<Activity>? = null
    private var pendingVoice: MethodChannel.Result? = null

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "deviceSignals" -> result.success(deviceSignals(appContext))
                "voiceSearch" -> voiceSearch(result)
                "keepScreenOn" -> {
                    keepScreenOn(call.arguments == true)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    fun attach(activity: Activity) {
        this.activity = WeakReference(activity)
    }

    fun detach(activity: Activity) {
        if (this.activity?.get() !== activity) return
        this.activity = null
        pendingVoice?.success(null)
        pendingVoice = null
    }

    private fun voiceSearch(result: MethodChannel.Result) {
        val host = activity?.get()
        if (host == null || pendingVoice != null) {
            result.success(null)
            return
        }
        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_WEB_SEARCH)
            .putExtra(RecognizerIntent.EXTRA_PROMPT, "Search music")
            .putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
        try {
            pendingVoice = result
            @Suppress("DEPRECATION")
            host.startActivityForResult(intent, VOICE_REQUEST)
        } catch (_: ActivityNotFoundException) {
            // No recognizer on this device: the search field still works.
            pendingVoice = null
            result.success(null)
        }
    }

    /** True when [requestCode] was the voice search, so the activity stops looking. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != VOICE_REQUEST) return false
        val result = pendingVoice ?: return true
        pendingVoice = null
        val text = if (resultCode == Activity.RESULT_OK) {
            data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)?.firstOrNull()
        } else {
            null
        }
        result.success(text?.takeIf { it.isNotBlank() })
        return true
    }

    private fun keepScreenOn(on: Boolean) {
        val host = activity?.get() ?: return
        host.runOnUiThread {
            if (on) {
                host.window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            } else {
                host.window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            }
        }
    }

    fun dispose() = channel.setMethodCallHandler(null)

    companion object {
        private const val VOICE_REQUEST = 0x7a71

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
