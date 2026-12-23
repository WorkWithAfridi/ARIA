package com.workwithafridi.stillwave.desktop

import com.workwithafridi.stillwave.core.toJson
import com.metrolist.innertubex.cipher.PlayerConfigRepository
import com.metrolist.innertubex.extraction.PoTokenResult
import com.metrolist.innertubex.extraction.TokenProvider
import com.metrolist.innertubex.sabr.SabrBootstrap
import com.workwithafridi.stillwave.core.CorePlatform
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.io.File

/** Windows (and any JVM desktop) pieces for the shared core. */
class DesktopPlatform(private val dataDir: File, browser: DesktopBrowser? = null) : CorePlatform {
    override val playerConfigRepository: PlayerConfigRepository = FilePlayerConfigRepository(File(dataDir, "player-config.json"))

    /**
     * PoTokens come from BotGuard in the app's hidden WebView2. Without a
     * browser (tests) there are none, and the extractor uses the clients that
     * need no token.
     */
    override val tokenProvider: TokenProvider = browser?.let { DesktopTokenProvider(it) }
        ?: object : TokenProvider {
            override suspend fun getPoToken(videoId: String, visitorData: String, cookie: String?): PoTokenResult? = null
        }

    override val callbackDispatcher: CoroutineDispatcher = Dispatchers.Default

    // SABR plays through the loopback stream server (docs/WINDOWS.md 3.3).
    override val supportsSabr = true
    override fun registerSabr(bootstrap: SabrBootstrap): String? = streams.registerSabr(bootstrap)

    private val streams by lazy { StreamServer(File(dataDir, "sabr")) }

    override fun wrapDirectStream(url: String, headers: Map<String, String>, mimeType: String): String =
        // Only plain HTTP(S) goes through the range server; anything else (a
        // SABR placeholder) is left for the caller to ignore.
        if (url.startsWith("http://") || url.startsWith("https://")) streams.register(url, headers, mimeType) else url
}

/** The player config cache as one small JSON file. */
internal class FilePlayerConfigRepository(private val file: File) : PlayerConfigRepository {
    private val lock = Any()

    override val enabled: Boolean = true
    override val sourceUrl: String = DEFAULT_SOURCE_URL
    override val defaultSourceUrl: String = DEFAULT_SOURCE_URL

    private fun read(): JsonObject = synchronized(lock) {
        runCatching { Json.parseToJsonElement(file.readText()).jsonObject }.getOrDefault(JsonObject(emptyMap()))
    }

    private fun write(key: String, value: Any) = synchronized(lock) {
        val next = read().toMutableMap()
        next[key] = value.toJson()
        runCatching {
            file.parentFile?.mkdirs()
            val temp = File(file.parentFile, file.name + ".tmp")
            temp.writeText(JsonObject(next).toString())
            temp.renameTo(file) || run { file.writeText(temp.readText()); temp.delete() }
        }
        Unit
    }

    private fun text(key: String) = read()[key]?.jsonPrimitive?.contentOrNull.orEmpty()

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
        const val DEFAULT_SOURCE_URL =
            "https://raw.githubusercontent.com/MetrolistGroup/faraday/master/registry/player_configs.json"
    }
}
