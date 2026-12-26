package com.workwithafridi.aria

import android.Manifest
import android.app.Activity
import android.content.ContentUris
import android.content.pm.PackageManager
import android.database.Cursor
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * The music files already on the device (docs/AUDIO_HIFI.md H4a). Channel
 * `aria/library`:
 * - `status`: `granted` or `denied`.
 * - `request`: shows the system prompt; true when access was given.
 * - `scan`: one MediaStore query on a background thread; a list of rows.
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
            MediaStore.Audio.Media.DURATION,
            MediaStore.Audio.Media.MIME_TYPE,
            MediaStore.Audio.Media.SIZE,
        )
    }
}
