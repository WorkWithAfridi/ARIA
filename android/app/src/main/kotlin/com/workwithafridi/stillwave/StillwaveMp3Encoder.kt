package com.workwithafridi.stillwave

import com.arthenica.ffmpegkit.FFmpegKit
import com.arthenica.ffmpegkit.ReturnCode
import kotlinx.coroutines.CompletableDeferred
import java.io.File

/**
 * Local input only; argument arrays keep tags and paths separate from command syntax.
 * `original` copies the streamed Opus (to Ogg `.opus`) or AAC (to `.m4a`) without
 * re-encoding; `mp3` encodes with LAME. Same arguments as desktop `downloadFfmpegArguments`.
 */
internal object StillwaveMp3Encoder {
    fun extension(format: String, webm: Boolean) =
        if (format == "original") (if (webm) "opus" else "m4a") else "mp3"

    fun mimeType(format: String, webm: Boolean) =
        if (format == "original") (if (webm) "audio/ogg" else "audio/mp4") else "audio/mpeg"

    suspend fun encode(source: File, destination: File, title: String, artist: String, album: String,
        format: String = "mp3", webm: Boolean = false, bitrate: String = "192k",
        isCancelled: () -> Boolean = { false }, onSession: (Long) -> Unit = {},
        onProgress: (Double) -> Unit = {}) {
        check(!isCancelled()) { "Download cancelled." }
        val original = format == "original"
        val tags = arrayOf("-metadata", "title=$title", "-metadata", "artist=$artist",
            "-metadata", "album=$album")
        val codec = if (original) {
            arrayOf("-c:a", "copy", *tags) +
                (if (webm) emptyArray() else arrayOf("-movflags", "+faststart")) +
                arrayOf("-f", if (webm) "opus" else "ipod")
        } else {
            arrayOf("-c:a", "libmp3lame", "-b:a", bitrate, "-id3v2_version", "3", *tags, "-f", "mp3")
        }
        val complete = CompletableDeferred<Unit>()
        val session = FFmpegKit.executeWithArgumentsAsync(arrayOf(
            "-nostdin", "-y", "-i", source.absolutePath, "-map", "0:a:0", "-vn"
        ) + codec + arrayOf(destination.absolutePath), { finished ->
            if (ReturnCode.isSuccess(finished.returnCode)) complete.complete(Unit)
            else complete.completeExceptionally(IllegalStateException(
                if (isCancelled()) "Download cancelled."
                else if (original) "Could not save the audio file. Tap download to retry."
                else "Could not convert audio to MP3. Tap download to retry."))
        }, { /* Avoid forwarding codec logs containing private file paths. */ }, { statistics ->
            onProgress(statistics.time)
        })
        onSession(session.sessionId)
        if (isCancelled()) FFmpegKit.cancel(session.sessionId)
        complete.await()
        check(!isCancelled()) { "Download cancelled." }
        check(destination.length() > 0) { "Audio conversion produced an empty file." }
    }
}
