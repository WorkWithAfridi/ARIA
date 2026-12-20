package com.workwithafridi.stillwave.sabr

import android.content.Context
import android.net.Uri
import androidx.media3.common.C
import androidx.media3.datasource.BaseDataSource
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec
import com.metrolist.innertubex.sabr.ExperimentalSabrApi
import com.metrolist.innertubex.sabr.SabrAudioStream
import com.metrolist.innertubex.sabr.SabrBootstrap
import com.metrolist.shared.youtube.playback.AndroidTokenProvider
import io.ktor.client.HttpClient
import io.ktor.client.engine.okhttp.OkHttp
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import java.io.File
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap

/** Owns the SABR bootstrap and seekable byte cache for one active stream. */
object StillwaveSabrResources {
    private val resources = ConcurrentHashMap<String, SabrResource>()

    fun register(context: Context, bootstrap: SabrBootstrap): String {
        prune()
        val id = UUID.randomUUID().toString()
        resources[id] = SabrResource(context.applicationContext, bootstrap)
        return id
    }

    internal fun get(id: String): SabrResource? = resources[id]

    fun release(id: String?) {
        if (id == null) return
        resources.remove(id)?.close()
    }

    private fun prune() {
        if (resources.size <= 32) return
        resources.keys.take(resources.size - 32).forEach(::release)
    }
}

internal class SabrResource(context: Context, val bootstrap: SabrBootstrap) {
    private val client: HttpClient = HttpClient(OkHttp)
    private val tokenProvider = AndroidTokenProvider(context.applicationContext)
    private val cleanupScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    val stream: SabrInputStream = SabrInputStream(
        mediaSize = bootstrap.contentLengthBytes,
        expectedDurationMs = bootstrap.durationMs,
        streamFactory = { initialPlayerTimeMs, position -> openFlow(initialPlayerTimeMs, position) },
        startImmediately = false,
        tempDirectory = File(context.cacheDir, "sabr").apply { mkdirs() },
    )

    @OptIn(ExperimentalSabrApi::class)
    private fun openFlow(initialPlayerTimeMs: Long, position: () -> Long): Flow<com.metrolist.innertubex.sabr.SabrChunk> =
        SabrAudioStream(
            httpClient = client,
            bootstrap = bootstrap,
            maxRequestsWithoutProgress = 2,
            playbackPositionMs = position,
            initialPlayerTimeMs = initialPlayerTimeMs,
            tokenSupplier = {
                bootstrap.poToken?.takeIf { it.isNotEmpty() }
                    ?: tokenProvider.getPoToken(
                        bootstrap.videoId,
                        bootstrap.tokenVisitorData.orEmpty(),
                        null,
                    )?.streamingDataToken?.encodeToByteArray()
            },
        ).chunks()

    fun close() {
        stream.close()
        client.close()
        cleanupScope.launch { tokenProvider.close() }
    }
}

internal class StillwaveSabrDataSourceFactory : DataSource.Factory {
    override fun createDataSource(): DataSource = StillwaveSabrDataSource()
}

private class StillwaveSabrDataSource : BaseDataSource(true) {
    private var source: SeekableMediaSource? = null
    private var uri: Uri = Uri.EMPTY
    private var position = 0L
    private var bytesRemaining = C.LENGTH_UNSET.toLong()

    override fun open(dataSpec: DataSpec): Long {
        uri = dataSpec.uri
        transferInitializing(dataSpec)
        val id = uri.host ?: uri.lastPathSegment ?: error("Missing SABR stream key")
        val active = StillwaveSabrResources.get(id)?.stream ?: error("SABR stream expired")
        source = active
        active.seekToMediaPosition(dataSpec.position)
        position = dataSpec.position
        val available = active.mediaSize?.minus(position)?.coerceAtLeast(0L)
        bytesRemaining = when {
            dataSpec.length != C.LENGTH_UNSET.toLong() -> available?.let { minOf(it, dataSpec.length) } ?: dataSpec.length
            available != null -> available
            else -> C.LENGTH_UNSET.toLong()
        }
        transferStarted(dataSpec)
        return bytesRemaining
    }

    override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
        if (length == 0) return 0
        if (bytesRemaining == 0L) return C.RESULT_END_OF_INPUT
        val requested = if (bytesRemaining == C.LENGTH_UNSET.toLong()) length else minOf(length.toLong(), bytesRemaining).toInt()
        val count = source?.readAtMediaPosition(position, buffer, offset, requested) ?: C.RESULT_END_OF_INPUT
        if (count <= 0) return C.RESULT_END_OF_INPUT
        position += count
        if (bytesRemaining != C.LENGTH_UNSET.toLong()) bytesRemaining -= count
        bytesTransferred(count)
        return count
    }

    override fun getUri(): Uri = uri

    override fun close() {
        source = null
        transferEnded()
    }
}
