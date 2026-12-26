package com.workwithafridi.aria

import android.Manifest
import android.app.Activity
import android.content.ContentUris
import android.content.pm.PackageManager
import android.database.Cursor
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.util.Size
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

/**
 * The music files already on the device (docs/AUDIO_HIFI.md H4a). Channel
 * `aria/library`:
 * - `status`: `granted` or `denied`.
 * - `request`: shows the system prompt; true when access was given.
 * - `scan`: one MediaStore query on a background thread; a list of rows.
 * - `artwork`: `{albumId: trackUri}` in, `{albumId: file URI}` out. Each
 *   album's cover is saved once as a 512 px JPEG in the cache; albums with
 *   no art are left out.
 * - `read`: `{uri, offset, count}` in, `{length, bytes}` out: part of a file,
 *   for the Dart tag reader (ReplayGain, bit depth before Android 14).
 *
 * Read-only. Nothing leaves the device.
 */
internal class AriaLocalLibrary(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, CHANNEL)
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var pending: MethodChannel.Result? = null

    init {
        channel.setMethodCallHandler(this)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        pending?.success(false)
        pending = null
        worker.shutdownNow()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "status" -> result.success(if (granted()) "granted" else "denied")
            "request" -> request(result)
            "scan" -> scan(result)
            "read" -> read(
                call.argument<String>("uri").orEmpty(),
                call.argument<Number>("offset")?.toLong() ?: 0L,
                call.argument<Number>("count")?.toInt() ?: 0,
                result,
            )
            "artwork" -> artwork(call.argument<Map<String, String>>("albums").orEmpty(), result)
            else -> result.notImplemented()
        }
    }

    private val permission: String
        get() = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Manifest.permission.READ_MEDIA_AUDIO
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }

    private fun granted(): Boolean =
        activity.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    private fun request(result: MethodChannel.Result) {
        if (granted()) return result.success(true)
        if (pending != null) return result.error("busy", "A permission request is already open", null)
        pending = result
        activity.requestPermissions(arrayOf(permission), REQUEST_CODE)
    }

    /** Returns true when the result was one of ours. */
    fun onRequestPermissionsResult(requestCode: Int, grantResults: IntArray): Boolean {
        if (requestCode != REQUEST_CODE) return false
        val result = pending ?: return true
        pending = null
        result.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
        return true
    }

    private fun scan(result: MethodChannel.Result) {
        if (!granted()) return result.error("denied", "No access to audio files", null)
        try {
            worker.execute {
                val rows = try {
                    query()
                } catch (error: Exception) {
                    main.post { result.error("scan", error.javaClass.simpleName, null) }
                    return@execute
                }
                main.post { result.success(rows) }
            }
        } catch (error: Exception) {
            result.error("scan", "Scanner closed", null)
        }
    }

    private fun read(uri: String, offset: Long, count: Int, result: MethodChannel.Result) {
        if (!granted() || !uri.startsWith("content://media/")) {
            return result.error("denied", "Not a readable audio file", null)
        }
        try {
            worker.execute {
                val reply = runCatching {
                    activity.contentResolver.openFileDescriptor(Uri.parse(uri), "r")!!.use { fd ->
                        java.io.FileInputStream(fd.fileDescriptor).channel.use { channel ->
                            val length = fd.statSize
                            val wanted = count.coerceIn(0, MAX_READ)
                            val buffer = java.nio.ByteBuffer.allocate(wanted)
                            if (offset in 0 until length) {
                                channel.position(offset)
                                while (buffer.hasRemaining() && channel.read(buffer) > 0) Unit
                            }
                            mapOf("length" to length, "bytes" to buffer.array().copyOf(buffer.position()))
                        }
                    }
                }
                main.post {
                    reply.fold(
                        { result.success(it) },
                        { result.error("read", it.javaClass.simpleName, null) },
                    )
                }
            }
        } catch (error: Exception) {
            result.error("read", "Scanner closed", null)
        }
    }

    /** Albums already found to have no art, this process. */
    private val noArt = HashSet<String>()

    private fun artwork(albums: Map<String, String>, result: MethodChannel.Result) {
        if (!granted()) return result.success(emptyMap<String, String>())
        try {
            worker.execute {
                val dir = File(activity.cacheDir, "local_art").apply { mkdirs() }
                val out = HashMap<String, String>()
                for ((albumId, trackUri) in albums) {
                    if (albumId.isBlank() || albumId in noArt) continue
                    val file = File(dir, "${albumId.filter(Char::isLetterOrDigit)}.jpg")
                    if (!file.exists() && !saveCover(albumId, trackUri, file)) {
                        noArt.add(albumId)
                        continue
                    }
                    out[albumId] = Uri.fromFile(file).toString()
                }
                main.post { result.success(out) }
            }
        } catch (error: Exception) {
            result.error("artwork", "Scanner closed", null)
        }
    }

    /** The album's cover, else the track's embedded picture, as a JPEG. */
    private fun saveCover(albumId: String, trackUri: String, file: File): Boolean {
        val bitmap = runCatching { cover(albumId, trackUri) }.getOrNull() ?: return false
        return runCatching {
            val temp = File(file.path + ".part")
            temp.outputStream().use { bitmap.compress(Bitmap.CompressFormat.JPEG, 90, it) }
            temp.renameTo(file)
        }.getOrDefault(false)
    }

    private fun cover(albumId: String, trackUri: String): Bitmap? {
        val resolver = activity.contentResolver
        val size = Size(ART_PX, ART_PX)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val album = albumId.toLongOrNull()?.let {
                ContentUris.withAppendedId(MediaStore.Audio.Albums.EXTERNAL_CONTENT_URI, it)
            }
            album?.let { runCatching { resolver.loadThumbnail(it, size, null) }.getOrNull() }
                ?.let { return it }
            return runCatching { resolver.loadThumbnail(Uri.parse(trackUri), size, null) }.getOrNull()
        }
        // Before Android 10 the album art table holds the cover.
        val legacy = Uri.parse("content://media/external/audio/albumart/$albumId")
        val bytes = resolver.openInputStream(legacy)?.use { it.readBytes() } ?: return null
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        var sample = 1
        while (bounds.outWidth / (sample * 2) >= ART_PX && bounds.outHeight / (sample * 2) >= ART_PX) sample *= 2
        return BitmapFactory.decodeByteArray(bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = sample })
    }

    private fun query(): List<Map<String, Any?>> {
        val optional = buildList {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) add(MediaStore.Audio.Media.BITRATE)
            // Android 14 added the format columns to MediaStore.
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                add(COLUMN_BITS_PER_SAMPLE)
                add(COLUMN_SAMPLE_RATE)
            }
        }
        // Some vendors leave columns out; retry with the required ones only.
        return try {
            read(BASE_COLUMNS + optional)
        } catch (_: IllegalArgumentException) {
            read(BASE_COLUMNS)
        }
    }

    private fun read(columns: List<String>): List<Map<String, Any?>> {
        val collection = MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
        val rows = ArrayList<Map<String, Any?>>()
        activity.contentResolver.query(
            collection,
            columns.toTypedArray(),
            "${MediaStore.Audio.Media.IS_MUSIC} != 0",
            null,
            "${MediaStore.Audio.Media.DATE_ADDED} DESC",
        )?.use { cursor ->
            val id = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media._ID)
            while (cursor.moveToNext()) {
                val mediaId = cursor.getLong(id)
                rows.add(
                    mapOf(
                        "id" to mediaId.toString(),
                        "uri" to ContentUris.withAppendedId(collection, mediaId).toString(),
                        "name" to cursor.text(MediaStore.Audio.Media.DISPLAY_NAME),
                        "title" to cursor.text(MediaStore.Audio.Media.TITLE),
                        "artist" to cursor.text(MediaStore.Audio.Media.ARTIST),
                        "album" to cursor.text(MediaStore.Audio.Media.ALBUM),
                        "albumId" to cursor.number(MediaStore.Audio.Media.ALBUM_ID)?.toString(),
                        // Disc × 1000 + track, as MediaStore stores it.
                        "track" to cursor.number(MediaStore.Audio.Media.TRACK),
                        "durationMs" to cursor.number(MediaStore.Audio.Media.DURATION),
                        "mime" to cursor.text(MediaStore.Audio.Media.MIME_TYPE),
                        "size" to cursor.number(MediaStore.Audio.Media.SIZE),
                        "bitrate" to cursor.number(MediaStore.Audio.Media.BITRATE),
                        "sampleRate" to cursor.number(COLUMN_SAMPLE_RATE),
                        "bitDepth" to cursor.number(COLUMN_BITS_PER_SAMPLE),
                    ),
                )
            }
        }
        return rows
    }

    private fun Cursor.text(column: String): String? {
        val index = getColumnIndex(column)
        return if (index < 0 || isNull(index)) null else getString(index)
    }

    private fun Cursor.number(column: String): Long? {
        val index = getColumnIndex(column)
        return if (index < 0 || isNull(index)) null else getLong(index)
    }

    private companion object {
        const val CHANNEL = "aria/library"
        const val REQUEST_CODE = 7311
        const val ART_PX = 512
        const val MAX_READ = 16 shl 20

        // MediaStore.Audio.AudioColumns.BITS_PER_SAMPLE and SAMPLERATE (API 34).
        const val COLUMN_BITS_PER_SAMPLE = "bits_per_sample"
        const val COLUMN_SAMPLE_RATE = "samplerate"

        val BASE_COLUMNS = listOf(
            MediaStore.Audio.Media._ID,
            MediaStore.Audio.Media.DISPLAY_NAME,
            MediaStore.Audio.Media.TITLE,
            MediaStore.Audio.Media.ARTIST,
            MediaStore.Audio.Media.ALBUM,
            MediaStore.Audio.Media.ALBUM_ID,
            MediaStore.Audio.Media.TRACK,
            MediaStore.Audio.Media.DURATION,
            MediaStore.Audio.Media.MIME_TYPE,
            MediaStore.Audio.Media.SIZE,
        )
    }
}
