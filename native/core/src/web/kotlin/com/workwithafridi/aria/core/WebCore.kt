package com.workwithafridi.aria.core

import com.metrolist.innertubex.InnerTube
import com.metrolist.innertubex.cipher.PlayerConfigRepository
import com.metrolist.innertubex.extraction.PoTokenResult
import com.metrolist.innertubex.extraction.TokenProvider
import com.metrolist.innertubex.extraction.YtConfigParser
import com.metrolist.innertubex.sabr.SabrBootstrap
import io.ktor.client.HttpClient
import kotlinx.browser.localStorage
import kotlinx.browser.window
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.serialization.json.Json
import kotlin.js.Promise

/**
 * The browser entry point to the shared core, called from Dart
 * (`web_core_bridge_web.dart`) for every `aria/catalog` call:
 * `window.ariaCore.call(method, argumentsJson)` answers a promise of JSON
 * text, `{"result": …}` or `{"error": {"code", "message"}}`. It never rejects:
 * what Dart sees of a rejection differs between its compilers. Values are
 * mapped as on iOS and the desktop sidecar ([toPlain] / [toJson]).
 */
fun main() {
    val core = AriaCore(WebPlatform())
    val api: dynamic = js("({})")
    api.call = { method: String, argumentsJson: String? ->
        Promise { resolve: (String) -> Unit, _: (Throwable) -> Unit ->
            val arguments = argumentsJson?.takeIf { it.isNotBlank() }?.let {
                runCatching { Json.parseToJsonElement(it).toPlain() }.getOrNull()
            }
            core.handle(CoreCall(method, arguments), object : CoreResult {
                override fun success(value: Any?) = resolve(mapOf("result" to value).toJson().toString())
                override fun error(code: String, message: String?, details: Any?) =
                    resolve(mapOf("error" to mapOf("code" to code, "message" to message)).toJson().toString())
                override fun notImplemented() = error("not_implemented", "Unknown method $method", null)
            })
        }
    }
    window.asDynamic().ariaCore = api
}

/** Browser pieces for the shared core: no SABR or PoTokens yet, as on iOS. */
private class WebPlatform : CorePlatform {
    override val playerConfigRepository: PlayerConfigRepository = StoragePlayerConfigRepository()

    // Without a token the extractor picks the clients that need none.
    override val tokenProvider: TokenProvider = object : TokenProvider {
        override suspend fun getPoToken(videoId: String, visitorData: String, cookie: String?): PoTokenResult? = null
    }

    override val callbackDispatcher: CoroutineDispatcher = Dispatchers.Default

    override fun configParser(httpClient: HttpClient, innerTube: InnerTube): YtConfigParser = WebConfigParser(innerTube)

    override val supportsSabr = false
    override fun registerSabr(bootstrap: SabrBootstrap): String? = null
}

/** The player config cache in the page's local storage, which may be full or blocked. */
private class StoragePlayerConfigRepository : PlayerConfigRepository {
    override val enabled: Boolean = true
    override val sourceUrl: String = DEFAULT_SOURCE_URL
    override val defaultSourceUrl: String = DEFAULT_SOURCE_URL

    private fun text(key: String) = runCatching { localStorage.getItem(PREFIX + key) }.getOrNull().orEmpty()
    private fun write(key: String, value: String) {
        runCatching { localStorage.setItem(PREFIX + key, value) }
    }

    override var cachedJson: String
        get() = text("json")
        set(value) = write("json", value)
    override var cachedAtMs: Long
        get() = text("fetchedAt").toLongOrNull() ?: 0L
        set(value) = write("fetchedAt", value.toString())
    override var cachedSourceUrl: String
        get() = text("sourceUrl")
        set(value) = write("sourceUrl", value)
    override var cachedEtag: String
        get() = text("etag")
        set(value) = write("etag", value)

    private companion object {
        const val PREFIX = "aria.core.playerConfig."
        const val DEFAULT_SOURCE_URL =
            "https://raw.githubusercontent.com/MetrolistGroup/faraday/master/registry/player_configs.json"
    }
}
