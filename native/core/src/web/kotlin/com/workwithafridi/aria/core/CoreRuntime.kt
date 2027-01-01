package com.workwithafridi.aria.core

import io.ktor.client.HttpClient
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlin.js.Date
import kotlin.uuid.ExperimentalUuidApi
import kotlin.uuid.Uuid

// The browser side of what the shared core needs from its runtime.
// Same declarations as the jvm and ios CoreRuntime.kt.

internal fun coreHttpClient(): HttpClient = HttpClient(PageEngine())

internal val coreIoDispatcher: CoroutineDispatcher = Dispatchers.Default

internal fun nowMillis(): Long = Date.now().toLong()

@OptIn(ExperimentalUuidApi::class)
internal fun newToken(): String = Uuid.random().toString()

/** A page has one thread, so a plain map is enough. */
internal class ConcurrentTable<K : Any, V : Any> {
    private val map = HashMap<K, V>()
    operator fun get(key: K): V? = map[key]
    operator fun set(key: K, value: V) { map[key] = value }
    fun remove(key: K): V? = map.remove(key)
    /** Removes [key] only while it still maps to [value]. */
    fun remove(key: K, value: V): Boolean =
        if (map[key] == value) { map.remove(key); true } else false
    fun removeKeysIf(predicate: (K) -> Boolean) { map.keys.removeAll(predicate) }
}

/** NewPipeExtractor is Java and does not run in a browser. */
internal fun coreStreamEngine(name: String): CoreStreamEngine? = null
