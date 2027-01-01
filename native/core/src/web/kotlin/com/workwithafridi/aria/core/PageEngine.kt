package com.workwithafridi.aria.core

import io.ktor.client.engine.HttpClientEngineBase
import io.ktor.client.engine.HttpClientEngineCapability
import io.ktor.client.engine.HttpClientEngineConfig
import io.ktor.client.engine.callContext
import io.ktor.client.engine.mergeHeaders
import io.ktor.client.plugins.HttpTimeoutCapability
import io.ktor.client.request.HttpRequestData
import io.ktor.client.request.HttpResponseData
import io.ktor.http.HttpProtocolVersion
import io.ktor.http.HttpStatusCode
import io.ktor.http.content.OutgoingContent
import io.ktor.util.date.GMTDate
import io.ktor.util.toByteArray
import io.ktor.utils.io.ByteChannel
import io.ktor.utils.io.ByteReadChannel
import io.ktor.utils.io.InternalAPI
import io.ktor.utils.io.readRemaining
import io.ktor.http.Headers as KtorHeaders
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.await
import kotlinx.coroutines.launch
import kotlinx.io.IOException
import kotlinx.io.readByteArray
import org.khronos.webgl.ArrayBuffer
import org.khronos.webgl.Int8Array
import kotlin.js.Promise

/** `web/aria_fetch.js`: `fetch`, sent from wherever the host accepts it. */
@JsName("ariaFetch")
private external fun ariaFetch(url: String, init: dynamic): Promise<dynamic>

/** The core's HTTP engine in a page: every request goes through [ariaFetch]. */
internal class PageEngine : HttpClientEngineBase("aria-page") {
    override val config = HttpClientEngineConfig()
    override val supportedCapabilities: Set<HttpClientEngineCapability<*>> = setOf(HttpTimeoutCapability)

    @InternalAPI
    override suspend fun execute(data: HttpRequestData): HttpResponseData {
        val context = callContext()
        val started = GMTDate()
        val headers: dynamic = js("({})")
        mergeHeaders(data.headers, data.body) { name, value -> headers[name] = value }
        val init: dynamic = js("({})")
        init.method = data.method.value
        init.headers = headers
        data.body.bytes()?.let { init.body = it }

        val response = try {
            ariaFetch(data.url.toString(), init).await()
        } catch (error: Throwable) {
            throw IOException("${data.url.host}: ${error.message}", error)
        }
        val responseHeaders = KtorHeaders.build {
            (response.headers as Array<Array<String>>).forEach { (name, value) ->
                // The browser has already decoded the body.
                if (name != "content-encoding" && name != "content-length") append(name, value)
            }
        }
        return HttpResponseData(
            HttpStatusCode(response.status as Int, response.statusText as String),
            started,
            responseHeaders,
            HttpProtocolVersion.HTTP_1_1,
            ByteReadChannel(Int8Array(response.body as ArrayBuffer).unsafeCast<ByteArray>()),
            context,
        )
    }

    @OptIn(InternalAPI::class)
    private suspend fun OutgoingContent.bytes(): ByteArray? = when (this) {
        is OutgoingContent.ByteArrayContent -> bytes()
        is OutgoingContent.ReadChannelContent -> readFrom().readRemaining().readByteArray()
        is OutgoingContent.WriteChannelContent -> {
            val channel = ByteChannel()
            CoroutineScope(callContext()).launch {
                writeTo(channel)
                channel.flushAndClose()
            }
            channel.readRemaining().readByteArray()
        }
        is OutgoingContent.ContentWrapper -> delegate().bytes()
        else -> null
    }
}
