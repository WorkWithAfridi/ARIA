package com.workwithafridi.stillwave.desktop

import com.metrolist.innertubex.extraction.potoken.PoTokenException
import com.metrolist.innertubex.extraction.potoken.WebPageAttestationContext
import com.metrolist.innertubex.extraction.potoken.parseAttestationChallengeData
import com.metrolist.innertubex.extraction.potoken.parseAttestationInterpreterUrl
import com.metrolist.innertubex.extraction.potoken.parseIntegrityTokenData
import com.metrolist.innertubex.extraction.potoken.parseWebPageAttestationContext
import com.metrolist.innertubex.extraction.potoken.requireTrustedAttestationInterpreterUrl
import com.metrolist.innertubex.extraction.potoken.stringToU8
import com.metrolist.innertubex.extraction.potoken.u8ToBase64
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import kotlinx.serialization.json.Json
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import java.util.concurrent.atomic.AtomicLong

/**
 * Mints BotGuard PoTokens. The same sequence as Android's
 * `BotGuardPoTokenMinter`, with the WebView replaced by [DesktopBrowser]: fetch
 * the attestation challenge and interpreter over HTTP, run BotGuard in the
 * page, exchange its response for an integrity token, then ask the minter in
 * the page for tokens. One instance serves one visitor/cookie pair.
 */
internal class DesktopBotGuard private constructor(
    private val browser: DesktopBrowser,
    private val visitorData: String,
    private val cookie: String?,
    private val challengeVideoId: String,
) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val requestCounter = AtomicLong()
    private val waiting = HashMap<String, CompletableDeferred<List<String>>>()
    private var failure: Throwable? = null
    private var listener: Job? = null
    private lateinit var userAgent: String

    @Volatile
    var expiresAtMs = Long.MAX_VALUE
        private set

    @Volatile
    var isDead = false
        private set

    val isExpired: Boolean get() = System.currentTimeMillis() >= expiresAtMs

    /** Resolves when the page calls `PoTokenBridge.<name>`; fails if the browser does. */
    private fun expect(name: String): CompletableDeferred<List<String>> = synchronized(waiting) {
        waiting.getOrPut(name) { CompletableDeferred() }.also { failure?.let { error -> it.completeExceptionally(error) } }
    }

    private fun failAll(error: Throwable) = synchronized(waiting) {
        if (failure == null) failure = error
        waiting.values.forEach { it.completeExceptionally(error) }
    }

    private suspend fun start() {
        val ready = CompletableDeferred<String>()
        // Subscribe before load(): the flows have no replay, and a browser
        // can fail synchronously inside load() (no WebView2).
        listener = scope.launch(start = CoroutineStart.UNDISPATCHED) {
            launch(start = CoroutineStart.UNDISPATCHED) {
                browser.events.collect { event ->
                    when (event) {
                        is BrowserEvent.Ready -> ready.complete(event.userAgent)
                        is BrowserEvent.Failed -> {
                            val error = PoTokenException("BotGuard browser failed at ${event.stage}")
                            ready.completeExceptionally(error)
                            failAll(error)
                        }
                        BrowserEvent.Dead -> {
                            isDead = true
                            val error = PoTokenException("BotGuard browser exited")
                            ready.completeExceptionally(error)
                            failAll(error)
                        }
                    }
                }
            }
            browser.messages.collect { message ->
                when (message.name) {
                    "onTokenResult", "onTokenError" -> {
                        val waiter = synchronized(waiting) { waiting["token:${message.args.firstOrNull()}"] }
                        if (message.name == "onTokenResult") {
                            waiter?.complete(message.args)
                        } else {
                            waiter?.completeExceptionally(PoTokenException(message.args.getOrNull(1) ?: "token error"))
                        }
                    }
                    "onJsInitializationError" ->
                        failAll(PoTokenException("BotGuard JavaScript initialization failed"))
                    else -> synchronized(waiting) { waiting[message.name] }?.complete(message.args)
                }
            }
        }
        val loaded = expect("downloadAndRunBotguard")
        val html = checkNotNull(DesktopBotGuard::class.java.getResourceAsStream("/po_token.html")) { "po_token.html is missing" }
            .bufferedReader().use { it.readText() }
            .replaceFirst("</script>", "\n$JS_INTERFACE.downloadAndRunBotguard()</script>")
        browser.load(html)
        userAgent = ready.await()
        loaded.await()

        val attestation = requestChallenge()
        val interpreterJs = requestText(
            requireTrustedAttestationInterpreterUrl(parseAttestationInterpreterUrl(attestation.challenge)),
            limit = INTERPRETER_LIMIT,
        )
        val challengeData = parseAttestationChallengeData(attestation.challenge, interpreterJs)
        val eventId = Json.encodeToString(attestation.eventId)
        val botguard = expect("onRunBotguardResult")
        browser.eval(
            """
            try {
                globalThis.yt = { config_: { EVENT_ID: $eventId } };
                window.yt = globalThis.yt;
                const data = $challengeData;
                runBotGuard(data).then(function(result) {
                    globalThis.webPoSignalOutput = result.webPoSignalOutput;
                    $JS_INTERFACE.onRunBotguardResult(result.botguardResponse);
                }).catch(function(error) {
                    $JS_INTERFACE.onJsInitializationError(String(error));
                });
            } catch (error) {
                $JS_INTERFACE.onJsInitializationError(String(error));
            }
            """.trimIndent(),
        )
        val botguardResponse = botguard.await().first()
        val responseBody = post(
            "https://www.youtube.com/api/jnn/v1/GenerateIT",
            "[\"$REQUEST_KEY\",${Json.encodeToString(botguardResponse)}]",
        )
        val integrity = parseIntegrityTokenData(responseBody)
        expiresAtMs = System.currentTimeMillis() +
            (integrity.lifetimeSeconds - EXPIRY_MARGIN_SECONDS).coerceAtLeast(60L) * 1000L
        val created = expect("onMinterCreated")
        browser.eval(
            """
            try {
                globalThis.integrityToken = ${integrity.tokenJavaScript};
                createPoTokenMinter(webPoSignalOutput, integrityToken).then(function() {
                    $JS_INTERFACE.onMinterCreated();
                }).catch(function(error) {
                    $JS_INTERFACE.onJsInitializationError(String(error));
                });
            } catch (error) {
                $JS_INTERFACE.onJsInitializationError(String(error));
            }
            """.trimIndent(),
        )
        created.await()
    }

    /** A token for [identifier] (a video id or the visitor data). */
    suspend fun generate(identifier: String): String {
        if (isDead || isExpired) throw PoTokenException("BotGuard minter is unavailable")
        val key = requestCounter.incrementAndGet().toString()
        val result = synchronized(waiting) { CompletableDeferred<List<String>>().also { waiting["token:$key"] = it } }
        failure?.let { throw it }
        try {
            browser.eval(
                """
                (function() {
                    const requestKey = "$key";
                    try {
                        obtainPoToken(${stringToU8(identifier)}).then(function(token) {
                            $JS_INTERFACE.onTokenResult(requestKey, token.join(","));
                        }).catch(function(error) {
                            $JS_INTERFACE.onTokenError(requestKey, String(error));
                        });
                    } catch (error) {
                        $JS_INTERFACE.onTokenError(requestKey, String(error));
                    }
                })();
                """.trimIndent(),
            )
            val bytes = withTimeout(GENERATE_TIMEOUT_MS) { result.await() }.getOrNull(1)
                ?: throw PoTokenException("BotGuard returned no token")
            return u8ToBase64(bytes)
        } catch (error: kotlinx.coroutines.TimeoutCancellationException) {
            isDead = true
            throw PoTokenException("BotGuard token generation timed out")
        } finally {
            synchronized(waiting) { waiting.remove("token:$key") }
        }
    }

    fun close() {
        scope.cancel()
        failAll(PoTokenException("BotGuard minter closed"))
        browser.close()
    }

    private suspend fun requestChallenge(): WebPageAttestationContext {
        val url = checkNotNull(WEB_PAGE_URL.toHttpUrlOrNull()).newBuilder()
            .addQueryParameter("v", challengeVideoId)
            .addQueryParameter("app", "desktop")
            .build()
        val request = Request.Builder().url(url)
            .header("User-Agent", userAgent)
            .header("Accept", "text/html")
            .header("X-Goog-Visitor-Id", visitorData)
            .header("Cookie", listOfNotNull(cookie, CONSENT_COOKIE).joinToString("; "))
            .get().build()
        return parseWebPageAttestationContext(execute(request, WATCH_PAGE_LIMIT))
    }

    private suspend fun requestText(url: String, limit: Int): String {
        val trusted = url.toHttpUrlOrNull() ?: throw PoTokenException("BotGuard returned an invalid interpreter URL")
        return execute(Request.Builder().url(trusted).header("User-Agent", userAgent).get().build(), limit)
    }

    private suspend fun post(url: String, data: String): String {
        val request = Request.Builder().url(url)
            .header("User-Agent", userAgent)
            .header("Accept", "application/json")
            .header("Content-Type", CONTENT_TYPE)
            .header("x-goog-api-key", GOOGLE_API_KEY)
            .header("x-user-agent", "grpc-web-javascript/0.1")
            .post(data.toRequestBody(CONTENT_TYPE.toMediaType()))
            .build()
        return execute(request, BOTGUARD_LIMIT)
    }

    private suspend fun execute(request: Request, limit: Int): String = withContext(Dispatchers.IO) {
        httpClient.newCall(request).execute().use { response ->
            if (!response.isSuccessful) throw PoTokenException("BotGuard request failed with HTTP ${response.code}")
            val body = response.body
            check(body.contentLength() <= limit || body.contentLength() == -1L) { "Response exceeded $limit bytes" }
            val text = body.source().use { source ->
                val buffer = okio.Buffer()
                var total = 0L
                while (true) {
                    val count = source.read(buffer, 8 * 1024L)
                    if (count == -1L) break
                    total += count
                    check(total <= limit) { "Response exceeded $limit bytes" }
                }
                buffer.readUtf8()
            }
            text.takeIf { it.isNotBlank() } ?: throw PoTokenException("BotGuard returned an empty response")
        }
    }

    companion object {
        private const val JS_INTERFACE = "PoTokenBridge"
        private const val REQUEST_KEY = "O43z0dpjhgX20SCx4KAo"
        private const val WEB_PAGE_URL = "https://www.youtube.com/watch"
        private const val CONSENT_COOKIE = "SOCS=CAI"
        private const val GOOGLE_API_KEY = "AIzaSyDyT5W0Jh49F30Pqqtyfdf7pDLFKLJoAnw"
        private const val CONTENT_TYPE = "application/json+protobuf"
        private const val INITIALIZATION_TIMEOUT_MS = 40_000L
        private const val GENERATE_TIMEOUT_MS = 8_000L
        private const val EXPIRY_MARGIN_SECONDS = 600L
        private const val BOTGUARD_LIMIT = 1 * 1024 * 1024
        private const val WATCH_PAGE_LIMIT = 4 * 1024 * 1024
        private const val INTERPRETER_LIMIT = 8 * 1024 * 1024
        private val httpClient = OkHttpClient.Builder().followRedirects(false).followSslRedirects(false).build()

        suspend fun create(browser: DesktopBrowser, visitorData: String, cookie: String?, videoId: String): DesktopBotGuard {
            val minter = DesktopBotGuard(browser, visitorData, cookie, videoId)
            try {
                withTimeout(INITIALIZATION_TIMEOUT_MS) { minter.start() }
            } catch (error: Throwable) {
                minter.close()
                throw error
            }
            return minter
        }
    }
}
