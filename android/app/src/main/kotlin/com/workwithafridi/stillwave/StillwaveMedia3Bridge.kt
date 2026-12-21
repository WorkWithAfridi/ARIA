package com.workwithafridi.stillwave

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioAttributes
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.core.content.ContextCompat
import kotlin.math.ln
import com.workwithafridi.stillwave.core.dsp.DspSpec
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
                    "command" to intent.getStringExtra(StillwavePlaybackService.EXTRA_COMMAND),
                    "status" to intent.getStringExtra(StillwavePlaybackService.EXTRA_STATUS),
                    "equalizerStatus" to intent.getStringExtra(StillwavePlaybackService.EXTRA_EQ_STATUS),
                    "position" to intent.getLongExtra(StillwavePlaybackService.EXTRA_POSITION, 0L),
                    "duration" to intent.getLongExtra(StillwavePlaybackService.EXTRA_DURATION, 0L),
                    "generation" to intent.getLongExtra(StillwavePlaybackService.EXTRA_GENERATION, 0L),
                    "errorCode" to intent.getIntExtra(StillwavePlaybackService.EXTRA_ERROR_CODE, 0),
                    "transitioned" to intent.getBooleanExtra(StillwavePlaybackService.EXTRA_TRANSITIONED, false),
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
        if (call.method == "transport") {
            val raw = call.arguments as? Map<*, *>
            StillwavePlaybackService.current?.configureTransport(raw?.get("canNext") == true, raw?.get("canPrevious") == true)
            result.success(null)
            return
        }
        if (call.method == "enqueue") {
            StillwavePlaybackService.current?.enqueueNext(call.arguments as? Map<*, *> ?: emptyMap<Any, Any>())
            result.success(null)
            return
        }
        if (call.method == "clearNext") {
            StillwavePlaybackService.current?.clearNext()
            result.success(null)
            return
        }
        if (call.method == "spectrum") {
            // Polled by the EQ screen (about 30 times a second) while visible.
            val processor = StillwavePlaybackService.current?.dspProcessor
            if (processor == null) {
                result.success(null)
            } else {
                processor.spectrum.active = true
                result.success(processor.spectrum.spectrum(processor.sampleRate.toDouble(), 64).map { it.toDouble() })
            }
            return
        }
        if (call.method == "spectrumStop") {
            StillwavePlaybackService.current?.dspProcessor?.spectrum?.active = false
            result.success(null)
            return
        }
        if (call.method == "networkMetered") {
            val connectivity = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? android.net.ConnectivityManager
            result.success(connectivity?.isActiveNetworkMetered ?: false)
            return
        }
        if (call.method == "equalizer") {
            val settings = Intent()
            putEqualizer(settings, call.arguments as? Map<*, *>)
            result.success(StillwavePlaybackService.current?.configureEqualizer(settings) ?: "idle")
            return
        }
        val action = when (call.method) {
            "play" -> StillwavePlaybackService.ACTION_PLAY
            "transition" -> StillwavePlaybackService.ACTION_TRANSITION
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
                putEqualizer(intent, arguments["equalizer"] as? Map<*, *>)
                intent.putExtra(StillwavePlaybackService.EXTRA_CAN_NEXT, arguments["canNext"] == true)
                intent.putExtra(StillwavePlaybackService.EXTRA_CAN_PREVIOUS, arguments["canPrevious"] == true)
                intent.putExtra(StillwavePlaybackService.EXTRA_URL, arguments["url"] as? String)
                intent.putExtra(StillwavePlaybackService.EXTRA_TITLE, arguments["title"] as? String)
                intent.putExtra(StillwavePlaybackService.EXTRA_ARTIST, arguments["artist"] as? String)
                intent.putExtra(StillwavePlaybackService.EXTRA_ALBUM, arguments["album"] as? String)
                intent.putExtra(StillwavePlaybackService.EXTRA_ARTWORK, arguments["artwork"] as? String)
                intent.putExtra(StillwavePlaybackService.EXTRA_VIDEO_ID, arguments["videoId"] as? String)
                intent.putExtra(StillwavePlaybackService.EXTRA_LOUDNESS, (arguments["loudnessDb"] as? Number)?.toDouble() ?: Double.NaN)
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
                if (StillwavePlaybackService.current != null) context.startService(intent)
            }
            else -> if (StillwavePlaybackService.current != null) context.startService(intent)
        }
        result.success(null)
    }

    private fun putEqualizer(intent: Intent, raw: Map<*, *>?) {
        val values = (raw?.get("bands") as? List<*>)?.map { (it as? Number)?.toDouble()?.takeIf(Double::isFinite) ?: 0.0 }
        val count = StillwavePlaybackService.BAND_COUNT
        val bands = when (values?.size) {
            count -> DoubleArray(count) { values[it] }
            5 -> expandLegacyBands(values)
            else -> DoubleArray(count)
        }.map { it.coerceIn(-12.0, 12.0) }.toDoubleArray()
        intent.putExtra(StillwavePlaybackService.EXTRA_EQ_ENABLED, raw?.get("enabled") as? Boolean ?: true)
        intent.putExtra(StillwavePlaybackService.EXTRA_EQ_BANDS, bands)
        intent.putExtra(StillwavePlaybackService.EXTRA_EQ_PREAMP,
            (raw?.get("preampDb") as? Number)?.toDouble()?.takeIf { it.isFinite() }
                ?.coerceIn(-12.0, StillwavePlaybackService.MAX_PREAMP_DB) ?: 0.0)
        intent.putExtra(StillwavePlaybackService.EXTRA_EQ_HEADROOM, raw?.get("autoHeadroom") as? Boolean ?: true)
        intent.putExtra(StillwavePlaybackService.EXTRA_NORMALIZE, raw?.get("normalize") as? Boolean ?: true)
        intent.putExtra(StillwavePlaybackService.EXTRA_MONO, raw?.get("mono") as? Boolean ?: false)
        // Stillwave's own DSP (Feature.dspEngine): the full filter list,
        // stereo and the preamp after Dart's automatic headroom.
        val spec = DspSpec.fromMap(raw, 0.0)
        intent.putExtra(StillwavePlaybackService.EXTRA_DSP, raw?.get("dsp") as? Boolean ?: false)
        intent.putExtra(StillwavePlaybackService.EXTRA_DSP_FILTERS, DoubleArray(spec.filters.size * 4) { i ->
            val f = spec.filters[i / 4]
            when (i % 4) { 0 -> f.type.ordinal.toDouble(); 1 -> f.hz; 2 -> f.gainDb; else -> f.q }
        })
        intent.putExtra(StillwavePlaybackService.EXTRA_DSP_STEREO, doubleArrayOf(spec.balance, spec.width, spec.crossfeed))
        intent.putExtra(StillwavePlaybackService.EXTRA_DSP_PREAMP,
            (raw?.get("effectivePreampDb") as? Number)?.toDouble()?.takeIf { it.isFinite() } ?: 0.0)
    }

    /** Five bands at 60 Hz to 16 kHz spread over the ten fixed bands. */
    private fun expandLegacyBands(five: List<Double>): DoubleArray {
        val legacy = doubleArrayOf(60.0, 230.0, 1000.0, 4000.0, 16000.0)
        val centers = doubleArrayOf(31.0, 62.0, 125.0, 250.0, 500.0, 1000.0, 2000.0, 4000.0, 8000.0, 16000.0)
        return DoubleArray(centers.size) { band ->
            val hz = centers[band]
            when {
                hz <= legacy.first() -> five.first()
                hz >= legacy.last() -> five.last()
                else -> {
                    val upper = legacy.indexOfFirst { hz <= it }
                    val t = ln(hz / legacy[upper - 1]) / ln(legacy[upper] / legacy[upper - 1])
                    five[upper - 1] + (five[upper] - five[upper - 1]) * t
                }
            }
        }
    }

    // The active output, for per-output EQ presets. Reported whenever devices change.
    private val audioManager = context.getSystemService(AudioManager::class.java)
    private var lastOutput: Pair<String, String>? = null
    private val deviceCallback = object : AudioDeviceCallback() {
        override fun onAudioDevicesAdded(addedDevices: Array<out AudioDeviceInfo>) = publishOutput()
        override fun onAudioDevicesRemoved(removedDevices: Array<out AudioDeviceInfo>) = publishOutput()
    }

    private fun outputKind(type: Int): String? = when (type) {
        AudioDeviceInfo.TYPE_BLUETOOTH_A2DP, AudioDeviceInfo.TYPE_BLE_HEADSET,
        AudioDeviceInfo.TYPE_BLE_SPEAKER, AudioDeviceInfo.TYPE_BLE_BROADCAST -> "bluetooth"
        AudioDeviceInfo.TYPE_USB_HEADSET, AudioDeviceInfo.TYPE_USB_DEVICE,
        AudioDeviceInfo.TYPE_USB_ACCESSORY -> "usb"
        AudioDeviceInfo.TYPE_WIRED_HEADSET, AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
        AudioDeviceInfo.TYPE_LINE_ANALOG, AudioDeviceInfo.TYPE_LINE_DIGITAL -> "wired"
        AudioDeviceInfo.TYPE_BUILTIN_SPEAKER, AudioDeviceInfo.TYPE_BUILTIN_EARPIECE -> "speaker"
        AudioDeviceInfo.TYPE_HDMI, AudioDeviceInfo.TYPE_HDMI_ARC -> "other"
        else -> null
    }

    private fun currentOutput(): Pair<String, String> {
        val manager = audioManager ?: return "speaker" to ""
        val routed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            manager.getAudioDevicesForAttributes(
                AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).build(),
            ).firstOrNull()?.let { info ->
                manager.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
                    .firstOrNull { it.type == info.type && it.address == info.address }
                    ?: manager.getDevices(AudioManager.GET_DEVICES_OUTPUTS).firstOrNull { it.type == info.type }
            }
        } else {
            null
        }
        val outputs = manager.getDevices(AudioManager.GET_DEVICES_OUTPUTS).toList()
        val device = routed?.takeIf { outputKind(it.type) != null }
            ?: listOf("bluetooth", "usb", "wired").firstNotNullOfOrNull { kind ->
                outputs.firstOrNull { outputKind(it.type) == kind }
            }
            ?: return "speaker" to ""
        val kind = outputKind(device.type) ?: "other"
        val name = if (kind == "speaker" || kind == "wired") "" else device.productName?.toString().orEmpty()
        return kind to name
    }

    private fun publishOutput(force: Boolean = false) {
        val output = runCatching { currentOutput() }.getOrNull() ?: return
        if (!force && output == lastOutput) return
        lastOutput = output
        eventSink?.success(mapOf("output" to output.first, "outputName" to output.second))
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
            StillwavePlaybackService.current?.publishState()
            audioManager?.registerAudioDeviceCallback(deviceCallback, Handler(Looper.getMainLooper()))
            publishOutput(force = true)
        }
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
        if (receiverRegistered) {
            context.unregisterReceiver(receiver)
            receiverRegistered = false
            audioManager?.unregisterAudioDeviceCallback(deviceCallback)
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
