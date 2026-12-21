package com.workwithafridi.stillwave.desktop

import com.sun.net.httpserver.HttpExchange
import com.sun.net.httpserver.HttpServer
import com.metrolist.innertubex.sabr.ExperimentalSabrApi
import com.metrolist.innertubex.sabr.SabrAudioStream
import com.metrolist.innertubex.sabr.SabrBootstrap
import com.workwithafridi.stillwave.sabr.SabrInputStream
import io.ktor.client.HttpClient
import io.ktor.client.engine.okhttp.OkHttp
import okhttp3.OkHttpClient
import okhttp3.Request
import java.io.IOException
import java.net.InetAddress
import java.net.InetSocketAddress
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/**
 * Loopback stream server (docs/WINDOWS.md 3.3). libmpv opens
 * `http://127.0.0.1:<port>/s/<id>` and this fetches the real stream in bounded
 * ranges. Googlevideo throttles a request without a `Range` header to about
 * 30 KB/s, which stalled playback; bounded ranges run at full speed and every
 * seek is just another range. It listens on 127.0.0.1 only and ids are random.
 */
class StreamServer(
    private val cacheDir: java.io.File = java.io.File(System.getProperty("java.io.tmpdir"), "stillwave-sabr"),
    private val client: OkHttpClient = OkHttpClient.Builder()
        .connectTimeout(10, TimeUnit.SECONDS)
        .readTimeout(20, TimeUnit.SECONDS)
        .retryOnConnectionFailure(true)
        .build(),
) {
    private class SabrSource(val bootstrap: SabrBootstrap, val stream: SabrInputStream)

    private class Source(val url: String, val headers: Map<String, String>, val mime: String, var length: Long?)

    private val sources = ConcurrentHashMap<String, Source>()
    private val sabrSources = ConcurrentHashMap<String, SabrSource>()
    private val sabrClient by lazy { HttpClient(OkHttp) }
    private val order = ArrayDeque<String>()
    private val server: HttpServer = HttpServer.create(InetSocketAddress(InetAddress.getLoopbackAddress(), 0), 16).apply {
        executor = Executors.newCachedThreadPool { runnable -> Thread(runnable, "stream-server").apply { isDaemon = true } }
        createContext("/s/") { exchange -> serve(exchange) }
        createContext("/a/") { exchange -> serveSabr(exchange) }
        start()
    }

    val port: Int get() = server.address.port

    /** Returns the loopback URL for [url]. */
    fun register(url: String, headers: Map<String, String>, mimeType: String): String {
        val id = UUID.randomUUID().toString()
        val length = Regex("[?&]clen=(\\d+)").find(url)?.groupValues?.get(1)?.toLongOrNull()
        sources[id] = Source(url, headers, mimeType.ifBlank { "audio/webm" }, length)
        synchronized(order) {
            order.addLast(id)
            while (order.size > MAX_SOURCES) sources.remove(order.removeFirst())
        }
        return "http://127.0.0.1:$port/s/$id"
    }

    /**
     * Makes a SABR stream playable: libmpv reads `/a/<id>` with ordinary range
     * requests and [SabrInputStream] turns them into SABR requests, the same
     * stream Android feeds Media3. Null when the size is unknown (a range
     * server needs it); the caller then keeps the direct URL.
     */
    @OptIn(ExperimentalSabrApi::class)
    fun registerSabr(bootstrap: SabrBootstrap): String? {
        val size = bootstrap.contentLengthBytes ?: return null
        val id = UUID.randomUUID().toString()
        val stream = SabrInputStream(
            mediaSize = size,
            expectedDurationMs = bootstrap.durationMs,
            streamFactory = { initialPlayerTimeMs, position ->
                SabrAudioStream(
                    httpClient = sabrClient,
                    bootstrap = bootstrap,
                    maxRequestsWithoutProgress = 2,
                    playbackPositionMs = position,
                    initialPlayerTimeMs = initialPlayerTimeMs,
                    tokenSupplier = { bootstrap.poToken?.takeIf { it.isNotEmpty() } },
                ).chunks()
            },
            startImmediately = false,
            tempDirectory = cacheDir.apply { mkdirs() },
        )
        sabrSources[id] = SabrSource(bootstrap, stream)
        synchronized(order) {
            order.addLast("a:$id")
            while (order.size > MAX_SOURCES) {
                val old = order.removeFirst()
                if (old.startsWith("a:")) sabrSources.remove(old.drop(2))?.stream?.close() else sources.remove(old)
            }
        }
        return "http://127.0.0.1:$port/a/$id"
    }

    private fun serveSabr(exchange: HttpExchange) {
        try {
            val source = sabrSources[exchange.requestURI.path.removePrefix("/a/")]
            val total = source?.stream?.mediaSize
            if (source == null || total == null || total <= 0) {
                exchange.sendResponseHeaders(404, -1)
                return
            }
            val (start, end, ranged) = parseRange(exchange.requestHeaders.getFirst("Range"), total)
                ?: run {
                    exchange.responseHeaders.add("Content-Range", "bytes */$total")
                    exchange.sendResponseHeaders(416, -1)
                    return
                }
            val mime = source.bootstrap.mimeType.substringBefore(';').ifBlank { "audio/webm" }
            exchange.responseHeaders.add("Content-Type", mime)
            exchange.responseHeaders.add("Accept-Ranges", "bytes")
            if (ranged) exchange.responseHeaders.add("Content-Range", "bytes $start-$end/$total")
            val length = end - start + 1
            if (exchange.requestMethod == "HEAD") {
                exchange.responseHeaders.add("Content-Length", length.toString())
                exchange.sendResponseHeaders(if (ranged) 206 else 200, -1)
                return
            }
            val stream = source.stream
            // A range that starts mid-file is a seek: tell SABR where playback is
            // before reading, or it streams from the beginning.
            source.bootstrap.durationMs?.let { stream.updatePlaybackPosition((start.toDouble() / total * it).toLong()) }
            stream.seekToMediaPosition(start)
            val buffer = ByteArray(64 * 1024)
            var position = start
            // Read before answering so a failed SABR stream is an error status.
            var count = try {
                stream.readAtMediaPosition(position, buffer, 0, minOf(buffer.size.toLong(), end - position + 1).toInt())
            } catch (error: IOException) {
                System.err.println("sabr server: first read failed: ${error.message} / ${error.cause}")
                exchange.sendResponseHeaders(502, -1)
                return
            }
            if (count <= 0) {
                exchange.sendResponseHeaders(502, -1)
                return
            }
            exchange.sendResponseHeaders(if (ranged) 206 else 200, length)
            exchange.responseBody.use { out ->
                while (count > 0) {
                    out.write(buffer, 0, count)
                    position += count
                    // The player's position is not known here; where it reads is close enough.
                    source.bootstrap.durationMs?.let { stream.updatePlaybackPosition((position.toDouble() / total * it).toLong()) }
                    if (position > end) break
                    count = stream.readAtMediaPosition(position, buffer, 0, minOf(buffer.size.toLong(), end - position + 1).toInt())
                }
            }
        } catch (_: IOException) {
            // The player closed the connection or the stream failed mid-way.
        } catch (error: Throwable) {
            System.err.println("sabr server: ${error.message}")
        } finally {
            exchange.close()
        }
    }

    /** `(start, end, ranged)` for a Range header over [total] bytes, or null when unsatisfiable. */
    private fun parseRange(header: String?, total: Long): Triple<Long, Long, Boolean>? {
        if (header == null || !header.startsWith("bytes=")) return Triple(0L, total - 1, false)
        val parts = header.removePrefix("bytes=").substringBefore(',').split('-')
        val first = parts.getOrNull(0).orEmpty()
        val last = parts.getOrNull(1).orEmpty()
        var start = 0L
        var end = total - 1
        when {
            first.isEmpty() && last.isNotEmpty() -> start = (total - (last.toLongOrNull() ?: 0)).coerceAtLeast(0)
            first.isNotEmpty() -> {
                start = first.toLongOrNull() ?: return null
                if (last.isNotEmpty()) end = minOf(end, last.toLongOrNull() ?: return null)
            }
        }
        return if (start >= total || start > end) null else Triple(start, end, true)
    }

    fun close() {
        sabrSources.values.forEach { it.stream.close() }
        server.stop(0)
    }

    private fun serve(exchange: HttpExchange) {
        try {
            val id = exchange.requestURI.path.removePrefix("/s/")
            val source = sources[id]
            if (source == null) {
                exchange.sendResponseHeaders(404, -1)
                return
            }
            val total = source.length ?: probeLength(source)
            if (total == null || total <= 0) {
                exchange.sendResponseHeaders(502, -1)
                return
            }
            var start = 0L
            var end = total - 1
            val range = exchange.requestHeaders.getFirst("Range")
            val ranged = range != null && range.startsWith("bytes=")
            if (ranged) {
                val parts = range!!.removePrefix("bytes=").substringBefore(',').split('-')
                val first = parts.getOrNull(0).orEmpty()
                val last = parts.getOrNull(1).orEmpty()
                when {
                    first.isEmpty() && last.isNotEmpty() -> start = (total - last.toLong()).coerceAtLeast(0)
                    first.isNotEmpty() -> {
                        start = first.toLong()
                        if (last.isNotEmpty()) end = minOf(end, last.toLong())
                    }
                }
                if (start >= total || start > end) {
                    exchange.responseHeaders.add("Content-Range", "bytes */$total")
                    exchange.sendResponseHeaders(416, -1)
                    return
                }
            }
            val length = end - start + 1
            exchange.responseHeaders.add("Content-Type", source.mime)
            exchange.responseHeaders.add("Accept-Ranges", "bytes")
            if (ranged) exchange.responseHeaders.add("Content-Range", "bytes $start-$end/$total")
            if (exchange.requestMethod == "HEAD") {
                exchange.responseHeaders.add("Content-Length", length.toString())
                exchange.sendResponseHeaders(if (ranged) 206 else 200, -1)
                return
            }
            // Fetch the first chunk before answering so an upstream refusal
            // (expired URL, 403) becomes an error status the player can report.
            var position = start
            var chunk = fetch(source, position, minOf(end, position + CHUNK - 1))
            if (chunk.status != 200 && chunk.status != 206) {
                exchange.sendResponseHeaders(chunk.status.takeIf { it in 400..599 } ?: 502, -1)
                chunk.close()
                return
            }
            exchange.sendResponseHeaders(if (ranged) 206 else 200, length)
            exchange.responseBody.use { out ->
                while (true) {
                    chunk.use { it.copyTo(out) }
                    position += chunk.size
                    if (position > end || chunk.size == 0L) break
                    chunk = fetch(source, position, minOf(end, position + CHUNK - 1))
                    if (chunk.status != 200 && chunk.status != 206) break
                }
            }
        } catch (_: IOException) {
            // The player closed the connection (seek or skip); nothing to report.
        } catch (error: Throwable) {
            System.err.println("stream server: ${error.message}")
            runCatching { exchange.close() }
        } finally {
            exchange.close()
        }
    }

    private class Chunk(val status: Int, val size: Long, private val response: okhttp3.Response) : AutoCloseable {
        fun copyTo(out: java.io.OutputStream) {
            response.body.byteStream().copyTo(out, 64 * 1024)
        }
        override fun close() = response.close()
    }

    private fun fetch(source: Source, from: Long, to: Long): Chunk {
        val request = Request.Builder().url(source.url).apply {
            source.headers.forEach { (name, value) -> header(name, value) }
            header("Range", "bytes=$from-$to")
        }.build()
        val response = client.newCall(request).execute()
        val size = when (response.code) {
            206 -> to - from + 1
            200 -> response.body.contentLength().coerceAtLeast(0)
            else -> 0
        }
        // A server that ignored the range would send everything again; skip to
        // the part that was asked for.
        if (response.code == 200 && from > 0) {
            response.close()
            return Chunk(502, 0, response)
        }
        return Chunk(response.code, size.coerceAtMost(to - from + 1), response)
    }

    private fun probeLength(source: Source): Long? = try {
        val request = Request.Builder().url(source.url).apply {
            source.headers.forEach { (name, value) -> header(name, value) }
            header("Range", "bytes=0-0")
        }.build()
        client.newCall(request).execute().use { response ->
            response.header("Content-Range")?.substringAfter('/')?.toLongOrNull()
        }?.also { source.length = it }
    } catch (_: IOException) {
        null
    }

    private companion object {
        const val CHUNK = 4L * 1024 * 1024
        const val MAX_SOURCES = 64
    }
}
