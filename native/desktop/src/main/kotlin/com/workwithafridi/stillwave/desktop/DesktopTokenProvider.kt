package com.workwithafridi.stillwave.desktop

import com.metrolist.innertubex.extraction.PoTokenResult
import com.metrolist.innertubex.extraction.TokenProvider
import com.metrolist.innertubex.extraction.TokenProviderCapabilities
import com.metrolist.innertubex.extraction.strategy.PoTokenProviderKind
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.util.concurrent.ConcurrentHashMap

/**
 * PoTokens for the shared extractor, minted by BotGuard in the hidden WebView2.
 * Mirrors Android's `AndroidTokenProvider`: one minter at a time, tokens cached
 * for ten minutes, and a 30 second cooldown after a failure so a missing or
 * broken WebView2 never slows playback (the extractor then uses the clients
 * that need no token). The browser is shut down after a few idle minutes.
 */
class DesktopTokenProvider(private val browser: DesktopBrowser) : TokenProvider {
    override val capabilities = TokenProviderCapabilities(
        providers = setOf(PoTokenProviderKind.WEB_BOTGUARD, PoTokenProviderKind.WEBPAGE_ATTESTATION),
        usesWebView = true,
    )

    private val mutex = Mutex()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val cache = ConcurrentHashMap<String, Cached>()
    private var minter: DesktopBotGuard? = null
    private var minterVisitorData: String? = null
    private var minterCookie: String? = null
    private var sessionToken: String? = null
    private var unavailableUntilMs = 0L
    private var idle: Job? = null

    override fun peekCachedPoToken(videoId: String, visitorData: String, cookie: String?): PoTokenResult? =
        cached(videoId, visitorData, cookie)

    override suspend fun getPoToken(videoId: String, visitorData: String, cookie: String?): PoTokenResult? {
        cached(videoId, visitorData, cookie)?.let { return it }
        return mutex.withLock {
            cached(videoId, visitorData, cookie)?.let { return@withLock it }
            if (System.currentTimeMillis() < unavailableUntilMs) return@withLock null
            idle?.cancel()
            try {
                if (minterVisitorData != null && (minterVisitorData != visitorData || minterCookie != cookie)) reset()
                var active = minter
                if (active == null || active.isDead || active.isExpired) {
                    reset()
                    active = DesktopBotGuard.create(browser, visitorData, cookie, videoId)
                    minter = active
                    minterVisitorData = visitorData
                    minterCookie = cookie
                }
                val player = sessionToken ?: active.generate(visitorData).also { sessionToken = it }
                val stream = active.generate(videoId)
                val result = PoTokenResult(player, stream, visitorData)
                cache[videoId] = Cached(
                    visitorData, cookie, result,
                    minOf(System.currentTimeMillis() + TOKEN_CACHE_TTL_MS, active.expiresAtMs),
                )
                result
            } catch (error: CancellationException) {
                reset()
                throw error
            } catch (error: Exception) {
                System.err.println("potoken: ${error::class.simpleName} ${error.message}")
                reset()
                unavailableUntilMs = System.currentTimeMillis() + FAILURE_COOLDOWN_MS
                null
            } finally {
                scheduleIdleClose()
            }
        }
    }

    override suspend fun invalidateAttestation() = close()

    override suspend fun close() {
        mutex.withLock { reset() }
    }

    private fun reset() {
        minter?.close()
        minter = null
        minterVisitorData = null
        minterCookie = null
        sessionToken = null
        cache.clear()
    }

    private fun scheduleIdleClose() {
        idle?.cancel()
        idle = scope.launch {
            delay(IDLE_CLOSE_MS)
            mutex.withLock { reset() }
        }
    }

    private fun cached(videoId: String, visitorData: String, cookie: String?): PoTokenResult? =
        cache[videoId]
            ?.takeIf { it.visitorData == visitorData && it.cookie == cookie && System.currentTimeMillis() < it.expiresAtMs }
            ?.result

    private data class Cached(val visitorData: String, val cookie: String?, val result: PoTokenResult, val expiresAtMs: Long)

    private companion object {
        const val TOKEN_CACHE_TTL_MS = 10L * 60L * 1000L
        const val FAILURE_COOLDOWN_MS = 30_000L
        const val IDLE_CLOSE_MS = 4L * 60L * 1000L
    }
}
