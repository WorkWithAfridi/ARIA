package com.workwithafridi.stillwave

import android.content.Context
import android.net.Uri
import android.os.Handler
import android.os.Looper
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import com.workwithafridi.stillwave.sabr.StillwaveSabrDataSourceFactory
import com.workwithafridi.stillwave.sabr.StillwaveSabrResources
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Explore's clip player. It is separate from the playback service: no media
 * session, no notification and no background playback, so the main queue and its
 * controls are never touched.
 *
 * A small pool of players (the card on screen, the next one and the previous
 * one) is kept prepared and parked at each clip's start, so a swipe starts sound
 * at once instead of waiting for a fresh load.
 */
class StillwavePreviewPlayer(private val context: Context, engine: FlutterEngine) :
    MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private class Slot(
        val id: String,
        val player: ExoPlayer,
        var startMs: Long,
        val sabrId: String?,
    ) {
        var ready = false
    }

    private val main = Handler(Looper.getMainLooper())
    private val slots = LinkedHashMap<String, Slot>()
    private var current: Slot? = null
    private var clipMs = 30_000L
    private var loop = false
    private var fadeStartedAt = 0L
    private var sink: EventChannel.EventSink? = null

    init {
        MethodChannel(engine.dartExecutor.binaryMessenger, "stillwave/preview").setMethodCallHandler(this)
        EventChannel(engine.dartExecutor.binaryMessenger, "stillwave/preview/events").setStreamHandler(this)
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        sink = events
    }

    override fun onCancel(arguments: Any?) {
        sink = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "load" -> load(call)
                "play" -> play(call)
                "pause" -> {
                    current?.player?.playWhenReady = false
                    current?.let { emit(it, "paused") }
                }
                "resume" -> current?.let { slot ->
                    fadeStartedAt = System.currentTimeMillis()
                    slot.player.volume = 0f
                    slot.player.playWhenReady = true
                    tick()
                }
                "release" -> {
                    val keep = (call.argument<List<*>>("keep") ?: emptyList<Any>()).filterIsInstance<String>().toSet()
                    slots.keys.filter { it !in keep }.forEach(::releaseSlot)
                }
                "stop" -> slots.keys.toList().forEach(::releaseSlot)
                else -> {
                    result.notImplemented()
                    return
                }
            }
            result.success(null)
        } catch (error: Exception) {
            result.error("preview_failed", error.message, null)
        }
    }

    private fun load(call: MethodCall) {
        val id = call.argument<String>("id") ?: return
        val url = call.argument<String>("url") ?: return
        val startMs = (call.argument<Number>("startMs"))?.toLong() ?: 0L
        slots[id]?.let { slot ->
            if (slot !== current && slot.startMs != startMs) {
                slot.startMs = startMs
                slot.player.seekTo(startMs)
            }
            return
        }
        // At most three prepared players: drop the oldest that is not on screen.
        while (slots.size >= MAX_SLOTS) {
            val oldest = slots.keys.firstOrNull { it != current?.id } ?: break
            releaseSlot(oldest)
        }
        @Suppress("UNCHECKED_CAST")
        val headers = (call.argument<Map<String, Any?>>("headers") ?: emptyMap())
            .mapNotNull { (key, value) -> (value as? String)?.let { key to it } }
            .toMap()
        val uri = Uri.parse(url)
        val sabrId = if (uri.scheme == "stillwave-sabr") uri.host else null
        val dataSourceFactory = if (sabrId != null) StillwaveSabrDataSourceFactory()
        else DefaultDataSource.Factory(context, DefaultHttpDataSource.Factory().setDefaultRequestProperties(headers))
        val source = ProgressiveMediaSource.Factory(dataSourceFactory)
            .createMediaSource(MediaItem.Builder().setMediaId(id).setUri(uri).build())
        val player = ExoPlayer.Builder(context).build()
        player.setAudioAttributes(
            AudioAttributes.Builder().setUsage(C.USAGE_MEDIA).setContentType(C.AUDIO_CONTENT_TYPE_MUSIC).build(),
            true,
        )
        player.setHandleAudioBecomingNoisy(true)
        player.volume = 0f
        player.playWhenReady = false
        val slot = Slot(id, player, startMs, sabrId)
        player.addListener(object : Player.Listener {
            override fun onPlaybackStateChanged(state: Int) {
                when (state) {
                    Player.STATE_READY -> if (!slot.ready) {
                        slot.ready = true
                        emit(slot, "ready")
                    }
                    Player.STATE_ENDED -> if (slot === current) emit(slot, "ended")
                }
            }

            override fun onIsPlayingChanged(isPlaying: Boolean) {
                if (slot !== current) return
                emit(slot, if (isPlaying) "playing" else "paused")
                if (isPlaying) tick()
            }

            override fun onPlayerError(error: PlaybackException) {
                emit(slot, "error", error.errorCodeName)
            }
        })
        player.setMediaSource(source, startMs)
        player.prepare()
        slots[id] = slot
    }

    private fun play(call: MethodCall) {
        val id = call.argument<String>("id") ?: return
        val slot = slots[id] ?: return
        clipMs = (call.argument<Number>("clipMs"))?.toLong()?.coerceAtLeast(5_000L) ?: clipMs
        loop = call.argument<Boolean>("loop") == true
        call.argument<Number>("startMs")?.toLong()?.let { slot.startMs = it }
        for (other in slots.values) if (other !== slot) {
            other.player.playWhenReady = false
            // Park the others back at their clip start for an instant replay.
            other.player.seekTo(other.startMs)
        }
        current = slot
        if (kotlin.math.abs(slot.player.currentPosition - slot.startMs) > 400) slot.player.seekTo(slot.startMs)
        fadeStartedAt = System.currentTimeMillis()
        slot.player.volume = 0f
        slot.player.playWhenReady = true
        tick()
    }

    /** Fades, clip end and position events, every 100 ms while a clip plays. */
    private fun tick() {
        main.removeCallbacks(ticker)
        main.post(ticker)
    }

    private val ticker = object : Runnable {
        override fun run() {
            val slot = current ?: return
            val player = slot.player
            if (!player.playWhenReady) return
            val position = player.currentPosition
            slot.sabrId?.let { StillwaveSabrResources.get(it)?.stream?.updatePlaybackPosition(position) }
            val elapsed = position - slot.startMs
            val fadeIn = ((System.currentTimeMillis() - fadeStartedAt) / FADE_IN_MS.toFloat()).coerceIn(0f, 1f)
            val fadeOut = if (loop) 1f else ((clipMs - elapsed) / FADE_OUT_MS.toFloat()).coerceIn(0f, 1f)
            player.volume = minOf(fadeIn, fadeOut)
            if (elapsed >= clipMs) {
                if (loop) {
                    fadeStartedAt = System.currentTimeMillis()
                    player.seekTo(slot.startMs)
                } else {
                    player.playWhenReady = false
                    emit(slot, "ended")
                    return
                }
            }
            emit(slot, "position")
            main.postDelayed(this, TICK_MS)
        }
    }

    private fun emit(slot: Slot, state: String, error: String? = null) {
        val player = slot.player
        val duration = player.duration.takeIf { it != C.TIME_UNSET } ?: 0L
        sink?.success(
            mapOf(
                "id" to slot.id,
                "state" to state,
                "positionMs" to player.currentPosition,
                "durationMs" to duration,
                "error" to error,
            ),
        )
    }

    private fun releaseSlot(id: String) {
        val slot = slots.remove(id) ?: return
        if (slot === current) {
            current = null
            main.removeCallbacks(ticker)
        }
        slot.player.release()
        StillwaveSabrResources.release(slot.sabrId)
    }

    private companion object {
        const val MAX_SLOTS = 3
        const val TICK_MS = 100L
        const val FADE_IN_MS = 350L
        const val FADE_OUT_MS = 900L
    }
}
