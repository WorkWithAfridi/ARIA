package com.workwithafridi.aria.core

import io.ktor.client.HttpClient
import io.ktor.client.engine.okhttp.OkHttp
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap

// The JVM side (Android and the desktop sidecar) of what the shared core needs
// from its runtime. native/core/src/ios/kotlin has the same declarations for
// Kotlin/Native; keep the two files in step.

internal fun coreHttpClient(): HttpClient = HttpClient(OkHttp)

internal val coreIoDispatcher: CoroutineDispatcher = Dispatchers.IO

internal fun nowMillis(): Long = System.currentTimeMillis()

internal fun newToken(): String = UUID.randomUUID().toString()

/** A map that many coroutines read and write at once. */
internal class ConcurrentTable<K : Any, V : Any> {
    private val map = ConcurrentHashMap<K, V>()
    operator fun get(key: K): V? = map[key]
    operator fun set(key: K, value: V) { map[key] = value }
    fun remove(key: K): V? = map.remove(key)
    /** Removes [key] only while it still maps to [value]. */
    fun remove(key: K, value: V): Boolean = map.remove(key, value)
    fun removeKeysIf(predicate: (K) -> Boolean) { map.keys.removeIf(predicate) }
}

/** The extractors this runtime adds to InnerTubeX: NewPipeExtractor. */
internal fun coreStreamEngine(name: String): CoreStreamEngine? =
    if (name == "newpipe") NewPipeEngine else null
