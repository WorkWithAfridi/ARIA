package com.workwithafridi.stillwave.desktop

import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.yield
import kotlinx.serialization.json.JsonObject
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** A browser that fails the moment a page is loaded, like a machine without WebView2. */
private class BrokenBrowser : DesktopBrowser({ _: JsonObject -> }) {
    var loads = 0
    override fun load(html: String) {
        loads++
        onHostEvent(mapOf("type" to "error", "stage" to "environment", "message" to "0x80070002"))
    }
    override fun eval(script: String) {}
    override fun close() {}
}

class DesktopTokenProviderTest {
    @Test
    fun `a missing WebView2 gives no token and a cooldown, not an exception`() = runBlocking {
        val browser = BrokenBrowser()
        val provider = DesktopTokenProvider(browser)
        assertNull(provider.getPoToken("video", "visitor", null))
        assertEquals(1, browser.loads)
        // The second call inside the cooldown must not start the browser again.
        assertNull(provider.getPoToken("other", "visitor", null))
        assertEquals(1, browser.loads)
        assertNull(provider.peekCachedPoToken("video", "visitor", null))
    }

    @Test
    fun `bridge calls from the page are delivered by name and arguments`() = runBlocking {
        val sent = mutableListOf<JsonObject>()
        val browser = DesktopBrowser { sent.add(it) }
        val seen = mutableListOf<BridgeMessage>()
        val job = launch(start = CoroutineStart.UNDISPATCHED) { browser.messages.collect { seen.add(it) } }
        browser.onHostEvent(
            mapOf("type" to "message", "message" to mapOf("name" to "onTokenResult", "args" to listOf("7", "1,2,3"))),
        )
        browser.load("<html></html>")
        yield()
        job.cancel()
        assertEquals(listOf(BridgeMessage("onTokenResult", listOf("7", "1,2,3"))), seen)
        assertTrue(sent.single().toString().contains("\"op\":\"load\""))
    }
}
