package com.workwithafridi.stillwave

import com.arthenica.ffmpegkit.FFmpegKit
import com.arthenica.ffmpegkit.ReturnCode
import kotlinx.coroutines.CompletableDeferred
import java.io.File

/** Local input only; argument arrays keep tags and paths separate from command syntax. */
internal object StillwaveMp3Encoder {
    suspend fun encode(source: File, destination: File, title: String, artist: String, album: String,
        isCancelled: () -> Boolean = { false }, onSession: (Long) -> Unit = {},
        onProgress: (Double) -> Unit = {}) {
        check(!isCancelled()) { "Download cancelled." }
        val complete = CompletableDeferred<Unit>()
        val session = FFmpegKit.executeWithArgumentsAsync(arrayOf(
            "-nostdin", "-y", "-i", source.absolutePath, "-map", "0:a:0", "-vn",
            "-c:a", "libmp3lame", "-b:a", "192k", "-id3v2_version", "3",
            "-metadata", "title=$title", "-metadata", "artist=$artist",
            "-metadata", "album=$album", "-f", "mp3", destination.absolutePath
        ), { finished ->
            if (ReturnCode.isSuccess(finished.returnCode)) complete.complete(Unit)
            else complete.completeExceptionally(IllegalStateException(
                if (isCancelled()) "Download cancelled." else "Could not convert audio to MP3. Tap download to retry."))
        }, { /* Avoid forwarding codec logs containing private file paths. */ }, { statistics ->
            onProgress(statistics.time)
        })
        onSession(session.sessionId)
        if (isCancelled()) FFmpegKit.cancel(session.sessionId)
        complete.await()
        check(!isCancelled()) { "Download cancelled." }
        check(destination.length() > 0) { "MP3 conversion produced an empty file." }
    }
}
