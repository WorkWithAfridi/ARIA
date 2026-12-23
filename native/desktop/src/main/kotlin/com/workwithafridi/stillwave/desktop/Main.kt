package com.workwithafridi.stillwave.desktop

import com.workwithafridi.stillwave.core.toJson
import com.workwithafridi.stillwave.core.toPlain
import com.workwithafridi.stillwave.core.CoreCall
import com.workwithafridi.stillwave.core.CoreResult
import com.workwithafridi.stillwave.core.StillwaveCore
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.io.BufferedReader
import java.io.File
import java.io.InputStreamReader
import java.io.PrintStream
import com.metrolist.innertubex.InnerTube
import io.ktor.client.HttpClient
import io.ktor.client.engine.okhttp.OkHttp
import kotlinx.coroutines.launch
import kotlin.system.exitProcess

/**
 * The Windows provider sidecar. One JSON object per line on stdin, one per
 * line on stdout:
 *
 *   -> {"id":1,"method":"search","args":{"query":"x"}}
 *   <- {"id":1,"result":[...]}  or  {"id":1,"error":{"code":"...","message":"..."}}
 *   <- {"event":"ready","protocol":1}   (once, at start)
 *
 * stdout carries the protocol only; diagnostics go to stderr. The process
 * ends when stdin closes, so a crashed UI never leaves it behind.
 */
fun main(args: Array<String>) {
    val protocol = PrintStream(System.out, true, Charsets.UTF_8)
    // Anything else that prints must not corrupt the protocol stream.
    System.setOut(System.err)
    val dataDir = File(args.firstOrNull { it.startsWith("--data-dir=") }?.substringAfter('=')
        ?: File(System.getProperty("java.io.tmpdir"), "stillwave-core").path)
    fun send(message: JsonObject) = synchronized(protocol) { protocol.println(message.toString()) }
    val browser = DesktopBrowser(::send)
    val platform = DesktopPlatform(dataDir, browser)
    val core = StillwaveCore(platform)

    send(JsonObject(mapOf("event" to JsonPrimitive("ready"), "protocol" to JsonPrimitive(PROTOCOL_VERSION))))
    val input = BufferedReader(InputStreamReader(System.`in`, Charsets.UTF_8))
    while (true) {
        val line = input.readLine() ?: break
        if (line.isBlank()) continue
        val request = runCatching { Json.parseToJsonElement(line).jsonObject }.getOrNull() ?: continue
        val id = request["id"] ?: continue
        val method = request["method"]?.jsonPrimitive?.contentOrNull ?: continue
        val arguments = request["args"]?.toPlain()
        if (method == "diagnostics.clients") {
            val rows = com.metrolist.innertubex.extraction.strategy.PlaybackClientCatalog.automaticManifests
                .map { "${it.id} | ${it.displayName} | ${it.priority} | ${it.poTokens}" }
            send(JsonObject(mapOf("id" to id, "result" to rows.toJson())))
            continue
        }
        if (method == "diagnostics.potoken") {
            // Mints one token pair and reports sizes and timing, never the tokens.
            val videoId = (arguments as? Map<*, *>)?.get("videoId") as? String ?: "dQw4w9WgXcQ"
            kotlinx.coroutines.CoroutineScope(kotlinx.coroutines.Dispatchers.Default).launch {
                val started = System.currentTimeMillis()
                val outcome = runCatching {
                    val visitor = InnerTube(HttpClient(OkHttp)).fetchFreshVisitorData()
                        ?: error("no visitor data")
                    platform.tokenProvider.getPoToken(videoId, visitor, null)
                }
                val token = outcome.getOrNull()
                send(JsonObject(mapOf("id" to id, "result" to mapOf(
                    "ok" to (token != null),
                    "playerTokenLength" to (token?.playerRequestToken?.length ?: 0),
                    "streamTokenLength" to (token?.streamingDataToken?.length ?: 0),
                    "elapsedMs" to (System.currentTimeMillis() - started),
                    "error" to outcome.exceptionOrNull()?.message,
                ).toJson())))
            }
            continue
        }
        if (method == "host.event") {
            // The UI process relaying what the hidden browser did.
            (arguments as? Map<*, *>)?.let(browser::onHostEvent)
            send(JsonObject(mapOf("id" to id, "result" to kotlinx.serialization.json.JsonNull)))
            continue
        }
        fun reply(vararg fields: Pair<String, kotlinx.serialization.json.JsonElement>) =
            send(JsonObject(mapOf("id" to id) + fields))
        core.handle(CoreCall(method, arguments), object : CoreResult {
            override fun success(value: Any?) = reply("result" to value.toJson())
            override fun error(code: String, message: String?, details: Any?) = reply(
                "error" to JsonObject(mapOf(
                    "code" to JsonPrimitive(code),
                    "message" to JsonPrimitive(message.orEmpty()),
                )),
            )
            override fun notImplemented() = reply(
                "error" to JsonObject(mapOf(
                    "code" to JsonPrimitive("not_implemented"),
                    "message" to JsonPrimitive("Unknown method $method"),
                )),
            )
        })
    }
    // The app is gone (stdin closed): leave now, idle network threads must not
    // keep the process, and the files it holds, alive.
    core.close()
    exitProcess(0)
}

const val PROTOCOL_VERSION = 1
