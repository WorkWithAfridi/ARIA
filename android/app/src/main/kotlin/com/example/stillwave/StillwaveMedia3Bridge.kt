package com.example.stillwave

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Flutter control/event adapter for the Android service-owned Media3 player. */
internal class StillwaveMedia3Bridge(
    private val context: Context,
    engine: FlutterEngine,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private val methods = MethodChannel(engine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
    private val events = EventChannel(engine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
    private var eventSink: EventChannel.EventSink? = null
    private var receiverRegistered = false

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            eventSink?.success(
                mapOf(
                    "status" to intent.getStringExtra(StillwavePlaybackService.EXTRA_STATUS),
                    "position" to intent.getLongExtra(StillwavePlaybackService.EXTRA_POSITION, 0L),
                    "duration" to intent.getLongExtra(StillwavePlaybackService.EXTRA_DURATION, 0L),
                    "generation" to intent.getLongExtra(StillwavePlaybackService.EXTRA_GENERATION, 0L),
                    "errorCode" to intent.getIntExtra(StillwavePlaybackService.EXTRA_ERROR_CODE, 0),
                    "httpStatus" to intent.getIntExtra(StillwavePlaybackService.EXTRA_HTTP_STATUS, 0).takeIf { it > 0 },
                ),
            )
        }
    }

    init {
        methods.setMethodCallHandler(this)
        events.setStreamHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val action = when (call.method) {
            "play" -> StillwavePlaybackService.ACTION_PLAY
            "pause" -> StillwavePlaybackService.ACTION_PAUSE
            "resume" -> StillwavePlaybackService.ACTION_RESUME
            "seek" -> StillwavePlaybackService.ACTION_SEEK
            "stop" -> StillwavePlaybackService.ACTION_STOP
            else -> {
                result.notImplemented()
                return
            }
        }
        val intent = Intent(context, StillwavePlaybackService::class.java).setAction(action)
        when (call.method) {
            "play" -> {
                val arguments = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
                intent.putExtra(StillwavePlaybackService.EXTRA_URL, arguments["url"] as? String)
                intent.putExtra(StillwavePlaybackService.EXTRA_TITLE, arguments["title"] as? String)
                intent.putExtra(StillwavePlaybackService.EXTRA_ARTIST, arguments["artist"] as? String)
                intent.putExtra(StillwavePlaybackService.EXTRA_ALBUM, arguments["album"] as? String)
                intent.putExtra(StillwavePlaybackService.EXTRA_ARTWORK, arguments["artwork"] as? String)
                intent.putExtra(StillwavePlaybackService.EXTRA_VIDEO_ID, arguments["videoId"] as? String)
                intent.putExtra(StillwavePlaybackService.EXTRA_POSITION, (arguments["position"] as? Number)?.toLong() ?: 0L)
                intent.putExtra(StillwavePlaybackService.EXTRA_GENERATION, (arguments["generation"] as? Number)?.toLong() ?: 0L)
                val headers = arguments["headers"] as? Map<*, *> ?: emptyMap<Any, Any>()
                intent.putStringArrayListExtra(StillwavePlaybackService.EXTRA_HEADER_KEYS, ArrayList(headers.keys.filterIsInstance<String>()))
                intent.putStringArrayListExtra(StillwavePlaybackService.EXTRA_HEADER_VALUES, ArrayList(headers.values.filterIsInstance<String>()))
                ContextCompat.startForegroundService(context, intent)
            }
            "seek" -> {
                val position = (call.arguments as? Number)?.toLong() ?: 0L
                intent.putExtra(StillwavePlaybackService.EXTRA_POSITION, position)
                context.startService(intent)
            }
            else -> context.startService(intent)
        }
        result.success(null)
    }

    override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
        eventSink = sink
        if (!receiverRegistered) {
            ContextCompat.registerReceiver(
                context,
                receiver,
                IntentFilter(StillwavePlaybackService.ACTION_STATE),
                ContextCompat.RECEIVER_NOT_EXPORTED,
            )
            receiverRegistered = true
        }
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
        if (receiverRegistered) {
            context.unregisterReceiver(receiver)
            receiverRegistered = false
        }
    }

    fun close() {
        onCancel(null)
        methods.setMethodCallHandler(null)
        events.setStreamHandler(null)
    }

    private companion object {
        const val METHOD_CHANNEL = "stillwave/media3"
        const val EVENT_CHANNEL = "stillwave/media3/events"
    }
}
