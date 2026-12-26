# Stream providers: backups, failover and a user switch

Research and plan for giving ARIA more than one way to find and play music. When one
provider breaks, playback can move to another, and listeners can choose which one to use.
Researched in December 2026. Read `docs/STREAMING.md` (the current provider strategy) and
`docs/RESEARCH.md` §legal (no public YouTube audio API; official service options) first.

## 1. Where we are

All streaming goes through one engine: **InnerTubeX** (`com.github.MetrolistGroup.innertubex`,
GPL-3.0, pinned to commit `1956379e…`), the extractor behind Metrolist. It runs inside
`native/core/.../AriaCore.kt` and the same code serves every platform:

| Platform | How the core runs |
| --- | --- |
| Android | In process, `CatalogBridge.kt`, channel `aria/catalog` |
| Windows, macOS | JVM sidecar `native/desktop` (JSON lines) |
| iOS | Kotlin/Native `AriaCore.xcframework` |
| Other / no core | Dart `youtube_explode_dart` 3.1.0 in `YoutubeMusicRepository` (legacy) |

There is already some failover, but it all lives **inside YouTube**:

- **Client rotation.** InnerTubeX's `ContentAwareFallbackStrategy` tries several InnerTube
  clients (web remix, android VR, iOS, TV …).
- **Client cooldowns.** `AriaClientHealthMonitor` (`AriaCore.kt`) applies a −1000 score
  cooldown to a client: 10 min after a 403, 2 min after any other media failure. Success
  clears it. Dart reports outcomes through `reportPlaybackFailure` / `reportPlaybackSuccess`.
- **SABR.** Used where the platform supports it, with progressive URLs as the fallback.
- **One refresh.** `StreamingPlaybackController._recover` refreshes once
  (`resolveFresh`) after a URL reached the player and failed.
- **Local files.** `LocalPlaybackResolver` serves downloads and local files before any of this
  (H4a/H4b, `docs/AUDIO_HIFI.md`).

**Single points of failure:**

1. **One library.** A breaking YouTube change (player JS, PO tokens, SABR-only clients) that
   InnerTubeX hasn't caught up with breaks playback on every platform at once. The rotation
   can't help because every client is in the same library.
2. **One upstream.** If YouTube blocks an IP range or a region, no other source exists.
3. **Catalog and playback are welded together.** Search, Home and radio all speak YouTube ids,
   so the catalog can't keep working while playback comes from somewhere else.
4. **No visibility.** Listeners can't see which source failed and can't choose another.

## 2. Candidate providers

### 2.1 Other YouTube extractors (same music, different code)

These protect against failure 1 (a library bug or lag) but not failure 2 (YouTube itself
blocking us). They are the cheapest backup because the catalog ids stay the same.

| Engine | Language / fit | SABR / PO tokens | Health (Dec 2026) | Licence | Verdict |
| --- | --- | --- | --- | --- | --- |
| **InnerTubeX** (current) | Kotlin MP, runs everywhere we do | Yes: SABR/UMP built in, PO provider hooks | Active; 0.x with breaking releases (v0.14.0); pin exact versions ([repo](https://github.com/MetrolistGroup/innertubex), [v0.14.0](https://github.com/MetrolistGroup/innertubex/releases/tag/v0.14.0)) | GPL-3.0 | Keep as primary |
| **NewPipeExtractor** | Java, drops into `native/core` on JVM/Android; **not** Kotlin/Native (no iOS) | Upstream: only metadata, SABR still a draft (#1568). Forks add SABR/UMP and an `IOS_PRODUCER` client ([whistlingwoods PR 41](https://github.com/whistlingwoods/NewPipeExtractor/pull/41)) | Very active, the biggest maintainer base. Reports of anonymous VISIONOS URLs giving 403 and n-param issues ([PipePipe #66](https://github.com/InfinityLoop1308/PipePipeExtractor/issues/66)) | GPL-3.0 | **Best second engine** on Android and desktop |
| **youtubei.js + googlevideo** | TypeScript; would need a JS runtime in the app | Yes: `googlevideo` handles SABR; plain stream links reportedly ended late Nov 2026 ([releases](https://github.com/LuanRT/YouTube.js/releases)) | Active (v18.3.0) | MIT | Reference implementation only; too heavy to embed |
| **yt-dlp** | Python; needs Deno for the EJS challenge solver; bgutil PO-token plugin ([PO Token Guide](https://github.com/yt-dlp/yt-dlp/wiki/PO-Token-Guide)) | Some clients SABR-only, not supported | Fastest to fix breakages | Unlicense | Desktop-only, opt-in, as a "last resort" engine if Python is installed. Not on mobile |
| **youtube_explode_dart** (legacy path) | Pure Dart | No confirmed SABR; open 403 issues ([issues](https://github.com/Hexer10/youtube_explode_dart/issues)) | Slow | BSD-3 | Keep as the last in-process fallback. It costs nothing because it's already there |
| **Piped / Invidious** | HTTP API, any platform | The instance does the work (proxying included) | Public instances collapsing: about 3–4 Invidious and about 15 shaky Piped ([2026 status](https://sumguy.com/invidious-piped-redlib-nitter-2026/), [Invidious](https://en.wikipedia.org/wiki/Invidious)) | AGPL (server) | **User-supplied self-hosted instance only.** Never ship a hardcoded public list |

Notes:

- **Same upstream.** Every one of these engines talks to YouTube. On a day YouTube ships a
  breaking change, the most likely outcome is that some engines break and others don't,
  depending on which clients each one uses. That's exactly why a second engine helps.
- **One deciphering.** Signature and n-param deciphering is the part that breaks most often.
  InnerTubeX's `YouTubeCipherService` and NewPipe each carry their own. Two independent
  implementations is the point.
- **Proxy for self-hosted instances.** A Piped/Invidious instance the user runs at home
  doubles as a proxy for IP-level blocks, which is the one YouTube failure an on-device engine
  can't solve.

### 2.2 Music that isn't on YouTube (different upstream)

These protect against failure 2. Each has its own catalog, so a song has to be **matched**
across services (§4.3). Rows are listed by how safe they are to ship.

| Source | Access | Catalog | Audio | Terms / risk | Verdict |
| --- | --- | --- | --- | --- | --- |
| **Your own server** (Subsonic/OpenSubsonic, Navidrome, Jellyfin) | Official, user-run | Whatever the user owns | Up to lossless | None for us | **Ship.** Already planned as H6 in `AUDIO_HIFI.md` |
| **Local files** | Device | User's files | Lossless | None | **Shipped** (H4a/H4b, stable) |
| **Audius** | Official free API; API key needed; `GET /v1/tracks/:id/stream` returns MP3 with Range ([docs](https://docs.audius.org/developers/api/stream-track)) | Independent artists, decentralised | 320 kbps MP3 | Some tracks gated | **Ship** as an opt-in source |
| **Internet Archive** (Live Music Archive and others) | Keyless `advancedsearch.php` + `/metadata/<id>`, files from the item's download URLs ([search help](https://archive.org/help/aboutsearch.htm), [LMA](https://help.archive.org/help/live-music-archive-etree-org/)) | 250k+ live recordings, public domain, netlabels | Often FLAC | Permissive; be polite with rate | **Ship** as an opt-in source (H8 in `AUDIO_HIFI.md`) |
| **Jamendo** | Official API, free for non-commercial use ([terms](https://devportal.jamendo.com/api_terms_of_use)) | Creative Commons indie | MP3 / OGG | Commercial use needs a quote | **Dropped** (Dec 2026): built, then removed because it did not work in practice |
| **SoundCloud** | Official API; about 15k stream requests a day per app; since May 2026 keys only for Artist Pro accounts ([2026 summary](https://musicapi.com/blog/soundcloud-api-for-developers-2026)) | Huge, remixes and DJ sets | 128 kbps MP3 / Opus | Key access closed to most devs; unofficial client-id scraping breaks ToS | **Not now.** Revisit if keys reopen |
| **Deezer** | API for private developers paused since 2025 ([community thread](https://en.deezercommunity.com/features-feedback-44/api-auth-impossible-80857), [FAQ](https://support.deezer.com/hc/en-gb/articles/360011538897-Deezer-FAQs-For-Developers)) | Full | 30 s previews only, officially | Full tracks need unofficial endpoints | **No** (previews might still serve Explore) |
| **Spotify, Apple Music, TIDAL, Qobuz** | Official SDKs only play inside the vendor's player for subscribers (`RESEARCH.md`). Spotify tightened third-party access in Feb 2026 ([report](https://www.headphonesty.com/2026/02/spotify-crackdown-thousands-third-party-music-apps/)) | Full | — | Unofficial downloaders (SpotiFLAC-style "extensions") break the terms | **No.** Metadata and import only (`TASTE_ENGINE.md` I0–I4) |
| **JioSaavn** | Unofficial wrappers; some archived after terms disputes ([api-policy](https://www.jiosaavn.com/corporate/api-policy), [wrapper](https://www.github.com/sumitkolhe/jiosaavn-api)) | Big for South Asia | 320 kbps AAC | Region-locked; ToS risk; breaks without warning | **No** built-in. At most a user-installed plugin (§5, P6) |

### 2.3 How other open-source players do it

- **Spotube 5.1** (Nov 2025) turned audio sources into **plugins**. YouTube, Piped,
  Invidious and JioSaavn ship as plugins, NewPipe runs on desktop, and community plugins
  exist, including hi-fi ones
  ([5.1 news](https://alternativeto.net/news/2025/11/spotube-5-1-released-with-audio-source-plugins-newpipe-integration-on-desktop-and-more),
  [plugin topic](https://github.com/topics/spotube-plugin?o=desc&s=stars)). Spotify supplies
  the catalog and plugins supply the audio, matched by title, artist and duration. That's the
  model §4 copies, with YouTube Music as the catalog instead.
- **Echo** (brahmkshatriya) is built around extensions (YouTube, Spotify, Deezer,
  Jellyfin …). Each extension declares what it can do (search, home, streams, lyrics), and
  the app routes each request to an extension that can handle it
  ([guide](https://wiki-6n2.pages.dev/guides/music/echo)). That capability split is the
  model for our provider interface.
- **Metrolist, InnerTune, Harmony Music** use one YouTube engine with client rotation, which
  is where ARIA is today.
- **SpotiFLAC** gets its lossless audio through third-party download extensions that hit
  subscription services. We decided against that (`AUDIO_HIFI.md` §1.2).

### 2.4 Matching services: Odesli / song.link

Odesli maps a link or an ISRC to the same song on other services, which would make
cross-provider matching more accurate. But keyless access is reportedly being withdrawn
(401 `PUBLIC_API_ACCESS_DEPRECATED` seen Oct 2026), the limit without a key is 10 requests a
minute, and keys come by email
([Odesli summary](https://jentic.com/apis/odesli.co/odesli),
[package note](https://packagist.org/packages/omnisong/odesli)). It's also a third party
that would see every song a listener plays. **Don't depend on it.** Match on-device with
`TrackMatcher` (§4.3) and use ISRCs where the providers give them.

## 3. Recommendation

Put providers in **three tiers**, tried in this order, and expose them as one list
listeners can reorder:

1. **Owned audio:** downloads, local files, own server (H6). These always win when they have
   the song: no network risk, often lossless.
2. **YouTube engines:** InnerTubeX (primary) → NewPipeExtractor (second engine, Android and
   desktop) → self-hosted Piped/Invidious (if configured) → `youtube_explode_dart` (last
   in-process fallback). yt-dlp is an opt-in extra on desktop.
3. **Other catalogs:** Audius, Internet Archive. Opt-in, matched by title, artist
   and duration, and **labelled** in the player ("Playing from Audius") because the recording
   may differ.

YouTube Music stays the **catalog** (search, Home, radio). Only stream resolution fans out.
That keeps the change small: no screen has to learn a second id system, and failure 3 is
solved by separating "what to play" from "where to fetch it".

Nothing unofficial against subscription services, and no hardcoded public Piped/Invidious
instances.

## 4. Architecture

### 4.1 Provider contract (Dart, `lib/domain/playback/`)

```dart
enum ProviderKind { owned, youtube, catalog }

abstract interface class StreamProvider {
  String get id;                // 'innertubex', 'newpipe', 'piped', 'audius' …
  String get label;             // shown in Settings and the player
  ProviderKind get kind;
  bool get available;           // platform, config and setting all allow it
  /// Can this provider play [song] without a search (same id space)?
  bool handles(Song song);
  /// Finds the song in this provider's catalog when ids differ (kind == catalog).
  Future<ProviderMatch?> match(Song song);
  Future<List<AudioSourceCandidate>> resolve(Song song, {bool fresh = false});
  void report(Song song, AudioSourceCandidate source, PlaybackOutcome outcome);
}
```

- Each `AudioSourceCandidate` gains `providerId` (and keeps `profileId` for the InnerTube
  client inside a provider). `describeStream` shows the provider when it isn't the primary.
- A `ProviderMatch` carries the provider's own track id, a `TrackMatch` score, and whether
  it came from ISRC or text matching.

### 4.2 Provider chain and health

`ProviderChainResolver implements RefreshablePlaybackResolver` replaces the single resolver
the session builds today, and wraps `LocalPlaybackResolver`'s remote part.

- **Order.** Owned first, then the user's order, then health. A provider that is cooling down
  sinks to the end; it isn't removed, so a song still plays if it's the only option left.
- **Health.** `ProviderHealth` lifts the idea from `AriaClientHealthMonitor` up a level:
  - Rolling success rate over the last 20 attempts per provider.
  - Cooldown after a failure: 10 min for a 403 or a block, 2 min for anything else, doubled on
    repeats up to 1 h.
  - Cleared by a success.
  - Persisted (in the `aria` blob, field `providerHealth`) so a broken provider stays down
    after a restart.
  - Inside InnerTubeX the per-client monitor keeps working; the chain only sees "InnerTubeX
    failed".
- **Budget.** The whole chain must still fit inside the controller's 17 s resolve timeout.
  - Per provider: about 6 s for the first, 4 s for the rest.
  - Start the next provider early ("hedge") when the first hasn't answered in 3 s, and keep
    the first answer to arrive.
  - Cancel the losers.
- **Failures after start.** `_recover` today refreshes once with `resolveFresh`. The chain's
  `resolveFresh(track, failed)` reports the failed source to its provider and moves on to the
  **next provider** instead of asking the same one again, keeping the position
  (`PositionedAudioEngine.playAt`). A mid-song switch changes the recording only for `catalog`
  providers, so those are skipped for a mid-song switch unless nothing else is left.
- **Gapless and prefetch.** `prepareNext` calls the same chain, so the next song is resolved
  through the healthy provider before it's needed.
- **Downloads.** `DownloadsViewModel` uses the chain too, but only `owned` and `youtube`
  providers by default; downloading from a catalog source asks first.

### 4.3 Matching across catalogs

`catalog` providers search their own service and pick a match with the existing
`TrackMatcher` (`lib/domain/entities/track_matcher.dart`). It already scores title, artist and
duration (.5/.35/.15) and rejects live, cover, remix and similar variants.

- ISRC is used when both sides have it: YouTube Music sometimes exposes it; Audius
  don't reliably. An ISRC match scores 1.
- Only `MatchConfidence.sure` (≥ .72) plays automatically. `unsure` shows up in "Try another
  source" for the listener to pick.
- Matches are cached per song id (in the `aria` blob, capped, with a 30-day TTL), including
  misses, so a song that has no match doesn't search again on every play.

### 4.4 Second YouTube engine in the core

NewPipeExtractor is Java, so it lives next to InnerTubeX in the JVM and Android parts of
`native/core`:

- **Placement.** A new `providers/NewPipeProvider.kt` in `native/core/src/jvm` + Android,
  never in common code (Kotlin/Native can't use it, so iOS gets InnerTubeX → Piped →
  `youtube_explode_dart`).
- **Method.** `resolve` takes an optional `engine` argument (`innertubex` | `newpipe`),
  answered by the same `aria/catalog` channel and sidecar protocol. One channel, one cache,
  one PO-token story.
- **Pinning.** NewPipeExtractor is pinned to an exact upstream tag (or a vetted fork commit
  for SABR), like InnerTubeX.
- **Licence.** GPL-3.0, same as InnerTubeX; no new licence obligations.
- **Size.** It adds about 2–3 MB to the APK (Rhino or its JS-free deciphering included).
  Measure in P2.

### 4.5 Remote kill switch

`update.json` (the release manifest from `docs/UPDATES.md`) gains an optional
`providers` block: `{ "disabled": ["newpipe"], "order": ["innertubex", "newpipe"] }`.

- It's read with the update check and applied the same way a user setting is (user order
  still wins).
- This lets us demote a provider that broke for everyone without shipping a build.
- No other remote config; no telemetry.

### 4.6 Settings and player UI

These follow ARIA Studio (`docs/design/DESIGN_SYSTEM.md`).

- **Settings → Playback → Sources:**
  - A reorderable list of providers: switch, label, one-line status ("Working", "Paused
    after errors · retry in 8 min", "Needs setup").
  - "Automatic" mode (default) lets health reorder. "Fixed" uses the order exactly.
  - Self-hosted Piped/Invidious and Subsonic/Jellyfin get a URL (+ credentials in the
    platform's secure storage) and a "Test" button.
  - Catalog sources (Audius, Archive) are off by default, with a line explaining that
    they may play a different recording.
- **Player:**
  - The stream line (`describeStream`) names the provider when it isn't the first one
    ("Audius · 320 kbps").
  - The track menu gets **Try another source**, listing the other providers' candidates
    (with match confidence for catalog ones). Choosing one plays it, and remembers it for that
    song if the listener ticks "Always use this".
- **Errors.** "Couldn't play from YouTube Music. Trying NewPipe…" appears as a quiet status
  line, not a dialog. A song fails outright only when every enabled provider failed. The
  message then says so and links to Sources.

### 4.7 Platform flags

`Feature.providerChain` turns on the chain and the Sources page. Each group of providers has
its own flag. All started at preview and were promoted to **stable** on 2026-12-26 on the
platforms that can run them:

| Flag | Android | Windows | macOS | iOS | Linux |
| --- | --- | --- | --- | --- | --- |
| `providerChain` | stable | stable | stable | stable | off |
| `newPipeEngine` | stable | stable | stable | off (no K/N) | off |
| `pipedSource` | stable | stable | stable | stable | off |
| `catalogSources` | stable | stable | stable | stable | off |
| `serverSources` | stable | stable | stable | stable | off |
| `ytDlpEngine` | off | stable | stable | off | off |

## 5. Phases

| Phase | What | Done when |
| --- | --- | --- |
| **P0 — Contract and chain** | `StreamProvider`, `ProviderChainResolver`, `ProviderHealth` (persisted). Existing paths are wrapped as providers: `owned` (Local/Downloads), `innertubex` (core), `explode` (legacy Dart). No user-visible change. | Unit tests: ordering, cooldowns, hedging, timeout budget, `resolveFresh` moves to the next provider, prefetch uses the chain. Same 62-failure baseline otherwise. |
| **P1 — Sources UI** | Settings → Sources (list, switches, status, Automatic/Fixed), provider name in `describeStream`, "Try another source" (YouTube providers only). | Widget tests and screen audit; design QA against DESIGN_SYSTEM. |
| **P2 — NewPipe engine** | NewPipeExtractor in `native/core` (JVM + Android), `engine` argument on `resolve`, sidecar support. | `./gradlew :app:assembleDebug`, `native/desktop test`; on a device, force InnerTubeX off and play 20 songs; record APK size delta. |
| **P3 — Self-hosted Piped/Invidious** | URL setup + Test, resolve through the instance's streams API, proxied URLs. | Plays through a local Piped in Docker; handles an instance that is down. |
| **P4 — Kill switch** | `providers` block in `update.json`, applied on update check. | Test with a fixture manifest; user order still wins. |
| **P5 — Catalog sources** | Audius and Internet Archive providers with `TrackMatcher` matching, the match cache, the "different recording" labels and Settings copy. | Matching tests on fixtures (sure/unsure/none); manual check that an unsure match never auto-plays. |
| **P6 — Own servers** | Subsonic/OpenSubsonic and Jellyfin as `owned` providers. This is H6 in `AUDIO_HIFI.md`; build it on this contract. | See AUDIO_HIFI.md H6. |
| **P7 — Optional extras** | Desktop yt-dlp engine (if `yt-dlp` and Deno are on PATH, opt-in). Plugin providers (a manifest + HTTP contract, Spotube-style) only if there's real demand. Security review first. | — |

Order: P0 → P1 → P2 first; they fix the single-library risk, which is the failure we see in
practice. P3 and P4 next. P5–P7 are extras.

## 6. Status (December 2026)

Every phase is built. The flags were promoted from preview to stable on 2026-12-26
(release builds have the chain, NewPipe, Piped/Invidious, catalogs, servers and yt-dlp). What was built, how it was checked, and what is
still open:

| Phase | Built | Checked | Open |
| --- | --- | --- | --- |
| P0 | `lib/domain/playback/stream_providers.dart` (contract), `lib/app/playback/provider_chain.dart` (`ProviderChainResolver`, `ProviderHealth`), `ProvidersViewModel`, `MusicSession._setUpProviders`. Downloads and local files stay in `LocalPlaybackResolver` in front of the chain; downloads use a chain without catalog providers. The controller reports outcomes (`PlaybackOutcomeListener`) and retries up to the resolver's budget (2). | `test/provider_chain_test.dart`: order, cooldowns, hedging, timeouts, fresh resolution, pins, persistence, controller failover. Full suite: same 62 failures as `main`. | — |
| P1 | `lib/presentation/views/settings/sources_view.dart`: Settings ▸ Music sources, settings dialog with Test, "Try another source" in the player sheet and the current song's track menu; `describeStream` names a non-primary provider. | `test/sources_view_test.dart` at phone and desktop sizes (screenshots in `build/ui-review`), screen-reader reordering, picker. | — The status line from §4.6 is built: while a song loads after a source failed, the player (under the controls, a live region), the mini player and the desktop bar read "Couldn't play from YouTube Music. Trying NewPipe…" (or "… is slow. Trying … too…", "… doesn't have this song. Trying ……"). Resolving ahead stays quiet. A song no source can play shows "This song isn't available from any source." |
| P2 | `native/core/src/jvm/.../NewPipeEngine.kt` (NewPipeExtractor v0.27.2, OkHttp downloader); `resolve` takes `engine`; iOS answers `engine_unavailable`. | `:app:assembleDebug`, `native/desktop test installDist`; a live sidecar resolve returned 5 audio streams and the first answered a ranged GET with 206. About 3.8 MB of jars before R8 (extractor, Rhino, jsoup, protobuf-lite, nanojson). | Not yet played on an Android device with InnerTubeX turned off. The Kotlin/Native build (iOS) was not run here; its runtime only gained a `coreStreamEngine` stub. |
| P3 | `PipedProvider`, `InvidiousProvider` (`local=true`), URL setup + Test. | Mock HTTP tests. | Not tried against a real self-hosted instance. |
| P4 | `providers` block in `update.json` (`ReleaseInfo.disabledProviders`/`providerOrder`), applied from every update check and once per launch where there are no in-app updates; signed manifests only. CI reads the `UPDATE_PROVIDERS` repository variable. | Parse test; view-model test that the listener's order wins. | — |
| P5 | `AudiusProvider` (`app_name=ARIA`, optional `AUDIUS_API_KEY`), `InternetArchiveProvider` (FLAC first) `ProviderMatchCache` (30-day hits, 1-day misses, persisted as `providerMatches`). | Mock tests, plus a live probe: Audius and Archive streams answered 206 with audio. The probe found re-uploads scoring as sure matches, so a catalog row must now credit the song's artist in its own artist field to be sure. | Internet Archive search matches item titles, so songs inside concert recordings (Live Music Archive) are rarely found. |
| P6 | `SubsonicProvider` (token auth, `format=raw`), `JellyfinProvider` (sign-in, static stream), as `owned` providers matched by title, artist and length. Passwords live under `aria.providerSecrets`, outside the `aria` blob and backups (plain preferences, not an encrypted store). | Mock tests, including that the password is never sent. | Browsing the server's own library (H6 in `AUDIO_HIFI.md`) is not built: the server is only a playback source for songs found elsewhere. |
| P7 | `YtDlpProvider` (desktop, opt-in, `--dump-json -f bestaudio`). | Parse and failure tests with a fake process. | Plugin providers are not built (only on demand, after a security review). |

## 7. Risks and rules

- **Same upstream.** A second YouTube engine does not help when YouTube blocks the IP or
  account-gates everything. Only owned audio, self-hosted proxies and other catalogs help
  then.
- **Wrong recordings.** Catalog providers can play a cover or a live take. Only `sure` matches
  auto-play, they're labelled, and they never replace a song mid-play.
- **Licences.** NewPipeExtractor and InnerTubeX are GPL-3.0, which is compatible with how
  ARIA ships them today. Keep the notices current in the licence page.
- **Terms.** Official APIs only for non-YouTube services (Audius, Archive, the user's
  own servers). No scraped client ids, no subscription-service download endpoints, no bundled
  public instance lists.
- **Keys.** Audius keys are app-level and not secret in the usual sense, but they
  still go through build config, never the repo.
- **Battery and data.** Hedged requests cost extra calls. Hedge only on the first play of a
  song, never on prefetch.
- **Privacy.** No third-party matching service (§2.4). Self-hosted URLs and credentials stay
  on device.
