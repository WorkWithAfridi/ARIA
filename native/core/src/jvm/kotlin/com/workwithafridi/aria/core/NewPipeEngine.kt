package com.workwithafridi.aria.core

import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.RequestBody.Companion.toRequestBody
import org.schabi.newpipe.extractor.MediaFormat
import org.schabi.newpipe.extractor.NewPipe
import org.schabi.newpipe.extractor.ServiceList
import org.schabi.newpipe.extractor.downloader.Downloader
import org.schabi.newpipe.extractor.downloader.Request
import org.schabi.newpipe.extractor.downloader.Response
import org.schabi.newpipe.extractor.exceptions.ReCaptchaException
import org.schabi.newpipe.extractor.localization.Localization
import org.schabi.newpipe.extractor.services.youtube.YoutubeParsingHelper
import org.schabi.newpipe.extractor.stream.DeliveryMethod
import org.schabi.newpipe.extractor.stream.StreamInfo
import java.util.concurrent.TimeUnit

/**
 * NewPipeExtractor (GPL-3.0) as the second YouTube engine (docs/PROVIDERS.md
 * P2): its own signature and n-parameter code, so a YouTube change that
 * InnerTubeX has not caught up with may still play here. Progressive audio
 * only; JVM and Android.
 */
internal object NewPipeEngine : CoreStreamEngine {
    private val client = OkHttpClient.Builder()
        .connectTimeout(8, TimeUnit.SECONDS)
        .readTimeout(10, TimeUnit.SECONDS)
        .build()

    @Volatile private var ready = false

    private fun ensureReady() {
        if (ready) return
        synchronized(this) {
            if (!ready) {
                NewPipe.init(OkHttpDownloader(client), Localization("en", "US"))
                ready = true
            }
        }
    }

    override suspend fun resolve(
        videoId: String,
        highQuality: Boolean,
        failedUrls: Set<String>,
    ): List<CoreAudioStream> = withContext(coreIoDispatcher) {
        ensureReady()
        val info = StreamInfo.getInfo(ServiceList.YouTube, "https://www.youtube.com/watch?v=$videoId")
        val streams = info.audioStreams
            .filter { it.isUrl && it.deliveryMethod == DeliveryMethod.PROGRESSIVE_HTTP && it.content !in failedUrls }
            // One language track: the original, when the video has several.
            .filter { it.audioTrackId == null || it.audioTrackType == null ||
                it.audioTrackType == org.schabi.newpipe.extractor.stream.AudioTrackType.ORIGINAL }
            .map { stream ->
                val bitrate = if (stream.bitrate > 0) stream.bitrate else stream.averageBitrate * 1000
                CoreAudioStream(
                    url = stream.content,
                    headers = headersFor(stream.content),
                    mimeType = stream.format?.mimeType ?: "audio/mp4",
                    codec = stream.codec ?: when (stream.format) {
                        MediaFormat.WEBMA_OPUS, MediaFormat.OPUS -> "opus"
                        MediaFormat.M4A -> "mp4a.40.2"
                        else -> ""
                    },
                    bitrate = bitrate,
                    expiresAtMillis = expiry(stream.content),
                )
            }
        if (highQuality) streams.sortedByDescending { it.bitrate } else streams.sortedBy { it.bitrate }
    }

    /** Some clients' URLs only play with that client's user agent. */
    private fun headersFor(url: String): Map<String, String> =
        if (YoutubeParsingHelper.isVisionOsStreamingUrl(url)) {
            mapOf("User-Agent" to YoutubeParsingHelper.getVisionOsUserAgent(null))
        } else {
            emptyMap()
        }

    /** googlevideo URLs carry their expiry in seconds as `expire`. */
    private fun expiry(url: String): Long? =
        Regex("""[?&]expire=(\d+)""").find(url)?.groupValues?.get(1)?.toLongOrNull()?.times(1000)
}

/** NewPipe's HTTP through OkHttp. */
private class OkHttpDownloader(private val client: OkHttpClient) : Downloader() {
    override fun execute(request: Request): Response {
        val body = request.dataToSend()?.toRequestBody(null)
        val builder = okhttp3.Request.Builder()
            .url(request.url())
            .method(request.httpMethod(), body)
            .header("User-Agent", USER_AGENT)
        for ((name, values) in request.headers()) {
            builder.removeHeader(name)
            for (value in values) builder.addHeader(name, value)
        }
        client.newCall(builder.build()).execute().use { response ->
            if (response.code == 429) {
                throw ReCaptchaException("reCaptcha Challenge requested", request.url())
            }
            return Response(
                response.code,
                response.message,
                response.headers.toMultimap(),
                response.body.string(),
                response.request.url.toString(),
            )
        }
    }

    private companion object {
        const val USER_AGENT = "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:128.0) Gecko/20100101 Firefox/128.0"
    }
}
