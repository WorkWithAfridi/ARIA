package com.workwithafridi.stillwave.core

import com.metrolist.innertubex.cipher.PlayerConfigRepository
import com.metrolist.innertubex.extraction.PoTokenResult
import com.metrolist.innertubex.extraction.TokenProvider
import com.metrolist.innertubex.sabr.SabrBootstrap
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.serialization.json.Json
import platform.Foundation.NSUserDefaults

/**
 * The iOS entry point to the shared core, called from Swift
 * (ios/StillwaveIOS/CatalogBridge.swift) for every `stillwave/catalog` call.
 *
 * Arguments and replies cross the Swift boundary as JSON text, using the same
 * value mapping as the desktop sidecar ([toPlain] / [toJson]), so the core sees
 * the same types it gets on Android and Windows.
 */
class StillwaveIosCore {
    private val core = StillwaveCore(IosPlatform())

    /**
     * Runs [method]. [reply] is called once, on the main thread, with either a
     * JSON result or an error code and message. The code `not_implemented`
     * means the core has no such method.
     */
    fun call(
        method: String,
        argumentsJson: String?,
        reply: (resultJson: String?, errorCode: String?, errorMessage: String?) -> Unit,
    ) {
        val arguments = argumentsJson?.takeIf { it.isNotBlank() }?.let {
            runCatching { Json.parseToJsonElement(it).toPlain() }.getOrNull()
        }
        core.handle(CoreCall(method, arguments), object : CoreResult {
            override fun success(value: Any?) = reply(value.toJson().toString(), null, null)
            override fun error(code: String, message: String?, details: Any?) = reply(null, code, message.orEmpty())
            override fun notImplemented() = reply(null, NOT_IMPLEMENTED, "Unknown method $method")
        })
    }

    fun close() = core.close()

    companion object {
        const val NOT_IMPLEMENTED = "not_implemented"
    }
}

/** iOS pieces for the shared core: no SABR or PoTokens yet (docs/IOS.md). */
private class IosPlatform : CorePlatform {
    override val playerConfigRepository: PlayerConfigRepository = DefaultsPlayerConfigRepository()

    // Without a token the extractor picks the clients that need none.
    override val tokenProvider: TokenProvider = object : TokenProvider {
        override suspend fun getPoToken(videoId: String, visitorData: String, cookie: String?): PoTokenResult? = null
    }

    // Flutter results must be delivered on the platform (main) thread.
    override val callbackDispatcher: CoroutineDispatcher = Dispatchers.Main

    override val supportsSabr = false
    override fun registerSabr(bootstrap: SabrBootstrap): String? = null
}

/** The player config cache in the app's user defaults. */
private class DefaultsPlayerConfigRepository : PlayerConfigRepository {
    private val defaults = NSUserDefaults.standardUserDefaults

    override val enabled: Boolean = true
    override val sourceUrl: String = DEFAULT_SOURCE_URL
    override val defaultSourceUrl: String = DEFAULT_SOURCE_URL

    private fun text(key: String) = defaults.stringForKey(PREFIX + key).orEmpty()
    private fun write(key: String, value: String) = defaults.setObject(value, PREFIX + key)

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
        const val PREFIX = "stillwave.core.playerConfig."
        const val DEFAULT_SOURCE_URL =
            "https://raw.githubusercontent.com/MetrolistGroup/faraday/master/registry/player_configs.json"
    }
}
