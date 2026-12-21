package com.workwithafridi.stillwave

import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.ClipData
import android.net.Uri
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import androidx.media3.datasource.DataSourceInputStream
import androidx.media3.datasource.DataSpec
import com.workwithafridi.stillwave.sabr.StillwaveSabrDataSourceFactory
import com.workwithafridi.stillwave.sabr.StillwaveSabrResources
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.*
import okhttp3.OkHttpClient
import okhttp3.Request
import java.io.File
import com.arthenica.ffmpegkit.FFmpegKit
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.TimeUnit

/** Writes complete, public audio files; failed or cancelled transfers never publish a row. */
class StillwaveDownloads(private val context: Context, engine: FlutterEngine) {
    private val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "stillwave/downloads")
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val client = OkHttpClient.Builder().readTimeout(60, TimeUnit.SECONDS).build()
    private val calls = ConcurrentHashMap<String, okhttp3.Call>()
    private val inputs = ConcurrentHashMap<String, java.io.InputStream>()
    private val conversions = ConcurrentHashMap<String, Long>()
    private val cancelled = ConcurrentHashMap.newKeySet<String>()
    private val pending = context.getSharedPreferences("stillwave_pending_downloads", Context.MODE_PRIVATE)
    init {
        val abandoned = context.cacheDir.listFiles()?.filter {
            it.name.startsWith("stillwave-download-") || it.name.startsWith("stillwave-encoded-")
        }.orEmpty()
        scope.launch {
            abandoned.forEach { it.delete() }
            pending.all.values.filterIsInstance<String>().forEach { value ->
                runCatching { context.contentResolver.delete(Uri.parse(value), "${MediaStore.Audio.Media.IS_PENDING} = 1", null) }
            }
            pending.edit().clear().commit()
        }
        channel.setMethodCallHandler { call, result ->
            val id = call.argument<String>("id").orEmpty()
            when (call.method) {
                "share" -> {
                    val uri = Uri.parse(call.argument<String>("uri"))
                    val send = Intent(Intent.ACTION_SEND).apply {
                        type = context.contentResolver.getType(uri) ?: "audio/*"
                        putExtra(Intent.EXTRA_STREAM, uri)
                        clipData = ClipData.newRawUri("Audio", uri)
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    context.startActivity(Intent.createChooser(send, "Share audio file").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    result.success(null)
                }
                "cancel" -> { cancelled.add(id); calls.remove(id)?.cancel(); conversions[id]?.let { FFmpegKit.cancel(it) }; inputs.remove(id)?.let { runCatching { it.close() } }; result.success(null) }
                "size" -> scope.launch {
                    val uri = Uri.parse(call.argument<String>("uri"))
                    val value = runCatching {
                        context.contentResolver.openFileDescriptor(uri, "r")?.use { it.statSize } ?: 0L
                    }.getOrDefault(0L)
                    withContext(Dispatchers.Main) { result.success(value) }
                }
                "exists", "delete" -> scope.launch {
                    val uri = Uri.parse(call.argument<String>("uri"))
                    val value = runCatching {
                        if (call.method == "delete") context.contentResolver.delete(uri, null, null) > 0
                        else context.contentResolver.openFileDescriptor(uri, "r")?.use { it.statSize > 0 } ?: false
                    }.getOrDefault(false)
                    withContext(Dispatchers.Main) { result.success(value) }
                }
                "download" -> {
                    cancelled.remove(id)
                    try {
                        if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(Intent(context, StillwaveDownloadService::class.java))
                    } catch (error: Exception) {
                        result.error("download_failed", "Open the app to start this download.", null)
                        return@setMethodCallHandler
                    }
                    scope.launch {
                        var uri: Uri? = null
                        try {
                            check(Build.VERSION.SDK_INT >= 29) { "Public audio downloads require Android 10 or newer." }
                            val url = call.argument<String>("url").orEmpty()
                            require(url.startsWith("https://") || url.startsWith("stillwave-sabr://")) { "No downloadable audio source available." }
                            if (call.argument<Boolean>("wifiOnly") == true) {
                                val network = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
                                check(network.getNetworkCapabilities(network.activeNetwork)?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true) { "Connect to Wi-Fi to download, or turn off Wi-Fi downloads only in Settings." }
                            }
                            val sabrId = if (url.startsWith("stillwave-sabr://")) Uri.parse(url).host else null
                            var length = -1L
                            val input: java.io.InputStream = if (sabrId != null) {
                                length = StillwaveSabrResources.get(sabrId)?.bootstrap?.contentLengthBytes ?: -1L
                                DataSourceInputStream(StillwaveSabrDataSourceFactory().createDataSource(), DataSpec(Uri.parse(url)))
                            } else {
                                val request = Request.Builder().url(url)
                                call.argument<Map<String, String>>("headers")?.forEach { (k, v) -> request.header(k, v) }
                                val transfer = client.newCall(request.build())
                                calls[id] = transfer
                                val response = transfer.execute()
                                if (!response.isSuccessful) { response.close(); error("Download server returned ${response.code}.") }
                                val body = response.body ?: error("Empty audio response.")
                                val mime = body.contentType()?.toString().orEmpty()
                                if (mime.contains("text") || mime.contains("json")) { response.close(); error("Server did not return audio.") }
                                val range = response.header("Content-Range")
                                if (range != null) {
                                    val match = Regex("bytes (\\d+)-(\\d+)/(\\d+)").matchEntire(range)
                                    if (match == null || match.groupValues[1] != "0" || match.groupValues[2].toLong() + 1 != match.groupValues[3].toLong()) {
                                        response.close()
                                        error("Server returned only part of the audio. Try again.")
                                    }
                                }
                                length = body.contentLength()
                                body.byteStream()
                            }
                            inputs[id] = input
                            try {
                                val webm = call.argument<String>("container") == "webm"
                                val format = call.argument<String>("format") ?: "mp3"
                                val bitrate = call.argument<String>("mp3Bitrate") ?: "192k"
                                val extension = StillwaveMp3Encoder.extension(format, webm)
                                val values = ContentValues().apply {
                                    put(MediaStore.Audio.Media.DISPLAY_NAME, (call.argument<String>("artist") + " - " + call.argument<String>("title") + " [" + id + "]").replace(Regex("[\\\\/:*?\"<>|]"), "_").take(180) + "." + extension)
                                    put(MediaStore.Audio.Media.TITLE, call.argument<String>("title"))
                                    put(MediaStore.Audio.Media.ARTIST, call.argument<String>("artist"))
                                    put(MediaStore.Audio.Media.ALBUM, call.argument<String>("album"))
                                    put(MediaStore.Audio.Media.MIME_TYPE, StillwaveMp3Encoder.mimeType(format, webm))
                                    put(MediaStore.Audio.Media.RELATIVE_PATH, Environment.DIRECTORY_MUSIC + "/Stillwave")
                                    put(MediaStore.Audio.Media.IS_PENDING, 1)
                                    put(MediaStore.Audio.Media.IS_MUSIC, 1)
                                }
                                uri = context.contentResolver.insert(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, values) ?: error("Could not create audio file.")
                                pending.edit().putString(id, uri.toString()).commit()
                                var bytes = 0L
                                var lastUpdate = 0L
                                val staging = File.createTempFile("stillwave-download-", if (webm) ".webm" else ".m4a", context.cacheDir)
                                val encoded = File.createTempFile("stillwave-encoded-", ".$extension", context.cacheDir)
                                try {
                                    staging.outputStream().use { output ->
                                        input.use { input ->
                                            val buffer = ByteArray(64 * 1024)
                                            while (true) {
                                                check(!cancelled.contains(id)) { "Download cancelled." }
                                                val count = input.read(buffer)
                                                if (count < 0) break
                                                output.write(buffer, 0, count)
                                                bytes += count
                                                if (sabrId != null && length > 0) {
                                                    val resource = StillwaveSabrResources.get(sabrId)
                                                    resource?.stream?.updatePlaybackPosition((bytes.toDouble() / length * (resource.bootstrap.durationMs ?: 0L)).toLong())
                                                }
                                                if (System.currentTimeMillis() - lastUpdate > 250) {
                                                    lastUpdate = System.currentTimeMillis()
                                                    withContext(Dispatchers.Main) { channel.invokeMethod("progress", mapOf("id" to id, "progress" to if (length > 0) bytes.toDouble() / length * .85 else 0.0)) }
                                                }
                                            }
                                        }
                                    }
                                    check(bytes > 0 && (length <= 0 || bytes == length)) { "Incomplete audio file." }
                                    check(!cancelled.contains(id)) { "Download cancelled." }
                                    encodeMp3(staging, encoded, id, call.argument<String>("title").orEmpty(),
                                        call.argument<String>("artist").orEmpty(), call.argument<String>("album").orEmpty(),
                                        call.argument<Number>("duration")?.toLong() ?: 0L, format, webm, bitrate)
                                    check(!cancelled.contains(id)) { "Download cancelled." }
                                    context.contentResolver.openOutputStream(uri!!)?.use { output ->
                                        encoded.inputStream().use { it.copyTo(output) }
                                    } ?: error("Could not save the audio file.")
                                } finally { staging.delete(); encoded.delete() }
                                val metadata = android.media.MediaMetadataRetriever()
                                try {
                                    metadata.setDataSource(context, uri!!)
                                    check((metadata.extractMetadata(android.media.MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L) > 0) { "Downloaded audio could not be verified. Try again." }
                                } finally { metadata.release() }
                                context.contentResolver.update(uri!!, ContentValues().apply { put(MediaStore.Audio.Media.IS_PENDING, 0) }, null, null)
                            } finally { inputs.remove(id); input.close(); StillwaveSabrResources.release(sabrId) }
                            finish(id)
                            withContext(Dispatchers.Main) { result.success(uri.toString()) }
                        } catch (error: Exception) {
                            uri?.let { runCatching { context.contentResolver.delete(it, null, null) } }
                            finish(id)
                            withContext(Dispatchers.Main) { result.error("download_failed", error.message, null) }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
    private suspend fun encodeMp3(source: File, destination: File, id: String,
        title: String, artist: String, album: String, durationSeconds: Long,
        format: String, webm: Boolean, bitrate: String) {
        val stage = if (format == "original") "saving" else "converting"
        withContext(Dispatchers.Main) {
            channel.invokeMethod("progress", mapOf("id" to id, "progress" to .85, "stage" to stage))
        }
        try {
            StillwaveMp3Encoder.encode(source, destination, title, artist, album, format, webm, bitrate,
                isCancelled = { cancelled.contains(id) },
                onSession = { conversions[id] = it },
                onProgress = { time ->
                    val fraction = if (durationSeconds > 0) (time / (durationSeconds * 1000.0)).coerceIn(0.0, 1.0) else 0.0
                    scope.launch(Dispatchers.Main) { channel.invokeMethod("progress", mapOf(
                        "id" to id, "progress" to (.85 + fraction * .14), "stage" to stage)) }
                })
        } finally { conversions.remove(id) }
    }

    private fun finish(id: String) {
        calls.remove(id)
        cancelled.remove(id)
        pending.edit().remove(id).commit()
        context.stopService(Intent(context, StillwaveDownloadService::class.java))
    }

}
