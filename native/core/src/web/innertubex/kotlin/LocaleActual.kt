package com.metrolist.innertubex.models

import kotlinx.browser.window

internal actual fun defaultYouTubeLocale(): YouTubeLocale {
    val tag = window.navigator.language.ifBlank { "en-US" }
    return YouTubeLocale(
        gl = tag.split('-').drop(1).lastOrNull { it.length == 2 }.orEmpty().uppercase(),
        hl = tag,
    )
}
