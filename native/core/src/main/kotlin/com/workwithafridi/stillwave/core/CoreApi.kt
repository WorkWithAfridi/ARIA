package com.workwithafridi.stillwave.core

import com.metrolist.innertubex.cipher.PlayerConfigRepository
import com.metrolist.innertubex.extraction.TokenProvider
import com.metrolist.innertubex.sabr.SabrBootstrap
import kotlinx.coroutines.CoroutineDispatcher

/**
 * One request from Dart. Shaped like Flutter's `MethodCall` on purpose, so the
 * method bodies in [StillwaveCore] read the same on every platform.
 */
class CoreCall(val method: String, val arguments: Any?) {
    @Suppress("UNCHECKED_CAST")
    fun <T> argument(key: String): T? = (arguments as? Map<*, *>)?.get(key) as T?
}

/** The reply to one [CoreCall]. Same three outcomes as Flutter's `MethodChannel.Result`. */
interface CoreResult {
    fun success(value: Any?)
    fun error(code: String, message: String?, details: Any?)
    fun notImplemented()
}

/** The platform pieces the shared core needs. Android and Windows each supply one. */
interface CorePlatform {
    /** Where the downloaded player config and its cache headers are kept. */
    val playerConfigRepository: PlayerConfigRepository

    /** Mints attestation tokens, or a stub where none can be minted. */
    val tokenProvider: TokenProvider

    /** Where replies are delivered (the Android main thread; any thread on desktop). */
    val callbackDispatcher: CoroutineDispatcher

    /** Whether SABR streams can be played here. */
    val supportsSabr: Boolean

    /**
     * Makes [bootstrap] playable and returns the URL the player should open,
     * or null when the platform cannot play it.
     */
    fun registerSabr(bootstrap: SabrBootstrap): String?

    /**
     * Lets the platform serve a direct stream URL itself (Windows does, through
     * a loopback server, to keep requests bounded). The default plays [url] as is.
     */
    fun wrapDirectStream(url: String, headers: Map<String, String>, mimeType: String): String = url
}
