package com.workwithafridi.stillwave.core

import com.metrolist.innertubex.pages.ArtistRef
import kotlin.test.Test
import kotlin.test.assertEquals

class CreditedArtistsTest {
    private fun names(vararg artists: ArtistRef) = creditedArtists(artists.toList()).map { it.name }

    @Test
    fun dropsAPlayCountFiledAsAnArtist() {
        assertEquals(emptyList(), names(ArtistRef("2.2bn plays", null)))
        assertEquals(emptyList(), names(ArtistRef("2.2B plays", null)))
        assertEquals(emptyList(), names(ArtistRef("1,234,567 views", null)))
    }

    @Test
    fun keepsRealArtists() {
        assertEquals(
            listOf("Juice WRLD", "YoungBoy Never Broke Again"),
            names(ArtistRef("Juice WRLD", "UC1"), ArtistRef("YoungBoy Never Broke Again", "UC2")),
        )
        // A linked artist is never a count, whatever the name says.
        assertEquals(listOf("50 Plays"), names(ArtistRef("50 Plays", "UC3")))
        // Unlinked names without a count stay.
        assertEquals(listOf("Tungevaag & Raaban"), names(ArtistRef("Tungevaag & Raaban", null)))
    }

    @Test
    fun keepsArtistsBesideACount() {
        assertEquals(listOf("Juice WRLD"), names(ArtistRef("Juice WRLD", "UC1"), ArtistRef("2.2bn plays", null)))
    }
}
