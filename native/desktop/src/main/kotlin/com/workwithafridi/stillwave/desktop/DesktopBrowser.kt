package com.workwithafridi.stillwave.desktop

import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

/** A call from the page to `window.PoTokenBridge.<name>(...args)`. */
data class BridgeMessage(val name: String, val args: List<String>)

/** What the hidden browser reports besides bridge calls. */
sealed interface BrowserEvent {
    /** The browser is up; [userAgent] is what its requests identify as. */
    data class Ready(val userAgent: String) : BrowserEvent
    data class Failed(val stage: String, val message: String) : BrowserEvent
    data object Dead : BrowserEvent
}

/**
 * The hidden WebView2 in the Windows app, driven through the UI process:
 * [load], [eval] and [close] go out as `host` events on stdout, and what the
 * page does comes back as `host.event` requests (see Main.kt). Nothing here
 * knows about WebView2 itself, so a test can stand in for it.
 */
open class DesktopBrowser(private val send: (JsonObject) -> Unit) {
    val messages: SharedFlow<BridgeMessage> get() = _messages
    val events: SharedFlow<BrowserEvent> get() = _events
    private val _messages = MutableSharedFlow<BridgeMessage>(extraBufferCapacity = 256)
    private val _events = MutableSharedFlow<BrowserEvent>(extraBufferCapacity = 64)

    open fun load(html: String) = out("load", "html" to JsonPrimitive(html))
    open fun eval(script: String) = out("eval", "script" to JsonPrimitive(script))
    open fun close() = out("close")

    private fun out(op: String, vararg fields: Pair<String, JsonPrimitive>) =
        send(JsonObject(mapOf("event" to JsonPrimitive("host"), "op" to JsonPrimitive(op)) + fields))

    /** An event relayed by the UI process (the runner's JSON, decoded). */
    fun onHostEvent(event: Map<*, *>) {
        when (event["type"]) {
            "ready" -> _events.tryEmit(BrowserEvent.Ready(event["userAgent"] as? String ?: ""))
            "error" -> _events.tryEmit(
                BrowserEvent.Failed(event["stage"] as? String ?: "", event["message"] as? String ?: ""),
            )
            "dead" -> _events.tryEmit(BrowserEvent.Dead)
            "message" -> {
                val message = event["message"] as? Map<*, *> ?: return
                val name = message["name"] as? String ?: return
                val args = (message["args"] as? List<*>).orEmpty().map { it?.toString().orEmpty() }
                _messages.tryEmit(BridgeMessage(name, args))
            }
        }
    }
}
