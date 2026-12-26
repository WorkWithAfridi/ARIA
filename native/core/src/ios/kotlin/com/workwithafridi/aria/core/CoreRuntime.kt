package com.workwithafridi.aria.core

import io.ktor.client.HttpClient
import io.ktor.client.engine.darwin.Darwin
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.IO
import platform.Foundation.NSDate
import platform.Foundation.NSRecursiveLock
import platform.Foundation.NSUUID
import platform.Foundation.timeIntervalSince1970

// The Kotlin/Native (iOS) side of what the shared core needs from its runtime.
// Same declarations as native/core/src/jvm/kotlin/.../CoreRuntime.kt.

internal fun coreHttpClient(): HttpClient = HttpClient(Darwin)

internal val coreIoDispatcher: CoroutineDispatcher = Dispatchers.IO

internal fun nowMillis(): Long = (NSDate().timeIntervalSince1970 * 1000.0).toLong()

internal fun newToken(): String = NSUUID().UUIDString()

/** A map that many coroutines read and write at once. */
internal class ConcurrentTable<K : Any, V : Any> {
    private val lock = NSRecursiveLock()
    private val map = HashMap<K, V>()
    private inline fun <T> locked(block: () -> T): T {
        lock.lock()
        try { return block() } finally { lock.unlock() }
    }
    operator fun get(key: K): V? = locked { map[key] }
    operator fun set(key: K, value: V) = locked { map[key] = value }
    fun remove(key: K): V? = locked { map.remove(key) }
    /** Removes [key] only while it still maps to [value]. */
    fun remove(key: K, value: V): Boolean = locked {
        if (map[key] == value) { map.remove(key); true } else false
    }
    fun removeKeysIf(predicate: (K) -> Boolean) = locked { map.keys.removeAll(predicate); Unit }
}

/** NewPipeExtractor is Java and does not run under Kotlin/Native. */
internal fun coreStreamEngine(name: String): CoreStreamEngine? = null
