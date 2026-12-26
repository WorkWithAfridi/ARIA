package com.workwithafridi.aria.core

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class ChartArtistsTest {
    // Trimmed from a live `FEmusic_charts` response (2026-12-26).
    private val response = """
    {"contents":{"singleColumnBrowseResultsRenderer":{"tabs":[{"tabRenderer":{"content":{"sectionListRenderer":{"contents":[
      {"musicShelfRenderer":{"subheaders":[{"musicSideAlignedItemRenderer":{"startItems":[{"musicSortFilterButtonRenderer":{"menu":{"musicMultiSelectMenuRenderer":{"options":[
        {"musicMultiSelectMenuItemRenderer":{"title":{"runs":[{"text":"Global"}]},"formItemEntityKey":"EidleHBsb3JlX2NoYXJ0c19jb3VudHJ5X21lbnVfMzE2NzY2NTY3WlogkQEoAQ%3D%3D"}},
        {"musicMenuItemDividerRenderer":{"hack":true}},
        {"musicMultiSelectMenuItemRenderer":{"title":{"runs":[{"text":"Argentina"}]},"formItemEntityKey":"EidleHBsb3JlX2NoYXJ0c19jb3VudHJ5X21lbnVfMzE2NzY2NTY3QVIgkQEoAQ%3D%3D"}}
      ]}}}}]}}]}},
      {"musicCarouselShelfRenderer":{"header":{"musicCarouselShelfBasicHeaderRenderer":{"title":{"runs":[{"text":"Video charts"}]}}},"contents":[
        {"musicTwoRowItemRenderer":{"title":{"runs":[{"text":"Daily Top Music Videos - Global"}]}}}
      ]}},
      {"musicCarouselShelfRenderer":{"header":{"musicCarouselShelfBasicHeaderRenderer":{"title":{"runs":[{"text":"Top artists"}]}}},"contents":[
        {"musicResponsiveListItemRenderer":{
          "thumbnail":{"musicThumbnailRenderer":{"thumbnail":{"thumbnails":[{"url":"https://lh3.googleusercontent.com/a=w60-h60-p-l90-rj"},{"url":"https://lh3.googleusercontent.com/a=w120-h120-p-l90-rj"}]}}},
          "flexColumns":[{"musicResponsiveListItemFlexColumnRenderer":{"text":{"runs":[{"text":"Alka Yagnik"}]}}},{"musicResponsiveListItemFlexColumnRenderer":{"text":{"runs":[{"text":"2.38M subscribers"}]}}}],
          "navigationEndpoint":{"browseEndpoint":{"browseId":"UCptBkLZ6XRxoyn8SkUMc_Iw"}}}},
        {"musicResponsiveListItemRenderer":{
          "flexColumns":[{"musicResponsiveListItemFlexColumnRenderer":{"text":{"runs":[{"text":"No Portrait"}]}}}],
          "navigationEndpoint":{"browseEndpoint":{"browseId":"UC2"}}}},
        {"musicResponsiveListItemRenderer":{
          "flexColumns":[{"musicResponsiveListItemFlexColumnRenderer":{"text":{"runs":[{"text":"No link"}]}}}]}}
      ]}}
    ]}}}}]}}}
    """.trimIndent()

    @Test
    fun readsTheTopArtistsShelfAndTheCountryMenu() {
        val page = parseChartArtists(Json.parseToJsonElement(response).jsonObject)
        assertEquals(listOf("Alka Yagnik", "No Portrait"), page.artists.map { it.name })
        val first = page.artists.first()
        assertEquals("UCptBkLZ6XRxoyn8SkUMc_Iw", first.id)
        assertEquals("https://lh3.googleusercontent.com/a=s0", first.artworkUrl)
        assertEquals("2.38M subscribers", first.subtitle)
        assertNull(page.artists[1].artworkUrl)
        assertEquals(listOf(ChartCountry("ZZ", "Global"), ChartCountry("AR", "Argentina")), page.countries)
    }

    @Test
    fun anEmptyResponseGivesNothing() {
        val page = parseChartArtists(Json.parseToJsonElement("{}").jsonObject)
        assertEquals(emptyList(), page.artists)
        assertEquals(emptyList(), page.countries)
    }
}
