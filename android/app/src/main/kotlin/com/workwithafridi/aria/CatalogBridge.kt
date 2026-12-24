package com.workwithafridi.aria

import android.content.Context
import com.metrolist.innertubex.cipher.PlayerConfigRepository
import com.metrolist.innertubex.extraction.TokenProvider
import com.metrolist.innertubex.sabr.SabrBootstrap
import com.workwithafridi.aria.provider.AndroidTokenProvider
import com.workwithafridi.aria.core.CoreCall
import com.workwithafridi.aria.core.CorePlatform
import com.workwithafridi.aria.core.CoreResult
import com.workwithafridi.aria.core.AriaCore
import com.workwithafridi.aria.sabr.AriaSabrResources
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers

/**
 * Android adapter for [AriaCore]: the `aria/catalog` channel. All
 * provider logic lives in the shared core (`native/core`); keep this file thin.
 */
internal class CatalogBridge(context: Context, engine: FlutterEngine) : AutoCloseable {
    private val core = AriaCore(AndroidCorePlatform(context.applicationContext))
    private val channel = MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)

    init {
        channel.setMethodCallHandler { call, result ->
            core.handle(
                CoreCall(call.method, call.arguments),
                object : CoreResult {
                    override fun success(value: Any?) = result.success(value)
                    override fun error(code: String, message: String?, details: Any?) =
                        result.error(code, message, details)
                    override fun notImplemented() = result.notImplemented()
                },
            )
        }
    }

    override fun close() {
        channel.setMethodCallHandler(null)
        core.close()
    }

    private companion object {
        const val CHANNEL = "aria/catalog"
    }
}

private class AndroidCorePlatform(private val context: Context) : CorePlatform {
    override val playerConfigRepository: PlayerConfigRepository = AriaPlayerConfigRepository(context)
    override val tokenProvider: TokenProvider = AndroidTokenProvider(context)
    override val callbackDispatcher: CoroutineDispatcher = Dispatchers.Main
    override val supportsSabr = true

    override fun registerSabr(bootstrap: SabrBootstrap): String =
        "aria-sabr://${AriaSabrResources.register(context, bootstrap)}"
}

private class AriaPlayerConfigRepository(context: Context) : PlayerConfigRepository {
    private val preferences =
        context.getSharedPreferences("aria.metrolist.player-config", Context.MODE_PRIVATE)

    override val enabled: Boolean = true
    override val sourceUrl: String = DEFAULT_SOURCE_URL
    override val defaultSourceUrl: String = DEFAULT_SOURCE_URL

    override var cachedJson: String
        get() = preferences.getString(KEY_JSON, "").orEmpty()
        set(value) {
            preferences.edit().putString(KEY_JSON, value).apply()
        }

    override var cachedAtMs: Long
        get() = preferences.getLong(KEY_FETCHED_AT, 0L)
        set(value) {
            preferences.edit().putLong(KEY_FETCHED_AT, value).apply()
        }

    override var cachedSourceUrl: String
        get() = preferences.getString(KEY_SOURCE_URL, "").orEmpty()
        set(value) {
            preferences.edit().putString(KEY_SOURCE_URL, value).apply()
        }

    override var cachedEtag: String
        get() = preferences.getString(KEY_ETAG, "").orEmpty()
        set(value) {
            preferences.edit().putString(KEY_ETAG, value).apply()
        }

    private companion object {
        const val DEFAULT_SOURCE_URL =
            "https://raw.githubusercontent.com/MetrolistGroup/faraday/master/registry/player_configs.json"
        const val KEY_JSON = "json"
        const val KEY_FETCHED_AT = "fetched_at"
        const val KEY_SOURCE_URL = "source_url"
        const val KEY_ETAG = "etag"
    }
}
