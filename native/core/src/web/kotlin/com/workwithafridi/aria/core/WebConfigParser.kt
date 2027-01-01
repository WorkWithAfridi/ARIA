package com.workwithafridi.aria.core

import com.metrolist.innertubex.InnerTube
import com.metrolist.innertubex.extraction.PlayerConfig
import com.metrolist.innertubex.extraction.YtConfigParser

/**
 * The visitor ID without the watch page, which a browser may not read. The
 * player script is not readable either, so there is no player URL or signature
 * timestamp, and only the clients that hand out plain URLs can play.
 */
internal class WebConfigParser(private val innerTube: InnerTube) : YtConfigParser {
    override suspend fun fetchConfig(videoId: String, useLoginCookies: Boolean) = PlayerConfig(
        playerUrl = "",
        signatureTimestamp = null,
        visitorData = innerTube.visitorData ?: innerTube.fetchFreshVisitorData(),
        clientVersion = null,
    )
}
