package com.workwithafridi.stillwave.widgets

import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import androidx.core.content.ContextCompat
import com.workwithafridi.stillwave.StillwaveApplication
import com.workwithafridi.stillwave.StillwavePlaybackService
import io.flutter.plugin.common.MethodChannel

/**
 * Carries taps on a widget to the Flutter session, which owns the queue.
 *
 * With Flutter running, a command goes straight over the channel. Otherwise it
 * waits here while the engine boots, and Flutter collects it once restored.
 */
internal object WidgetCommands {
    private val main = Handler(Looper.getMainLooper())
    private val pending = ArrayList<Map<String, Any?>>()
    private var channel: MethodChannel? = null
    private var ready = false

    /** Commands that start sound, so the service must be in the foreground at once. */
    private val startsSound = setOf("resume", "next", "previous", "jump", "playSong", "playMix", "shuffleLiked")

    fun attach(channel: MethodChannel) {
        synchronized(this) {
            this.channel = channel
            ready = false
        }
    }

    /** Hands over everything queued while Flutter was starting and marks it ready. */
    fun takePending(): List<Map<String, Any?>> = synchronized(this) {
        ready = true
        pending.toList().also { pending.clear() }
    }

    /** Sends [command], booting the Flutter engine if the process was started just now. */
    fun send(context: Context, command: Map<String, Any?>) {
        val app = context.applicationContext
        main.post {
            if (command["type"] in startsSound && StillwavePlaybackService.current == null) {
                // Keeps the service legal to run while Flutter resolves the song.
                runCatching {
                    ContextCompat.startForegroundService(
                        app,
                        Intent(app, StillwavePlaybackService::class.java).setAction(StillwavePlaybackService.ACTION_PREPARE),
                    )
                }
            }
            // Touching the engine starts Dart, which registers the channel above.
            (app as StillwaveApplication).playbackEngine
            val target = synchronized(this) {
                if (ready) channel else { pending.add(command); null }
            }
            target?.invokeMethod("command", command)
        }
    }
}
