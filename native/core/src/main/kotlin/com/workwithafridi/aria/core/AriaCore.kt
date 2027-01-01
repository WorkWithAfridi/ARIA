package com.workwithafridi.aria.core

import com.metrolist.innertubex.InnerTube
import com.metrolist.innertubex.cipher.PlayerConfigRepository
import com.metrolist.innertubex.cipher.RemotePlayerConfigStore
import com.metrolist.innertubex.cipher.YouTubeCipherService
import com.metrolist.innertubex.extraction.AudioQuality
import com.metrolist.innertubex.extraction.ContentHints
import com.metrolist.innertubex.extraction.InnerTubeExtractor
import com.metrolist.innertubex.extraction.ExtractedStream
import com.metrolist.innertubex.extraction.YtConfigParserImpl
import com.metrolist.innertubex.extraction.strategy.ClientFailureKind
import com.metrolist.innertubex.extraction.strategy.ClientHealthMonitor
import com.metrolist.innertubex.extraction.strategy.ClientHealthScope
import com.metrolist.innertubex.extraction.strategy.ContentAwareFallbackStrategy
import com.metrolist.innertubex.extraction.strategy.PlaybackClientCatalog
import com.metrolist.innertubex.pages.AlbumItem
import com.metrolist.innertubex.pages.ArtistItem
import com.metrolist.innertubex.pages.ArtistRef
import com.metrolist.innertubex.pages.BrowseLink
import com.metrolist.innertubex.pages.EpisodeItem
import com.metrolist.innertubex.pages.PlaylistItem
import com.metrolist.innertubex.pages.PageContinuation
import com.metrolist.innertubex.pages.PodcastItem
import com.metrolist.innertubex.pages.SearchFilter
import com.metrolist.innertubex.pages.SongItem
import com.metrolist.innertubex.pages.YTItem
import com.metrolist.innertubex.models.YouTubeClient
import com.metrolist.innertubex.pages.Section
import com.metrolist.innertubex.pages.browsePage
import com.metrolist.innertubex.pages.charts
import com.metrolist.innertubex.pages.home
import com.metrolist.innertubex.pages.moodsAndGenres
import com.metrolist.innertubex.pages.watchQueue
import com.metrolist.innertubex.pages.searchPage
import com.metrolist.innertubex.pages.albumPage
import com.metrolist.innertubex.pages.artistPage
import com.metrolist.innertubex.pages.playlistPage
import com.metrolist.innertubex.pages.moreItems
import com.metrolist.innertubex.pages.moreQueue
import com.metrolist.innertubex.pages.moreSearchResults
import io.ktor.client.HttpClient
import io.ktor.client.statement.bodyAsText
import io.ktor.client.request.header
import io.ktor.client.request.post
import io.ktor.client.request.setBody
import io.ktor.http.ContentType
import io.ktor.http.content.TextContent
import io.ktor.http.isSuccess
import kotlinx.serialization.json.add
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonArray
import kotlinx.serialization.json.putJsonObject
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.coroutines.coroutineScope
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.contentOrNull

/**
 * The provider logic shared by Android (through a MethodChannel adapter) and
 * Windows (through the sidecar process). It must not import `android.*` or
 * `io.flutter.*`; platform pieces come from [CorePlatform].
 */
class AriaCore(private val platform: CorePlatform) : AutoCloseable {
    private val httpClient = coreHttpClient()
    private val innerTube = InnerTube(httpClient)
    private val playerConfigRepository = platform.playerConfigRepository
    private val playerConfigStore =
        RemotePlayerConfigStore(
            httpClient = httpClient,
            repository = playerConfigRepository,
        )
    private val cipherService = YouTubeCipherService(httpClient, playerConfigStore)
    private val tokenProvider = platform.tokenProvider
    private val healthMonitor = AriaClientHealthMonitor()
    private val extractor =
        InnerTubeExtractor(
            configParser =
                platform.configParser(httpClient, innerTube) ?: YtConfigParserImpl(
                    httpClient = httpClient,
                    innerTube = innerTube,
                    remotePlayerConfigStore = playerConfigStore,
                    cipherService = cipherService,
                ),
            cipherService = cipherService,
            innerTube = innerTube,
            fallbackStrategy = ContentAwareFallbackStrategy(healthMonitor),
            tokenProvider = tokenProvider,
            clientHealthMonitor = healthMonitor,
        )
    private val scope = CoroutineScope(SupervisorJob() + coreIoDispatcher)
    private val resolvedStreams = ConcurrentTable<StreamCacheKey, CachedStream>()
    private val collectionCursors = ConcurrentTable<String, MutableList<PageContinuation>>()
    private val allSearchCursors = ConcurrentTable<String, List<Pair<String, PageContinuation>>>()
    private val searchCursors = ConcurrentTable<String, PageContinuation>()
    private val searchCursorCategories = ConcurrentTable<String, String>()

    /** Handles one call. Replies through [result], possibly later. */
    fun handle(call: CoreCall, result: CoreResult) {
        when (call.method) {
            "search" -> {
                val query = call.argument<String>("query")?.trim().orEmpty()
                val category = call.argument<String>("category")?.trim().orEmpty()
                if (query.isEmpty()) {
                    result.success(emptyList<Map<String, Any?>>())
                } else {
                    launch(result) {
                        val filter = when (category.lowercase()) {
                            "albums" -> SearchFilter.ALBUMS
                            "artists" -> SearchFilter.ARTISTS
                            "playlists" -> SearchFilter.FEATURED_PLAYLISTS
                            else -> SearchFilter.SONGS
                        }
                        val page = innerTube.searchPage(query, filter)
                        when (filter) {
                            SearchFilter.ALBUMS -> page.items.filterIsInstance<AlbumItem>().take(12).flatMap { album ->
                                runCatching { innerTube.albumPage(album.id)?.songs.orEmpty() }.getOrDefault(emptyList())
                            }.distinctBy { it.id }.map { it.toMap() }
                            SearchFilter.ARTISTS -> page.items.filterIsInstance<ArtistItem>().take(8).flatMap { artist ->
                                runCatching {
                                    innerTube.artistPage(artist.id)?.sections.orEmpty().flatMap { section ->
                                        section.items.filterIsInstance<SongItem>()
                                    }
                                }.getOrDefault(emptyList())
                            }.distinctBy { it.id }.map { it.toMap() }
                            SearchFilter.FEATURED_PLAYLISTS, SearchFilter.COMMUNITY_PLAYLISTS -> page.items.filterIsInstance<PlaylistItem>().take(8).flatMap { playlist ->
                                runCatching {
                                    innerTube.playlistPage(playlist.playlistId ?: playlist.id)?.items?.items.orEmpty()
                                        .filterIsInstance<SongItem>()
                                        .map { song ->
                                            song.toMap() + mapOf(
                                                "providerPlaylistId" to (playlist.playlistId ?: playlist.id),
                                                "providerPlaylistName" to playlist.title,
                                            )
                                        }
                                }.getOrDefault(emptyList())
                            }.distinctBy { it["videoId"] }
                            else -> page.items.filterIsInstance<SongItem>().map { it.toMap() }
                        }
                    }
                }
            }

            "searchTyped" -> {
                val query = call.argument<String>("query")?.trim().orEmpty()
                val category = call.argument<String>("category")?.trim().orEmpty()
                if (query.isEmpty()) {
                    result.success(mapOf("items" to emptyList<Map<String, Any?>>(), "nextPageToken" to null))
                } else {
                    launch(result) {
                        if (category.equals("all", ignoreCase = true)) {
                            // The provider's unfiltered "All" page lacks songs and albums in
                            // this library version, so each category is searched separately.
                            val filters = listOf(
                                SearchFilter.SONGS, SearchFilter.VIDEOS, SearchFilter.ALBUMS,
                                SearchFilter.ARTISTS, SearchFilter.FEATURED_PLAYLISTS,
                                SearchFilter.COMMUNITY_PLAYLISTS, SearchFilter.PODCASTS,
                                SearchFilter.EPISODES, SearchFilter.PROFILES,
                            )
                            val pages = coroutineScope {
                                filters.map { filter -> async { filter to innerTube.searchPage(query, filter) } }.awaitAll()
                            }
                            val items = pages.flatMap { (filter, page) ->
                                val title = when (filter) {
                                    SearchFilter.SONGS -> "Songs"
                                    SearchFilter.VIDEOS -> "Videos"
                                    SearchFilter.ALBUMS -> "Albums"
                                    SearchFilter.ARTISTS -> "Artists"
                                    SearchFilter.FEATURED_PLAYLISTS -> "Playlists"
                                    SearchFilter.COMMUNITY_PLAYLISTS -> "Community Playlists"
                                    SearchFilter.PODCASTS -> "Podcasts"
                                    SearchFilter.EPISODES -> "Episodes"
                                    SearchFilter.PROFILES -> "Profiles"
                                }
                                page.sections.flatMap { section ->
                                    section.items.map { item -> item.toMap() + mapOf(
                                        "searchCategory" to title,
                                        "sectionTitle" to title,
                                    ) }
                                }.ifEmpty {
                                    page.items.map { item -> item.toMap() + mapOf(
                                        "searchCategory" to title,
                                        "sectionTitle" to title,
                                    ) }
                                }
                            }
                            val continuations = pages.mapNotNull { (filter, page) ->
                                page.continuation?.let { filter.name to it }
                            }
                            val token = if (continuations.isEmpty()) null else newToken().also {
                                allSearchCursors[it] = continuations
                            }
                            mapOf("items" to items, "nextPageToken" to token)
                        } else {
                            val filter = when (category.lowercase()) {
                                "albums" -> SearchFilter.ALBUMS
                                "artists" -> SearchFilter.ARTISTS
                                "playlists" -> SearchFilter.FEATURED_PLAYLISTS
                                "community playlists" -> SearchFilter.COMMUNITY_PLAYLISTS
                                "videos" -> SearchFilter.VIDEOS
                                "podcasts" -> SearchFilter.PODCASTS
                                "episodes" -> SearchFilter.EPISODES
                                "profiles" -> SearchFilter.PROFILES
                                else -> SearchFilter.SONGS
                            }
                            val page = innerTube.searchPage(query, filter)
                            val nextPageToken = page.continuation?.let { continuation ->
                                newToken().also {
                                    searchCursors[it] = continuation
                                    searchCursorCategories[it] = category
                                }
                            }
                            mapOf(
                                "items" to page.sections.flatMap { section ->
                                    section.items.map { item -> item.toMap() + mapOf(
                                        "searchCategory" to category,
                                        "sectionTitle" to section.title.orEmpty(),
                                    ) }
                                }.ifEmpty {
                                    page.items.map { item -> item.toMap() + mapOf("searchCategory" to category) }
                                },
                                "nextPageToken" to nextPageToken,
                            )
                        }
                    }
                }
            }

            "searchMore" -> {
                val token = call.argument<String>("pageToken").orEmpty()
                val bundle = allSearchCursors[token]
                val continuation = searchCursors[token]
                val category = searchCursorCategories[token].orEmpty()
                launch(result) {
                    if (bundle != null) {
                        val pages = coroutineScope {
                            bundle.map { (category, cursor) -> async { category to innerTube.moreSearchResults(cursor) } }.awaitAll()
                        }
                        val next = pages.mapNotNull { (category, page) -> page.continuation?.let { category to it } }
                        val nextToken = if (next.isEmpty()) null else newToken().also { allSearchCursors[it] = next }
                        allSearchCursors.remove(token)
                        mapOf("items" to pages.flatMap { (category, page) -> page.items.map { it.toMap() + mapOf("searchCategory" to category) } }, "nextPageToken" to nextToken)
                    } else if (continuation != null) {
                        val page = innerTube.moreSearchResults(continuation)
                        val nextPageToken = page.continuation?.let { next ->
                            newToken().also {
                                searchCursors[it] = next
                                searchCursorCategories[it] = category
                            }
                        }
                        searchCursors.remove(token)
                        searchCursorCategories.remove(token)
                        mapOf("items" to page.items.map { it.toMap() + mapOf("searchCategory" to category) }, "nextPageToken" to nextPageToken)
                    } else mapOf("items" to emptyList<Map<String, Any?>>(), "nextPageToken" to null)
                }
            }

            "suggestions" -> {
                val query = call.argument<String>("query")?.trim().orEmpty()
                if (query.length < 2) {
                    result.success(mapOf("queries" to emptyList<String>(), "tracks" to emptyList<Map<String, Any?>>()))
                } else {
                    launch(result) {
                        val response = innerTube.getSearchSuggestions(YouTubeClient.WEB_REMIX, query, false)
                        val root = Json.parseToJsonElement(response.bodyAsText()).jsonObject
                        val sections = root["contents"]?.jsonArray.orEmpty()
                        val queries = sections.getOrNull(0)?.jsonObject
                            ?.get("searchSuggestionsSectionRenderer")?.jsonObject
                            ?.get("contents")?.jsonArray.orEmpty().mapNotNull { item ->
                                item.jsonObject["searchSuggestionRenderer"]?.jsonObject
                                    ?.get("suggestion")?.jsonObject?.get("runs")?.jsonArray
                                    ?.joinToString("") { run -> run.jsonObject["text"]?.jsonPrimitive?.contentOrNull.orEmpty() }
                                    ?.takeIf { it.isNotBlank() }
                            }.take(8)
                        // Metrolist pairs query completions with related recommended items.
                        val related = sections.getOrNull(1)?.jsonObject
                            ?.get("searchSuggestionsSectionRenderer")?.jsonObject
                            ?.get("contents")?.jsonArray.orEmpty()
                            .mapNotNull(::suggestionSongMap).take(6)
                        mapOf("queries" to queries, "tracks" to related)
                    }
                }
            }

            "home" -> {
                val chip = call.argument<String>("chip")?.takeIf { it.isNotBlank() }
                launch(result) { if (chip == null) loadHome() else loadHomeChip(chip) }
            }

            "radio" -> {
                val videoId = call.argument<String>("videoId").orEmpty()
                val token = call.argument<String>("pageToken")
                launch(result) {
                    if (token != null) {
                        val cursors = collectionCursors[token] ?: error("Recommendation page expired")
                        // A radio is a watch queue: it continues through `next`, not `browse`.
                        val playlistId = videoId.takeIf { it.isNotBlank() }?.let { "RDAMVM$it" }
                        val pages = cursors.map { innerTube.moreQueue(it, playlistId) }
                        val output = collectionResult("", "", "", null,
                            pages.flatMap { it.items }.filter { it.id != videoId },
                            pages.mapNotNull { it.continuation })
                        collectionCursors.remove(token)
                        output
                    } else {
                        val page = innerTube.watchQueue(videoId, "RDAMVM$videoId")
                        collectionResult("", "", "", null,
                            page.items.items.filter { it.id != videoId },
                            listOfNotNull(page.items.continuation))
                    }
                }
            }

            "relatedTracks" -> {
                val videoId = call.argument<String>("videoId")?.trim().orEmpty()
                if (videoId.isEmpty()) {
                    result.success(emptyList<Map<String, Any?>>())
                } else {
                    launch(result) {
                        // Metrolist's related-song learner starts a radio queue from each
                        // played song. RDAMVM is YouTube Music's seed-radio playlist ID.
                        innerTube.watchQueue(videoId, "RDAMVM$videoId")
                            .items.items
                            .asSequence()
                            .filter { it.id != videoId && it.title.isNotBlank() }
                            .filterNot { it.musicVideoType.orEmpty().contains("podcast", true) }
                            .distinctBy { it.id }
                            .take(30)
                            .map { it.toMap() }
                            .toList()
                    }
                }
            }

            "moods" -> launch(result) { loadMoods() }

            "chartArtists" -> {
                val countries = call.argument<List<Any?>>("countries").orEmpty()
                    .mapNotNull { (it as? String)?.trim()?.uppercase()?.takeIf { code -> code.matches(Regex("[A-Z]{2}")) } }
                    .distinct()
                    .take(10)
                    .ifEmpty { listOf("ZZ") }
                launch(result) { loadChartArtists(countries) }
            }

            "hook" -> {
                val videoId = call.argument<String>("videoId")?.trim().orEmpty()
                if (videoId.isEmpty()) result.success(null) else launch(result) { findHook(videoId) }
            }

            "moodPage" -> {
                val browseId = call.argument<String>("browseId")?.trim().orEmpty()
                val params = call.argument<String>("params")?.takeIf { it.isNotBlank() }
                if (browseId.isEmpty()) {
                    result.success(mapOf("sections" to emptyList<Map<String, Any?>>()))
                } else {
                    launch(result) { loadMoodPage(browseId, params) }
                }
            }

            "relatedPage" -> {
                val videoId = call.argument<String>("videoId")?.trim().orEmpty()
                if (videoId.isEmpty()) {
                    result.success(mapOf("tracks" to emptyList<Map<String, Any?>>(), "sections" to emptyList<Map<String, Any?>>()))
                } else {
                    launch(result) { loadRelatedPage(videoId) }
                }
            }

            "collection" -> {
                val kind = call.argument<String>("kind")?.trim().orEmpty()
                val id = call.argument<String>("id")?.trim().orEmpty()
                val pageToken = call.argument<String>("pageToken")
                if (id.isEmpty()) {
                    result.error("invalid_collection", "A collection ID is required.", null)
                } else {
                    launch(result) {
                        if (pageToken != null) {
                            loadCollectionContinuation(pageToken)
                        } else {
                            loadCollection(kind, id)
                        }
                    }
                }
            }

            "resolve" -> {
                val videoId = call.argument<String>("videoId")?.trim().orEmpty()
                val engineName = call.argument<String>("engine")?.takeIf { it.isNotBlank() } ?: "innertubex"
                val engine = if (engineName == "innertubex") null else coreStreamEngine(engineName)
                if (videoId.isEmpty()) {
                    result.error("invalid_track", "A track ID is required.", null)
                } else if (engineName != "innertubex") {
                    // Another extractor (docs/PROVIDERS.md P2): no InnerTubeX cache or health.
                    if (engine == null) {
                        result.error("engine_unavailable", "The $engineName engine is not available here.", null)
                    } else {
                        launch(result) {
                            val highQuality = call.argument<Boolean>("highQuality") != false
                            val failedUrls = call.argument<List<String>>("failedUrls").orEmpty().toSet()
                            engine.resolve(videoId, highQuality, failedUrls).map { stream ->
                                mapOf(
                                    "url" to platform.wrapDirectStream(stream.url, stream.headers, stream.mimeType),
                                    "headers" to stream.headers,
                                    "container" to stream.mimeType.substringBefore(';').substringAfter('/', "audio"),
                                    "mimeType" to stream.mimeType,
                                    "codec" to stream.codec,
                                    "bitrate" to stream.bitrate,
                                    "expiresAtMillis" to stream.expiresAtMillis,
                                    "clientName" to engineName,
                                    "profileId" to null,
                                    "videoId" to videoId,
                                    "sabr" to false,
                                )
                            }
                        }
                    }
                } else {
                    launch(result) {
                        val highQuality = call.argument<Boolean>("highQuality") != false
                        val explicit = call.argument<Boolean>("explicit")
                        val failedUrls = call.argument<List<String>>("failedUrls").orEmpty().toSet()
                        // Diagnostics only: force SABR-first or one client. Android never sends these.
                        val sabrFirst = call.argument<Boolean>("sabrFirst") == true
                        val clientOverride = call.argument<String>("client")?.takeIf { it.isNotBlank() }
                        val cacheKey = StreamCacheKey(videoId, highQuality, explicit)
                        val now = nowMillis()
                        val cached = resolvedStreams[cacheKey]?.takeIf {
                            !sabrFirst && clientOverride == null &&
                                now + 30_000L < it.expiresAtMillis && it.stream.audioUrl !in failedUrls
                        }
                        val stream =
                            cached?.stream ?: extractor.extract(
                                    videoId = videoId,
                                    hints = ContentHints(
                                        isExplicit = explicit,
                                        wantVideo = false,
                                        sabrFirst = sabrFirst,
                                        playbackClientOverrideId = clientOverride,
                                    ).withStreamCapabilities(allowSabr = platform.supportsSabr),
                                    audioQuality = if (highQuality) AudioQuality.HIGH else AudioQuality.LOW,
                                )?.also { resolved ->
                                    val expiry = resolved.expiresAt?.toEpochMilliseconds() ?: now + DEFAULT_STREAM_TTL_MS
                                    resolvedStreams[cacheKey] = CachedStream(resolved, expiry)
                                } ?: error("No playable stream was returned.")
                        require(stream.audioUrl.isNotBlank() || stream.sabrBootstrap != null) { "No playable audio stream was returned." }
                        stream.toChannelMaps()
                    }
                }
            }

            "reportPlaybackFailure" -> {
                val profileId = call.argument<String>("profileId")
                if (!profileId.isNullOrBlank()) {
                    call.argument<String>("videoId")?.let { videoId ->
                        resolvedStreams.removeKeysIf { it.videoId == videoId }
                    }
                    val clientId = PlaybackClientCatalog.manifestIdFromProfileId(profileId) ?: profileId
                    val kind =
                        if (call.argument<Int>("httpStatus") == 403) {
                            ClientFailureKind.MEDIA_FORBIDDEN
                        } else {
                            ClientFailureKind.MEDIA_FAILURE
                        }
                    healthMonitor.recordFailure(
                        clientId,
                        kind,
                        ClientHealthScope.from(
                            ContentHints(
                                isExplicit = call.argument<Boolean>("explicit"),
                                wantVideo = false,
                            ),
                            authenticated = false,
                        ),
                    )
                }
                result.success(null)
            }

            "reportPlaybackSuccess" -> {
                call.argument<String>("profileId")?.let { profileId ->
                    val clientId = PlaybackClientCatalog.manifestIdFromProfileId(profileId) ?: profileId
                    healthMonitor.recordSuccess(
                        clientId,
                        ClientHealthScope.from(
                            ContentHints(
                                isExplicit = call.argument<Boolean>("explicit"),
                                wantVideo = false,
                            ),
                            authenticated = false,
                        ),
                    )
                }
                result.success(null)
            }

            else -> result.notImplemented()
        }
    }

    /**
     * Where listeners replay a song most ("Most replayed"), from the WEB client's
     * `next` response. Returns the peak start and the length of the hot stretch in
     * milliseconds, or null when YouTube has no heat markers for the video.
     */
    private suspend fun findHook(videoId: String): Map<String, Any?>? {
        val response = innerTube.next(YouTubeClient.WEB, videoId, null, null, null, null, null)
        val root = Json.parseToJsonElement(response.bodyAsText())
        val markers = ArrayList<Triple<Long, Long, Double>>()
        fun walk(element: JsonElement, depth: Int) {
            if (depth > 40) return
            when (element) {
                is JsonObject -> {
                    val start = element["startMillis"] ?: element["timeRangeStartMillis"]
                    val intensity = element["intensityScoreNormalized"] ?: element["heatMarkerIntensityScoreNormalized"]
                    val length = element["durationMillis"] ?: element["markerDurationMillis"]
                    val startMs = (start as? kotlinx.serialization.json.JsonPrimitive)?.contentOrNull?.toLongOrNull()
                    val score = (intensity as? kotlinx.serialization.json.JsonPrimitive)?.contentOrNull?.toDoubleOrNull()
                    if (startMs != null && score != null) {
                        val lengthMs = (length as? kotlinx.serialization.json.JsonPrimitive)?.contentOrNull?.toLongOrNull() ?: 0L
                        markers.add(Triple(startMs, lengthMs, score))
                    } else {
                        element.values.forEach { walk(it, depth + 1) }
                    }
                }
                is kotlinx.serialization.json.JsonArray -> element.forEach { walk(it, depth + 1) }
                else -> Unit
            }
        }
        walk(root, 0)
        if (markers.size < 10) return null
        val sorted = markers.distinctBy { it.first }.sortedBy { it.first }
        val end = sorted.last().first + sorted.last().second
        // The opening seconds are replayed by everyone who restarts the video; skip them.
        val candidates = sorted.filter { it.first >= end * 0.08 && it.first <= end * 0.85 }
        val peak = candidates.maxByOrNull { it.third } ?: return null
        return mapOf("startMs" to peak.first, "durationMs" to end, "score" to peak.third, "markers" to sorted.size)
    }

    private fun launch(result: CoreResult, task: suspend () -> Any?) {
        scope.launch {
            try {
                val value = task()
                withContext(platform.callbackDispatcher) { result.success(value) }
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (error: Exception) {
                withContext(platform.callbackDispatcher) {
                    result.error("metrolist_request_failed", "The request failed.", null)
                }
            }
        }
    }

    private fun suggestionSongMap(element: JsonElement): Map<String, Any?>? = runCatching {
        val renderer = element.jsonObject["musicResponsiveListItemRenderer"]?.jsonObject ?: return null
        val playlistData = renderer["playlistItemData"]?.jsonObject
        val watch = renderer["navigationEndpoint"]?.jsonObject?.get("watchEndpoint")?.jsonObject
        val videoId = playlistData?.get("videoId")?.jsonPrimitive?.contentOrNull
            ?: watch?.get("videoId")?.jsonPrimitive?.contentOrNull
            ?: return null
        val columns = renderer["flexColumns"]?.jsonArray.orEmpty()
        fun columnText(index: Int): String = columns.getOrNull(index)?.jsonObject
            ?.get("musicResponsiveListItemFlexColumnRenderer")?.jsonObject
            ?.get("text")?.jsonObject?.get("runs")?.jsonArray
            ?.joinToString("") { it.jsonObject["text"]?.jsonPrimitive?.contentOrNull.orEmpty() }
            .orEmpty()
        val title = columnText(0).ifBlank { return null }
        val artist = columnText(1).removePrefix("Song · ").ifBlank { "Unknown artist" }
        val artwork = renderer["thumbnail"]?.jsonObject
            ?.get("musicThumbnailRenderer")?.jsonObject
            ?.get("thumbnail")?.jsonObject?.get("thumbnails")?.jsonArray
            ?.lastOrNull()?.jsonObject?.get("url")?.jsonPrimitive?.contentOrNull?.officialArtworkUrl()
        val durationText = renderer["fixedColumns"]?.jsonArray?.firstOrNull()?.jsonObject
            ?.get("musicResponsiveListItemFixedColumnRenderer")?.jsonObject
            ?.get("text")?.jsonObject?.get("runs")?.jsonArray?.firstOrNull()
            ?.jsonObject?.get("text")?.jsonPrimitive?.contentOrNull
        val duration = durationText?.split(":")?.mapNotNull(String::toIntOrNull)
            ?.fold(0) { total, part -> total * 60 + part } ?: 0
        mapOf(
            "kind" to "song",
            "id" to videoId,
            "videoId" to videoId,
            "title" to title,
            "artist" to artist,
            "album" to title,
            "duration" to duration,
            "artworkUrl" to artwork.officialArtworkUrl(),
        )
    }.getOrNull()

    override fun close() {
        scope.launch {
            tokenProvider.close()
            innerTube.close()
            httpClient.close()
            scope.cancel()
        }
    }

    private fun YTItem.toMap(): Map<String, Any?> =
        when (this) {
            is SongItem ->
                mapOf(
                    "kind" to "song",
                    "id" to id,
                    "videoId" to id,
                    "title" to title,
                    "artist" to creditedArtists(artists).joinToString(", ") { it.name }.takeIf { it.isNotBlank() },
                    "album" to album?.name.orEmpty(),
                    "albumId" to album?.id,
                    "artistId" to creditedArtists(artists).firstOrNull()?.id,
                    // Every credited artist with its own id, so the app can
                    // offer each one's page ("A, B & C" is three artists).
                    "artists" to creditedArtists(artists).filter { it.name.isNotBlank() }
                        .map { mapOf("name" to it.name.trim(), "id" to it.id?.takeIf { id -> id.isNotBlank() }) },
                    "duration" to (durationSeconds ?: 0),
                    "artworkUrl" to thumbnail.officialArtworkUrl(),
                    "explicit" to explicit,
                    "musicVideoType" to musicVideoType,
                )

            is AlbumItem -> mapOf("kind" to "album", "id" to id, "title" to title, "artist" to artists.joinToString(", ") { it.name }, "artworkUrl" to thumbnail.officialArtworkUrl())
            is ArtistItem -> mapOf("kind" to "artist", "id" to id, "title" to title, "subtitle" to subtitle, "artworkUrl" to thumbnail.officialArtworkUrl())
            is PlaylistItem -> mapOf("kind" to "playlist", "id" to (playlistId ?: id), "title" to title, "subtitle" to subtitle, "artworkUrl" to thumbnail.officialArtworkUrl())
            is PodcastItem -> mapOf("kind" to "podcast", "id" to id, "title" to title, "artworkUrl" to thumbnail.officialArtworkUrl())
            is EpisodeItem -> mapOf("kind" to "episode", "id" to id, "title" to title, "artworkUrl" to thumbnail.officialArtworkUrl())
            is BrowseLink -> mapOf("kind" to "browse", "id" to id, "title" to title, "artworkUrl" to thumbnail.officialArtworkUrl())
        }

    private fun String?.officialArtworkUrl(): String? =
        this?.replace(Regex("=w\\d+-h\\d+.*$"), "=s0")

    private suspend fun loadCollection(kind: String, id: String): Map<String, Any?> {
        val items = mutableListOf<SongItem>()
        val cursors = mutableListOf<PageContinuation>()
        val artistSections = mutableListOf<Map<String, Any?>>()
        var title = ""
        var description = ""
        var subtitle = ""
        var collectionArtist: String? = null
        var collectionArtistId: String? = null
        var artwork: String? = null
        when (kind.lowercase()) {
            "album" -> {
                val page = innerTube.albumPage(id) ?: error("Album page unavailable")
                title = page.album.title
                collectionArtist = page.album.artists.joinToString(", ") { it.name }.takeIf { it.isNotBlank() }
                collectionArtistId = page.album.artists.firstOrNull()?.id
                description = page.description.orEmpty()
                subtitle = listOfNotNull(page.album.artists.joinToString(", ") { it.name }.takeIf { it.isNotBlank() }, page.album.year?.toString()).joinToString(" · ")
                artwork = page.album.thumbnail
                // Album rows often leave the artist column empty; the album's
                // artists are the right credit then.
                items += page.songs.map { song ->
                    if (creditedArtists(song.artists).isEmpty()) song.copy(artists = page.album.artists) else song
                }
                page.songsContinuation?.let(cursors::add)
            }
            "artist" -> {
                val page = innerTube.artistPage(id) ?: error("Artist page unavailable")
                title = page.artist.title
                description = page.description.orEmpty()
                subtitle = page.subscriberCountText.orEmpty()
                artwork = page.artist.thumbnail
                page.sections.forEach { section ->
                    val sectionItems = section.items.map { it.toMap() }
                    items += section.items.filterIsInstance<SongItem>()
                    if (sectionItems.isNotEmpty()) {
                        artistSections += mapOf(
                            "title" to section.title.orEmpty(),
                            "items" to sectionItems,
                        )
                    }
                    section.continuation?.let(cursors::add)
                }
            }
            "playlist" -> {
                val page = innerTube.playlistPage(id) ?: error("Playlist page unavailable")
                title = page.playlist.title
                description = page.description.orEmpty()
                subtitle = page.countText.orEmpty()
                artwork = page.playlist.thumbnail
                items += page.items.items.filterIsInstance<SongItem>()
                page.items.continuation?.let(cursors::add)
            }
            else -> error("Unsupported collection type")
        }
        val result = collectionResult(title, description, subtitle, artwork, items, cursors) +
            mapOf("artist" to collectionArtist, "artistId" to collectionArtistId)
        return if (kind.equals("artist", ignoreCase = true)) {
            result + mapOf("sections" to artistSections)
        } else {
            result
        }
    }

    private suspend fun loadCollectionContinuation(pageToken: String): Map<String, Any?> {
        val cursors = collectionCursors.remove(pageToken).orEmpty()
        val items = mutableListOf<SongItem>()
        val next = mutableListOf<PageContinuation>()
        cursors.forEach { cursor ->
            runCatching { innerTube.moreItems(cursor) }.getOrNull()?.let { page ->
                items += page.items.filterIsInstance<SongItem>()
                page.continuation?.let(next::add)
            }
        }
        return collectionResult("", "", "", null, items, next)
    }

    /** Home: charts and curated searches alongside the account feed, plus the provider's chips. */
    private suspend fun loadHome(): Map<String, Any?> = coroutineScope {
        val searchQueries = listOf(
            Triple("New music", "new music releases", SearchFilter.SONGS),
            Triple("Artists to discover", "popular artists worldwide", SearchFilter.ARTISTS),
        )
        val searchTask = async {
            searchQueries.map { (title, query, filter) ->
                async {
                    runCatching {
                        val items = withTimeoutOrNull(REQUEST_TIMEOUT_MS) { innerTube.searchPage(query, filter).items }.orEmpty()
                        val tracks = items.filterIsInstance<SongItem>().distinctBy { it.id }.take(16)
                        val artists = items.filterIsInstance<ArtistItem>().distinctBy { it.id }.take(16)
                        if (tracks.isEmpty() && artists.isEmpty()) null else mapOf(
                            "id" to "global-${title.lowercase().replace(' ', '-')}",
                            "title" to title,
                            "tracks" to tracks.map { it.toMap() },
                            "artists" to artists.map { it.toMap() },
                            "collections" to emptyList<Map<String, Any?>>(),
                        )
                    }.getOrNull()
                }
            }.awaitAll().filterNotNull()
        }
        // Charts follow the device region. When they are unavailable, fall back
        // to a keyword search so Home never loses its trending shelf.
        val chartsTask = async {
            val charts = runCatching {
                withTimeoutOrNull(REQUEST_TIMEOUT_MS) { innerTube.charts(null) }
            }.getOrNull()
            val sections = charts?.sections.orEmpty()
                .filter { section -> section.items.any { it is SongItem } }
                .take(2)
            val mapped = browseSectionMaps(sections, "charts", expand = false)
            if (mapped.isNotEmpty()) mapped else runCatching {
                val songs = withTimeoutOrNull(REQUEST_TIMEOUT_MS) {
                    innerTube.searchPage("global hit songs", SearchFilter.SONGS).items
                }.orEmpty().filterIsInstance<SongItem>().distinctBy { it.id }.take(16)
                if (songs.isEmpty()) emptyList() else listOf(mapOf(
                    "id" to "global-trending-worldwide",
                    "title" to "Trending worldwide",
                    "tracks" to songs.map { it.toMap() },
                    "artists" to emptyList<Map<String, Any?>>(),
                    "collections" to emptyList<Map<String, Any?>>(),
                ))
            }.getOrDefault(emptyList())
        }
        val feed = runCatching { withTimeoutOrNull(REQUEST_TIMEOUT_MS) { innerTube.home(null) } }.getOrNull()
        val feedSections = browseSectionMaps(feed?.sections.orEmpty(), "metrolist-home", expand = true)
        val sections = (chartsTask.await() + searchTask.await() + feedSections).distinctBy { it["id"] }
        mapOf("sections" to sections, "chips" to chipMaps(feed?.chips.orEmpty()))
    }

    /** One chip's shelves (mood or activity). Chips never mix into the personal feed. */
    private suspend fun loadHomeChip(params: String): Map<String, Any?> {
        val page = withTimeoutOrNull(REQUEST_TIMEOUT_MS) { innerTube.home(params) }
            ?: error("Chip page unavailable")
        return mapOf(
            "sections" to browseSectionMaps(page.sections, "chip-${params.hashCode()}", expand = true),
            "chips" to chipMaps(page.chips),
        )
    }

    /**
     * The charts' "Top artists" for each country ("ZZ" is Global), fetched in
     * parallel. InnerTubeX's `charts` cannot pick a country (it sends no
     * `formData`), so this posts the same anonymous WEB_REMIX `browse` itself.
     * A market that fails is left out.
     */
    private suspend fun loadChartArtists(countries: List<String>): Map<String, Any?> = coroutineScope {
        val client = YouTubeClient.WEB_REMIX
        val pages = countries.map { country ->
            async {
                runCatching {
                    withTimeoutOrNull(REQUEST_TIMEOUT_MS) {
                        val body = buildJsonObject {
                            putJsonObject("context") {
                                putJsonObject("client") {
                                    put("clientName", client.clientName)
                                    put("clientVersion", client.clientVersion)
                                    put("hl", "en")
                                }
                            }
                            put("browseId", "FEmusic_charts")
                            if (country != "ZZ") {
                                putJsonObject("formData") { putJsonArray("selectedValues") { add(country) } }
                            }
                        }
                        val response = httpClient.post("https://music.youtube.com/youtubei/v1/browse?prettyPrint=false") {
                            header("Origin", "https://music.youtube.com")
                            header("User-Agent", client.userAgent)
                            setBody(TextContent(body.toString(), ContentType.Application.Json))
                        }
                        if (!response.status.isSuccess()) null
                        else country to parseChartArtists(Json.parseToJsonElement(response.bodyAsText()).jsonObject)
                    }
                }.getOrNull()
            }
        }.awaitAll().filterNotNull()
        mapOf(
            "markets" to pages.map { (country, page) ->
                mapOf(
                    "country" to country,
                    "artists" to page.artists.map { artist ->
                        mapOf(
                            "kind" to "artist",
                            "id" to artist.id,
                            "title" to artist.name,
                            "subtitle" to artist.subtitle,
                            "artworkUrl" to artist.artworkUrl,
                        )
                    },
                )
            },
            "countries" to pages.flatMap { it.second.countries }.distinctBy { it.code }
                .map { mapOf("code" to it.code, "name" to it.name) },
        )
    }

    /** Mood and genre tiles from the Explore page, grouped by section. */
    private suspend fun loadMoods(): Map<String, Any?> {
        val page = withTimeoutOrNull(REQUEST_TIMEOUT_MS) { innerTube.moodsAndGenres() }
            ?: error("Moods unavailable")
        val groups = page.sections.mapNotNull { section ->
            val tiles = section.items.filterIsInstance<BrowseLink>().mapNotNull { link ->
                val browseId = link.id.takeIf { it.isNotBlank() } ?: return@mapNotNull null
                val title = link.title.takeIf { it.isNotBlank() } ?: return@mapNotNull null
                mapOf(
                    "title" to title,
                    "browseId" to browseId,
                    "params" to link.params,
                    "color" to link.color,
                )
            }.distinctBy { it["browseId"].toString() + it["params"] }
            if (tiles.isEmpty()) null else mapOf("title" to section.title.orEmpty(), "tiles" to tiles.take(40))
        }
        return mapOf("groups" to groups)
    }

    /** The shelves behind one mood or genre tile. */
    private suspend fun loadMoodPage(browseId: String, params: String?): Map<String, Any?> {
        val page = withTimeoutOrNull(REQUEST_TIMEOUT_MS) { innerTube.browsePage(browseId, params) }
            ?: error("Mood page unavailable")
        return mapOf("sections" to browseSectionMaps(page.sections, "mood-${browseId.hashCode()}-${params.hashCode()}", expand = true))
    }

    private fun chipMaps(chips: List<BrowseLink>): List<Map<String, Any?>> =
        chips.mapNotNull { chip ->
            val params = chip.params?.takeIf { it.isNotBlank() } ?: return@mapNotNull null
            val title = chip.title.takeIf { it.isNotBlank() } ?: return@mapNotNull null
            mapOf("title" to title, "params" to params)
        }.distinctBy { it["params"] }.take(16)

    /**
     * The song's Related tab. [loadRelatedPage] returns the same radio songs as
     * `relatedTracks` plus the page's similar songs, artists and playlists, using
     * one watch-queue request for both.
     */
    private suspend fun loadRelatedPage(videoId: String): Map<String, Any?> {
        val queue = withTimeoutOrNull(REQUEST_TIMEOUT_MS) { innerTube.watchQueue(videoId, "RDAMVM$videoId") }
            ?: error("Related queue unavailable")
        val songs = queue.items.items
            .asSequence()
            .filter { it.id != videoId && it.title.isNotBlank() }
            .filterNot { it.musicVideoType.orEmpty().contains("podcast", true) }
            .distinctBy { it.id }
            .take(30)
            .map { it.toMap() }
            .toList()
        val browseId = queue.relatedBrowseId?.takeIf { it.isNotBlank() }
        val sections = if (browseId == null) emptyList() else runCatching {
            withTimeoutOrNull(REQUEST_TIMEOUT_MS) { innerTube.browsePage(browseId) }?.sections.orEmpty()
        }.getOrDefault(emptyList())
        return mapOf(
            "tracks" to songs,
            "sections" to browseSectionMaps(sections.take(8), "related-$videoId", expand = false),
        )
    }

    /**
     * Maps browse sections to songs, artists and album/playlist cards. With
     * [expand], a section that has few songs but a collection loads one
     * collection's songs so the shelf is playable.
     */
    private suspend fun browseSectionMaps(
        sections: List<Section>,
        idPrefix: String,
        expand: Boolean,
    ): List<Map<String, Any?>> = coroutineScope {
        sections.mapIndexed { index, section ->
            async {
                // The account feed can include country-specific shelves. Keep the
                // app's default discovery global instead of surfacing a single region.
                if (section.title.orEmpty().contains("indian music", ignoreCase = true)) return@async null
                val artists = section.items.filterIsInstance<ArtistItem>().distinctBy { it.id }
                val directSongs = section.items.filterIsInstance<SongItem>()
                val collectionItems = section.items
                    .filter { it is AlbumItem || it is PlaylistItem }
                    .distinctBy { it.id }
                val expandedSongs = if (!expand || directSongs.size >= 12) emptyList() else collectionItems.take(1).flatMap { item ->
                    runCatching {
                        when (item) {
                            is AlbumItem -> innerTube.albumPage(item.id)?.songs.orEmpty()
                            is PlaylistItem -> innerTube.playlistPage(item.playlistId ?: item.id)?.items?.items.orEmpty().filterIsInstance<SongItem>()
                            else -> emptyList()
                        }
                    }.getOrDefault(emptyList())
                }
                val songs = (directSongs + expandedSongs).distinctBy { it.id }
                if (songs.isEmpty() && artists.isEmpty() && collectionItems.isEmpty()) null else mapOf(
                    "id" to "$idPrefix-$index",
                    "title" to section.title.orEmpty(),
                    "tracks" to songs.map { it.toMap() },
                    "artists" to artists.take(16).map { it.toMap() },
                    "collections" to collectionItems.take(12).map { it.toMap() },
                )
            }
        }.awaitAll().filterNotNull()
    }

    private fun collectionResult(
        title: String,
        description: String,
        subtitle: String,
        artwork: String?,
        items: List<SongItem>,
        cursors: List<PageContinuation>,
    ): Map<String, Any?> {
        val nextPageToken = if (cursors.isEmpty()) null else newToken().also { collectionCursors[it] = cursors.toMutableList() }
        return mapOf(
            "title" to title,
            "description" to description,
            "subtitle" to subtitle,
            "artworkUrl" to artwork.officialArtworkUrl(),
            "tracks" to items.distinctBy { it.id }.map { it.toMap() },
            "nextPageToken" to nextPageToken,
        )
    }

    private companion object {
        const val DEFAULT_STREAM_TTL_MS = 5 * 60 * 1000L
        const val REQUEST_TIMEOUT_MS = 20_000L
    }

    private fun ExtractedStream.toChannelMaps(): List<Map<String, Any?>> = buildList {
        val bootstrap = sabrBootstrap
        if (bootstrap != null) {
            val sabrUrl = platform.registerSabr(bootstrap)
            if (sabrUrl != null) add(mapOf(
                "url" to sabrUrl,
                "headers" to emptyMap<String, String>(),
                "container" to bootstrap.mimeType.substringBefore(';').substringAfter('/', "audio"),
                "mimeType" to bootstrap.mimeType,
                "codec" to codecs.orEmpty(),
                "bitrate" to (bitrate ?: 0),
                "expiresAtMillis" to expiresAt?.toEpochMilliseconds(),
                "clientName" to clientName,
                "profileId" to profileId,
                "videoId" to videoId,
            "loudnessDb" to loudnessDb,
                "sabr" to true,
            ))
        }
        if (audioUrl.isNotBlank()) add(mapOf(
            "url" to platform.wrapDirectStream(audioUrl, headers, mimeType.orEmpty()),
            "headers" to headers,
            "container" to mimeType.orEmpty().substringBefore(';').substringAfter('/', "audio"),
            "mimeType" to mimeType.orEmpty(),
            "codec" to codecs.orEmpty(),
            "bitrate" to (bitrate ?: 0),
            "expiresAtMillis" to expiresAt?.toEpochMilliseconds(),
            "clientName" to clientName,
            "profileId" to profileId,
            "videoId" to videoId,
            "loudnessDb" to loudnessDb,
            "sabr" to false,
        ))
    }
}

private data class StreamCacheKey(val videoId: String, val highQuality: Boolean, val explicit: Boolean?)

private data class CachedStream(val stream: ExtractedStream, val expiresAtMillis: Long)

private class AriaClientHealthMonitor : ClientHealthMonitor {
    private val cooldowns = ConcurrentTable<Pair<String, ClientHealthScope?>, Long>()

    override fun scoreAdjustment(clientId: String, scope: ClientHealthScope?): Int {
        val key = clientId to scope
        val expiry = cooldowns[key] ?: return 0
        if (nowMillis() >= expiry) {
            cooldowns.remove(key, expiry)
            return 0
        }
        return -1_000
    }

    override fun recordFailure(clientId: String, kind: ClientFailureKind, scope: ClientHealthScope?) {
        val duration = if (kind == ClientFailureKind.MEDIA_FORBIDDEN) 10 * 60_000L else 2 * 60_000L
        cooldowns[clientId to scope] = nowMillis() + duration
    }

    override fun recordSuccess(clientId: String, scope: ClientHealthScope?) {
        cooldowns.remove(clientId to scope)
    }
}

private val countText = Regex("""^[\d.,]+\s*\p{L}{0,3}\s+(plays?|views?|listens?|streams?)$""", RegexOption.IGNORE_CASE)

/**
 * The real artists of a row. The parser files a row's play count ("2.2bn
 * plays") as an artist when the artist column is empty, as on album pages.
 */
internal fun creditedArtists(artists: List<ArtistRef>): List<ArtistRef> =
    artists.filterNot { it.id.isNullOrBlank() && countText.matches(it.name.trim()) }
