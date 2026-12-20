package com.workwithafridi.stillwave

import android.app.Instrumentation
import android.app.Activity
import android.os.Bundle
import android.content.ContentValues
import android.provider.MediaStore
import android.media.MediaMetadataRetriever
import android.media.MediaExtractor
import android.media.MediaFormat
import com.arthenica.ffmpegkit.FFmpegKit
import com.arthenica.ffmpegkit.ReturnCode
import kotlinx.coroutines.runBlocking
import java.io.File

/** Device check: AAC and WebM/Opus inputs become tagged, decodable MP3 audio. */
class Mp3Instrumentation : Instrumentation() {
    override fun onCreate(arguments: Bundle?) { super.onCreate(arguments); start() }
    override fun onStart() {
        val result = Bundle()
        val directory = File(targetContext.cacheDir, "mp3-instrumentation").apply { mkdirs() }
        try {
            for ((extension, codec) in listOf("m4a" to "aac", "webm" to "libopus")) {
                val source = File(directory, "input.$extension")
                val fixture = FFmpegKit.executeWithArguments(arrayOf("-y", "-f", "lavfi", "-i", "sine=frequency=440:duration=2", "-c:a", codec, source.absolutePath))
                check(ReturnCode.isSuccess(fixture.returnCode)) { "Could not generate $extension fixture" }
                val destination = File(directory, "output-$extension.mp3")
                runBlocking { StillwaveMp3Encoder.encode(source, destination, "A 'quoted' title", "Artist", "Album") }
                val values = ContentValues().apply {
                    put(MediaStore.Audio.Media.DISPLAY_NAME, "stillwave-mp3-check-$extension.mp3")
                    put(MediaStore.Audio.Media.MIME_TYPE, "audio/mpeg")
                    put(MediaStore.Audio.Media.RELATIVE_PATH, "Music/Stillwave")
                    put(MediaStore.Audio.Media.IS_PENDING, 1)
                }
                val resolver = targetContext.contentResolver
                val uri = checkNotNull(resolver.insert(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, values))
                try {
                    resolver.openOutputStream(uri)!!.use { output -> destination.inputStream().use { it.copyTo(output) } }
                    resolver.update(uri, ContentValues().apply { put(MediaStore.Audio.Media.IS_PENDING, 0) }, null, null)
                    check(resolver.getType(uri) == "audio/mpeg")
                    val local = MediaMetadataRetriever()
                    try {
                        local.setDataSource(targetContext, uri)
                        check(local.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)!!.toLong() >= 1900)
                    } finally { local.release() }
                } finally { resolver.delete(uri, null, null) }
                val extractor = MediaExtractor()
                try {
                    extractor.setDataSource(destination.absolutePath)
                    check(extractor.getTrackFormat(0).getString(MediaFormat.KEY_MIME) == "audio/mpeg")
                } finally { extractor.release() }
                val metadata = MediaMetadataRetriever()
                try {
                    metadata.setDataSource(destination.absolutePath)
                    check(metadata.extractMetadata(MediaMetadataRetriever.METADATA_KEY_TITLE) == "A 'quoted' title")
                    check(metadata.extractMetadata(MediaMetadataRetriever.METADATA_KEY_ARTIST) == "Artist")
                    check(metadata.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)!!.toLong() >= 1900)
                } finally { metadata.release() }
            }
            result.putString("stream", "AAC/WebM to tagged MP3, MediaStore publication and local URI read: PASS")
            finish(Activity.RESULT_OK, result)
        } catch (error: Throwable) {
            result.putString("stream", "MP3 validation FAILED: ${error.javaClass.simpleName}: ${error.message}")
            finish(Activity.RESULT_CANCELED, result)
        } finally { directory.deleteRecursively() }
    }
}
