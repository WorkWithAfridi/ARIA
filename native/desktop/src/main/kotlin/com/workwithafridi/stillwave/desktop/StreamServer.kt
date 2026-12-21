package com.workwithafridi.stillwave.desktop

import com.sun.net.httpserver.HttpExchange
import com.sun.net.httpserver.HttpServer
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
    private val client: OkHttpClient = OkHttpClient.Builder()
        .connectTimeout(10, TimeUnit.SECONDS)
        .readTimeout(20, TimeUnit.SECONDS)
        .retryOnConnectionFailure(true)
        .build(),
) {
    private class Source(val url: String, val headers: Map<String, String>, val mime: String, var length: Long?)

    private val sources = ConcurrentHashMap<String, Source>()
    private val order = ArrayDeque<String>()
    private val server: HttpServer = HttpServer.create(InetSocketAddress(InetAddress.getLoopbackAddress(), 0), 16).apply {
        executor = Executors.newCachedThreadPool { runnable -> Thread(runnable, "stream-server").apply { isDaemon = true } }
        createContext("/s/") { exchange -> serve(exchange) }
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

    fun close() = server.stop(0)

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
