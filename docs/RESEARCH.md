# Product and platform research

Research snapshot: 2026-12-16. This is product/technical research, not legal advice. Terms and platform access change; obtain counsel and written provider approval before commercial launch.

## Executive conclusion

The requested core experience—search YouTube Music, extract its audio into Stillwave's own player, suppress YouTube ads, and provide background playback to users—has no supported public YouTube Music API/SDK route. YouTube's public APIs cover metadata and embedded video playback, not licensed audio stream URLs. The YouTube API policies prohibit background playback through API clients, downloading/caching audiovisual content, and substituting for YouTube's core experience. YouTube Music Premium benefits are delivered in YouTube's own apps. The current implementation is useful as an experiment, but its unofficial stream extraction must not be treated as a supported or commercially viable provider integration.

If YouTube content is essential, pursue written YouTube/Google partnership authorization before building around it. Otherwise, make Stillwave a legal multi-provider client for users' subscriptions, an independent licensed catalog, creator-uploaded music, or a combination. Preserve the current UX/state architecture and replace the provider/resolver boundary.

## YouTube: APIs, SDKs, and constraints

### Publicly supported building blocks

- **YouTube Data API v3**: search videos/channels/playlists and fetch metadata. `search.list` currently has a default bucket of 100 calls/day (one unit per call); projects also receive other endpoint quota. It does not return playable audio URLs. Search results and artwork need clear YouTube attribution and branding. [Getting started and quota](https://developers.google.com/youtube/data/getting-started), [search.list](https://developers.google.com/youtube/v3/docs/search/list)
- **YouTube IFrame Player API**: embed and control a visible YouTube video player in web experiences. It supports play/pause/seek/state callbacks, not extracting an audio-only media URL or implementing an arbitrary native audio player. The player and YouTube attribution must remain visible and compliant. [IFrame Player API](https://developers.google.com/youtube/iframe_api_reference), [player parameters](https://developers.google.com/youtube/player_parameters)
- **YouTube Android Player API**: legacy Android player SDK was deprecated and is not a current strategy; prefer current official embedded-player options if eligible. Avoid basing a new app on old Android Player API examples.
- **YouTube Music**: no public developer API/SDK for third-party full-track streaming was found in the official developer documentation. YouTube Music Premium advertises ad-free, background, and offline benefits in the YouTube Music app. [Premium benefits](https://support.google.com/youtubemusic/answer/9266556)

### Policy implications for this product idea

The [YouTube API Services Developer Policies](https://developers.google.com/youtube/terms/developer-policies/) and [API Services Terms](https://developers.google.com/youtube/terms/api-services-terms-of-service/) are primary sources. Among other rules, the policies:

- prohibit API clients from creating features that play YouTube content from a background player;
- prohibit downloading, importing, caching, or storing copies of YouTube audiovisual content without prior written approval, and prohibit offline playback;
- require YouTube attribution/branding when showing YouTube content;
- prohibit charging users to watch embedded YouTube content and restrict selling access to API services;
- prohibit API clients acting as a substitute for or substantially similar service to YouTube applications, subject to a significant-independent-value exception.

This means an ad-free custom audio player cannot be made compliant merely by putting the official search API in front of an unofficial audio extractor, asking users to sign in with Google, or adding a YouTube link. The official APIs do not expose an audio-only stream service. This is a substantial platform, account, app-store, and rights risk. Have counsel assess the exact plan and seek written authorization if pursuing any exception.

## Home, charts, trending, and discovery data

Playback already working in the current build is a separate concern from populating home shelves. Today `CatalogCubit.discover()` makes one query through `MusicRepository.search()`. In live mode, `YoutubeMusicRepository.search()` searches YouTube videos, takes up to 30 results, and registers them as one flat catalog. `MusicSession.refreshHome()` chooses one query from listening history/favorites/search history. `HomePage` then derives Quick Picks and recommendations locally from that catalog. So the current Home is query-driven discovery plus local ranking, not a feed of YouTube Music home sections or charts.

### Data sources by shelf

| Desired shelf | Best data source | Notes |
| --- | --- | --- |
| YouTube-wide popular music videos by country | Official Data API `videos.list(chart=mostPopular, videoCategoryId=10, regionCode=BD)` | Category 10 is Music; up to 50 items; supports `snippet`, `contentDetails`, `statistics`. This is a legitimate official starting point for a regional popular-music shelf, but is not YouTube Music's full music charts or personalized homepage. Public queries can use an API key. See [`videos.list`](https://developers.google.com/youtube/v3/docs/videos/list). |
| Search results / “new in X” discovery | Existing search adapter or official `search.list` | Query templates can be “new official music video”, artist + “new song”, genre + “official audio”, country-specific phrases. Search is relevance-based, not a chart ranking. Official search quota currently has a separate default bucket of 100 calls/day, so use sparingly/cache if using the official endpoint. |
| YouTube Music personalized Home shelves | Unofficial YouTube Music InnerTube `browse` implementation (`FEmusic_home`) | Community library `ytmusicapi` exposes `get_home()`. Results are section rows with mixed songs/albums/artists/playlists; personalized rows depend on account context/cookies and can vary. Not a public, stable, or supported API. Treat account cookies as credentials; don't ask users to paste them into the app or expose them in a service. |
| YouTube Music charts / trending songs and videos | Unofficial `ytmusicapi.get_charts(country=...)` or YouTube Music charts browse implementation | Community API docs expose chart songs/videos/artists/trending videos and country selection. This is closer to the YTM Explore experience than `mostPopular`; availability and exact chart sections vary by country and sometimes login/premium state. The chart-data APIs are internal and undocumented. |
| Moods, genres, playlists, new releases | Unofficial YTM Explore/moods browse methods (`get_explore()`, `get_mood_categories()`, `get_mood_playlists()`) | Useful to make Home feel more like a service feed. Preserve playlist IDs and allow opening/fetching playlist contents via existing resolver/repository path. Section names and returned item types vary. |
| Radio / autoplay queue | Unofficial YTM watch-playlist/radio endpoint, or derive by search | `ytmusicapi.get_watch_playlist(videoId=...)` can retrieve the next-track list used by YTM's play/radio flow. Could enrich “Play radio” and queue generation, but remains internal API behavior. |
| Evergreen / local fallback | Stillwave's own query templates + cached catalog + local ranking | Works without a new API: rotate seed queries, use `playCounts`, likes, recent plays, avoid recently played, diversify by artist. Currently the code generates only one seed query per refresh. |

The official API details are in [videos.list](https://developers.google.com/youtube/v3/docs/videos/list), [YouTube Data API quota](https://developers.google.com/youtube/data/getting-started), and [search.list](https://developers.google.com/youtube/v3/docs/search/list). The unofficial feature references are [`ytmusicapi` API reference](https://ytmusicapi.readthedocs.io/en/stable/reference/api/ytmusicapi.mixins.html), [Explore reference](https://ytmusicapi.readthedocs.io/en/1.12.2/reference/explore.html), and [FAQ on browse IDs](https://ytmusicapi.readthedocs.io/en/1.11.0/faq.html). They are community documentation of reverse-engineered behavior, not YouTube contracts.

### Practical implementation path for the current app

1. **Separate feed data from the flat catalog.** Add `HomeFeedState`/`HomeSection` containing section ID/title, item refs, loading/error and refresh timestamp. Keep `CatalogCubit` for durable metadata lookup and have the feed register items there. Add `fetchHomeFeed(region, history)` to a discovery interface; don't overload `search()` with home behavior.
2. **Build shelves in parallel and cache them.** Use a bounded batch: `Popular in Bangladesh` (official `videos.list` category 10), `New official videos`, `Fresh tracks`, `Because you listened to <artist>`, and `Moods & genres`. Either query official data endpoints for supported shelves or call the unofficial YTM browse adapter if accepting its fragility. Fetch perhaps 20–30 per shelf, deduplicate by video ID, persist only metadata/IDs and cache feed for a short TTL (for example, 15–60 minutes). Provide pull-to-refresh and stale-while-revalidate.
3. **Use a region setting.** Default to device/app locale (`BD` based on current app environment only if that is the product target); let the user change country. Pass `regionCode` for official charts and country code to YTM charts. Set language `hl` independently. Global charts can be a separate shelf.
4. **Add a typed item mapper.** YTM home returns songs, videos, albums, artists, and playlists, not just `Song`. Add a tagged discovery item/ref model. For track-only shelves, map video items to `Song`; for playlist shelves, preserve playlist ID/title/artwork/count and fetch contents only when opened. Make click actions type-aware.
5. **Use a budgeted query fallback.** If a shelf call fails, use cached data first, then seed searches (regional trends, newly released music, genre terms, favorite-artist related queries); deduplicate and rank by official statistics if available, otherwise by result ordering + local affinity. Never imply a search result rank equals a chart rank.
6. **Keep fetches bounded.** Catalog home shouldn't issue a search on each rebuild or every second. Use explicit refresh, session start, and a cache TTL; collapse concurrent requests, cap shelves/results, add timeouts/backoff, and ignore stale generations just like `CatalogCubit` does.

The least-invasive first iteration is to add an official category-10 regional popular shelf and 3–4 curated search shelves, while retaining local Quick Picks. The richer YTM-style home/charts feed can then be added behind a separate `YoutubeMusicDiscoveryRepository` implemented with the same reverse-engineered browse stack as the existing playback integration. This is a technical feasibility path, not a claim that the unofficial browse API is authorized or stable.

### Existing Stillwave implementation

`YoutubeMusicRepository` uses `youtube_explode_dart` to search and resolve audio-only formats by calling YouTube's undocumented/internal player behavior. The code uses custom client profiles, extracts direct signed URLs, prefers AAC/MP4, and feeds them into `just_audio`. This is not an official YouTube Music SDK/API integration and has no compatibility, access, or uptime guarantee. Such URLs are transient and can stop working when YouTube changes its clients or signatures. The repository documentation already acknowledges platform fragility and foreground-only streaming. For a shipping product, disable/remove this provider unless written rights/authorization are secured; do not invest further in bypassing ads, background restrictions, or stream protections.

## Other provider APIs and SDKs

| Provider | Official developer option | What it can do | Fit / limits |
| --- | --- | --- | --- |
| **Apple Music** | [MusicKit](https://developer.apple.com/musickit/), [Apple Music API](https://developer.apple.com/documentation/applemusicapi) | Catalog search and metadata; with user authorization, library/playlist functions; native playback through Apple platform SDKs; web playback through MusicKit JS; Android SDK is available. | Strong official subscription-backed integration across Apple platforms and Android/web. Requires developer tokens and users' Apple Music access. Respect Apple Music identity/usage terms; don't resell subscription playback. |
| **Spotify** | [Web API](https://developer.spotify.com/documentation/web-api), [Web Playback SDK](https://developer.spotify.com/documentation/web-playback-sdk), Android/iOS App Remote SDKs | Metadata/control and, on supported SDK/player paths, playback in the user's Spotify environment. | Spotify platform policy currently limits music streaming through its platform to Premium users and restricts commercializing a streaming app, advertising in it, and replacing Spotify's core experience. Not a backend source to re-stream Spotify audio. Review current access/extended quota requirements. [Policy](https://developer.spotify.com/policy) |
| **TIDAL** | [TIDAL Developer Platform](https://developer.tidal.com/documentation), [API/SDK overview](https://developer.tidal.com/documentation/api-sdk/api-sdk-overview) | Current platform offers REST APIs and native iOS/Android/Web SDKs. Official documentation says SDKs provide functionality unavailable in the API; the unmodified player module can play previews. | Potential partner route for a provider-native integrated experience. Verify account eligibility, territory, playback entitlement/full-track rights, commercial terms, and Flutter bridge requirements directly with TIDAL. Do not infer full-track streaming rights from preview playback docs. |
| **SoundCloud** | [SoundCloud API guide](https://developers.soundcloud.com/docs/api/), [Widget API](https://developers.soundcloud.com/docs/api/html5-widget) | Search, metadata, OAuth, playlist/user functions, embed widget, and custom-player streaming for tracks whose API resource exposes an allowed stream URL. Requires attribution/linkback; tracks can be blocked, preview-only, geo-restricted, or creator-restricted. | The most direct documented custom-player streaming API among the reviewed services, but not a blanket mainstream-catalog license. Check current app registration, rate limits, terms, rights and monetization permission before selecting it. |
| **Deezer** | [Deezer developer portal](https://developers.deezer.com/) | Historical API has metadata and short previews; playback SDK exists for approved integrations. | Developer access/app creation has reportedly been constrained; do not depend on it until Deezer confirms onboarding and rights for this specific use. Treat third-party reports as leads, not authoritative status. |
| **Qobuz** | [Partnerships/contact](https://www.qobuz.com/page/annonceurs-partenariats) | Qobuz has partner/API arrangements rather than a general assumption of public full-track access. | Contact business development for a formal integration. Legacy app IDs/unofficial endpoints are not a production strategy. |
| **Bandcamp / direct artist catalogs** | Direct artist/label agreements; no general public full-track consumer streaming API identified | Independent catalog, creator relationships, previews, purchases, or licensed full streams depending on contracts. | Viable differentiator, but negotiate rights, territory, reporting, royalty accounting, takedown, and payment terms directly. |

Catalog metadata services are separate from playback rights. **MusicBrainz** provides open music metadata with a required descriptive User-Agent and roughly one request/second public service limit; **ListenBrainz** provides user-consented listening history/recommendation/scrobble services. Neither supplies licensed audio streams. [MusicBrainz API](https://musicbrainz.org/doc/MusicBrainz_API), [rate limits](https://musicbrainz.org/doc/MusicBrainz_API/Rate_Limiting), [ListenBrainz docs](https://listenbrainz.readthedocs.io/)

## Flutter / technical SDK inventory

Already in `pubspec.yaml`:

- `flutter_bloc`: feature Cubits and UI state.
- `just_audio`: local and remote audio transport abstraction.
- `just_audio_media_kit`: Linux/Windows player implementation.
- `shared_preferences`: current local JSON persistence.
- `youtube_explode_dart`: unofficial YouTube search/stream extraction; unsuitable as a supported authorized provider.

Useful additions depending on the authorized provider and roadmap:

- `audio_service` or `just_audio_background`: background tasks, lock-screen/notification controls, headset actions, Android Auto/CarPlay integration for audio sources the app is licensed to play. These are player infrastructure, not provider rights.
- `audio_session`: audio focus, interruptions, ducking, route/session behavior.
- `flutter_secure_storage`: store refresh/access tokens and secrets safely on device. Keep provider client secrets and Apple private keys on a backend; never ship them in the Flutter binary.
- Native platform channels / federated plugins: necessary to integrate Apple MusicKit native SDKs, TIDAL native SDKs, Spotify App Remote, or provider SDKs that don't expose a Flutter package.
- `http`/`dio` plus generated OpenAPI clients where providers offer documented REST endpoints. Use a backend for OAuth code exchange, signed developer tokens, secrets, rate-limit control, and provider callbacks.

`just_audio` supports the cross-platform player role and documents optional `audio_service`/background packages. It does not grant source rights. Keep `AudioEngine` as the low-level transport abstraction; define provider interfaces for catalog search, account linking, playback entitlement, playback source/session, and provider-specific library sync.

## Product directions that preserve the Stillwave concept

1. **Authorized multi-service remote**: users connect their own Apple Music / TIDAL / Spotify accounts; Stillwave provides discovery, queue, listening controls, and cross-service organization where APIs permit. Playback remains within each provider's entitlement and SDK; do not proxy/record/re-host provider audio.
2. **Creator-first licensed catalog**: onboard independent artists/labels directly, host or receive licensed masters, and pay royalties. This is the cleanest route to own the full playback experience, offline mode, and background controls, but requires licensing and operations.
3. **Open/self-hosted player**: play user-owned local files, personal cloud libraries, or public-domain/Creative Commons catalogs with verified licenses. Add metadata enrichment from MusicBrainz and optional ListenBrainz scrobbling.
4. **YouTube discovery companion**: use official YouTube search/metadata and open the official YouTube app/site or a compliant visible embedded video player. Keep it a discovery/link-out feature, not a custom audio player or ad-removal layer; validate policy review first.
5. **Hybrid app**: keep provider-neutral favorites/playlist concepts, but mark source identity and route playback to the owning provider. Provide local files and direct-licensed catalog as sources with full native playback.

## Recommended architecture for Stillwave

The current boundaries are a good starting point: `MusicRepository`, `PlaybackResolver`, `AudioEngine`, `StreamingPlaybackController`, and `MusicSession`. Evolve them as follows:

1. Replace `YoutubeMusicRepository` with provider adapters implementing only documented APIs/SDK paths. A provider capability model should distinguish catalog-only, preview-only, entitled full playback, and local-file sources.
2. Model `TrackRef` as `{provider, providerId}`; the current `yt:<video-id>` convention is already a useful start. Persist canonical metadata and source IDs, never stream URLs or provider credentials.
3. Add account linking and entitlement checks before attempting full playback. Tokens should be short-lived, scoped, encrypted at rest, revocable, and never logged. Keep developer signing secrets on a backend.
4. Keep transient source acquisition inside the provider adapter and pass an authorized source/session to `AudioEngine`; no generic URL scraping or URL reuse across users.
5. Add `audio_service`/`audio_session` after the source and provider permissions support background playback. Implement media session metadata, audio focus, headset behavior, interruption handling, and platform QA.
6. Expand persistence/backend only for product needs: user sync, playlists, catalog rights, royalty reporting, provider token lifecycle. Keep sensitive tokens out of `shared_preferences`.
7. Make region, track availability, explicit content, quality, and provider terms visible in UX. Add attribution, deep links, playback attribution, takedown workflows, and privacy/data deletion controls per provider agreement.

## Decision gates before commercial development

- Obtain written confirmation from the chosen provider that third-party app integration, full-track playback, territories, user eligibility, background mode, monetization, and review process are allowed.
- Confirm content rights or provider entitlements cover each market and content class; a public metadata endpoint is not a music license.
- Validate app-store review, consumer privacy, child-safety, copyright/takedown, royalty/reporting, and subscription/payment obligations with counsel.
- Decide whether Stillwave is a provider remote, licensed streaming service, local-file player, or a clearly scoped combination. The current "YouTube Music without ads" positioning cannot be supported using the public integration surface reviewed here.

## Sources

- [YouTube API Services Developer Policies](https://developers.google.com/youtube/terms/developer-policies/)
- [YouTube API Services Terms](https://developers.google.com/youtube/terms/api-services-terms-of-service/)
- [YouTube Data API quota](https://developers.google.com/youtube/data/getting-started)
- [YouTube IFrame Player API](https://developers.google.com/youtube/iframe_api_reference)
- [YouTube Music Premium benefits](https://support.google.com/youtubemusic/answer/9266556)
- [Apple MusicKit](https://developer.apple.com/musickit/)
- [Spotify Developer Policy](https://developer.spotify.com/policy)
- [Spotify Web Playback SDK](https://developer.spotify.com/documentation/web-playback-sdk)
- [TIDAL Developer Platform](https://developer.tidal.com/documentation)
- [SoundCloud API guide](https://developers.soundcloud.com/docs/api/)
- [MusicBrainz API and rate limits](https://musicbrainz.org/doc/MusicBrainz_API/Rate_Limiting)
- [just_audio package](https://pub.dev/packages/just_audio)
- [youtube_explode_dart package](https://pub.dev/packages/youtube_explode_dart)
