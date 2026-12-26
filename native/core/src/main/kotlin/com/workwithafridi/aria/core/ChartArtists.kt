package com.workwithafridi.aria.core

import kotlin.io.encoding.Base64
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonPrimitive

/** One artist from the YouTube Music charts' "Top artists" shelf. */
internal data class ChartArtist(val id: String, val name: String, val artworkUrl: String?, val subtitle: String?)

/** A country the charts page offers, by ISO code ("ZZ" is Global). */
internal data class ChartCountry(val code: String, val name: String)

internal data class ChartArtistsPage(val artists: List<ChartArtist>, val countries: List<ChartCountry>)

/**
 * Reads a `browse` response for `FEmusic_charts`: the "Top artists" shelf and the
 * country menu. Missing parts come back empty; nothing is invented.
 */
internal fun parseChartArtists(root: JsonObject): ChartArtistsPage {
    val artists = ArrayList<ChartArtist>()
    val countries = ArrayList<ChartCountry>()
    fun walk(element: JsonElement, depth: Int) {
        if (depth > 40) return
        when (element) {
            is JsonObject -> {
                (element["musicCarouselShelfRenderer"] as? JsonObject)?.let { shelf ->
                    if (shelf.isArtistShelf()) {
                        (shelf["contents"] as? JsonArray).orEmpty().mapNotNullTo(artists) { item ->
                            ((item as? JsonObject)?.get("musicResponsiveListItemRenderer") as? JsonObject)?.toChartArtist()
                        }
                        return
                    }
                }
                (element["musicMultiSelectMenuItemRenderer"] as? JsonObject)?.let { option ->
                    option.toChartCountry()?.let(countries::add)
                    return
                }
                element.values.forEach { walk(it, depth + 1) }
            }
            is JsonArray -> element.forEach { walk(it, depth + 1) }
            else -> Unit
        }
    }
    walk(root, 0)
    return ChartArtistsPage(artists.distinctBy { it.id }, countries.distinctBy { it.code })
}

private fun JsonObject.isArtistShelf(): Boolean {
    val title = path("header", "musicCarouselShelfBasicHeaderRenderer", "title").runsText()
    if (title.contains("artist", ignoreCase = true)) return true
    // A title in another language: recognise the shelf by its artist links.
    val first = ((this["contents"] as? JsonArray)?.firstOrNull() as? JsonObject)
        ?.get("musicResponsiveListItemRenderer") as? JsonObject
    return first?.path("navigationEndpoint", "browseEndpoint", "browseEndpointContextSupportedConfigs",
        "browseEndpointContextMusicConfig", "pageType")?.string() == "MUSIC_PAGE_TYPE_ARTIST"
}

private fun JsonObject.toChartArtist(): ChartArtist? {
    val id = path("navigationEndpoint", "browseEndpoint", "browseId")?.string()?.takeIf { it.isNotBlank() } ?: return null
    val columns = (this["flexColumns"] as? JsonArray).orEmpty()
    fun column(index: Int) = (columns.getOrNull(index) as? JsonObject)
        ?.path("musicResponsiveListItemFlexColumnRenderer", "text")?.runsText().orEmpty().trim()
    val name = column(0).takeIf { it.isNotEmpty() } ?: return null
    val thumbnails = (path("thumbnail", "musicThumbnailRenderer", "thumbnail", "thumbnails") as? JsonArray).orEmpty()
    val url = (thumbnails.lastOrNull() as? JsonObject)?.get("url")?.string()
        ?.replace(Regex("=w\\d+-h\\d+.*$"), "=s0")
    return ChartArtist(id, name, url, column(1).takeIf { it.isNotEmpty() })
}

private val countryKey = Regex("country_menu_\\d+([A-Z]{2})")

private fun JsonObject.toChartCountry(): ChartCountry? {
    val name = path("title").runsText().trim().takeIf { it.isNotEmpty() } ?: return null
    val key = this["formItemEntityKey"]?.string() ?: return null
    val decoded = runCatching {
        val raw = key.replace("%3D", "=").replace("%2B", "+").replace("%2F", "/")
        Base64.decode(raw).decodeToString()
    }.getOrNull() ?: return null
    val code = countryKey.find(decoded)?.groupValues?.get(1) ?: return null
    return ChartCountry(code, name)
}

private fun JsonElement?.path(vararg keys: String): JsonElement? {
    var current = this
    for (key in keys) current = (current as? JsonObject)?.get(key) ?: return null
    return current
}

private fun JsonObject.path(vararg keys: String): JsonElement? = (this as JsonElement).path(*keys)

private fun JsonElement?.runsText(): String =
    ((this as? JsonObject)?.get("runs") as? JsonArray).orEmpty()
        .joinToString("") { ((it as? JsonObject)?.get("text"))?.string().orEmpty() }

private fun JsonElement.string(): String? = runCatching { jsonPrimitive.contentOrNull }.getOrNull()
