# Architecture

ARIA is organized in Clean Architecture layers with MVVM-style presentation state. `lib/main.dart` is the public Flutter entry point; `lib/app/app.dart` composes the application and wires the layers.

## Layer map

| Layer | Location | Responsibility |
| --- | --- | --- |
| App | `lib/app/` | Composition root, `MusicSession` lifecycle, application ports, playback use cases, session persistence and discovery coordination |
| Core | `lib/core/` | Platform feature flags, shared theme, and motion behavior |
| Domain | `lib/domain/` | Music entities (including their JSON/row factories), repository contracts, and audio engine, resolver and preview contracts. Depends on nothing else in `lib/` |
| Data | `lib/data/` | `repositories/` implement the domain contracts (streaming catalog, lyrics, demo); `datasources/` wrap platform channels and HTTP (`catalog_platform.dart`, widgets, permissions, backup files, discovery); `audio/` adapts the native Media3, just_audio and media_kit engines |
| Presentation | `lib/presentation/` | `viewmodels/` (Cubits, one per feature), `views/` (screens by feature) and `widgets/` (shared UI) |

```mermaid
flowchart LR
  UI[Views] --> VM[Feature ViewModels]
  VM --> APP[Application use cases and ports]
  VM --> DOMAIN[Domain models and contracts]
  APP --> DOMAIN
  DATA[Data adapters] --> APP
  DATA --> DOMAIN
  ROOT[App composition root] --> UI
  ROOT --> VM
  ROOT --> APP
  ROOT --> DATA
```

`presentation/views` are UI-only page and widget trees. `presentation/viewmodels` owns screen state and user actions through Cubits. The old `*Cubit` type names remain as aliases for source compatibility; new code should use the `*ViewModel` names. `SessionScope` provides the feature ViewModels to views, and views use selectors for targeted rebuilds.

Domain uses its own Dart library at `lib/domain/domain.dart` and has no Flutter dependency. Playback, autoplay, sleep timer, catalog, Home chips, search, library, library browsing, onboarding, providers, downloads and local library state have ViewModels with explicit imports. The app re-exports their public APIs through `main.dart`. Existing screens and several adapters still use the `app/app.dart` part library.

- `domain` never references `data`, `app` or `presentation` types.
- `data` implements domain contracts and application ports using platform or persistence adapters.
- Views read ViewModel state and call actions, including cross-feature actions exposed by the session. Standalone ViewModels depend on domain, application use cases and ports, and nonvisual core utilities.
- Only `app` composes concrete data implementations.

## Session boundaries

- `PlaybackEngineBindings` connects optional equalizer, output, and transport capabilities to playback state and hides duplicate updates. `StreamingPlaybackController` owns request generations and engine state. `LocalPlaybackResolver` reads offline files through `DownloadedTracks`.
- `RelatedTrackCache` owns freshness, in-flight deduplication, fallbacks and bounded caching behind the catalog contracts. Home refresh combines those results with catalog and chip ViewModels in `home_refresh.dart`. Explore has its own session adapter in `explore_host.dart`.
- `session_snapshot.dart` assembles and restores feature state. `SessionPersistence` debounces encoding, serializes writes, and uses a `SettingsStore`. `LibraryBackupCodec` reads both the current and legacy library formats. `library_backup.dart` merges entries through library and catalog state owners.
- `IntroStore`, `ProviderSecretStore`, `DownloadsGateway` and `LocalLibrarySource` are composed in the app. The data adapters own preference keys, method-channel payloads and platform errors. `Song` stores artwork identifiers while Studio owns visual fallback colours.

`test/architecture_test.dart` enforces the independent domain and the import direction of standalone ViewModels. Apply these boundaries when converting features that still use the app's shared library.

## State ownership

| ViewModel | Owns |
| --- | --- |
| PlaybackViewModel | Current track, engine progress or demo timer, transport, queue (with its source, user-queued and autoplay sections, play history, shuffle order and repeat mode), resume position, recent playback, play counts and the listening event log (qualified plays and skips, autoplay flagged). Prepares the next song for gapless playback |
| AutoplayViewModel | Endless queue: pages the seed's radio when fewer than five songs are left, filters and spaces artists, reseeds after skips, remembers each song's seed. See `docs/PLAYER_QUEUE.md` |
| SleepTimerViewModel | Timed (15–60 min) or end-of-track sleep timer |
| LibraryViewModel | Likes, playlists, stable playlist IDs, track membership, songs/artists hidden from Home |
| DownloadsViewModel | Saved files, download options, transfer progress, cancellation, and errors |
| PreferencesViewModel | Theme, quality, offline mode, Wi-Fi download preference |
| EqualizerViewModel | Enabled state, live processing status, ten-band curves, named presets, preamp, automatic headroom, mono, hold-to-compare, current output and per-output presets |
| SearchViewModel | Debounced query, loading/results/errors, result category, search history and recently opened items (`recentItems`) |
| LibraryBrowseViewModel | Library filter, sort, grid/list layout and text query; filter, sort and layout persist as `libraryView` |
| CatalogViewModel | Discovered metadata, Home shelves, loading and recovery |
| TrackThemeViewModel | Current artwork palette, bounded seed cache and stale-extraction guards |
| HomeChipViewModel | Provider mood/activity chips on Home, the selected chip and its shelves |
| NavigationViewModel | Active primary tab: Home, Search, Library or Explore. Player is a bar slot that opens its route; Settings opens from the header gear |
| ExploreViewModel | The Explore feed: card buffer and index, preview status, mode, loop, seen songs and Thompson-sampling arm statistics. Plays clips through a `PreviewEngine` and reads taste through the session's `ExploreHost` adapter. See `docs/EXPLORE.md` |
| IntroViewModel | First-launch routing; onboarding steps (welcome, tour, taste, setup); genre artist grid, artist and song search and picks; building progress; completion; What's new; replay. See `docs/ONBOARDING.md` |
| PlaylistFormViewModel | Create/rename validation feedback |

`LibraryViewModel` also keeps `libraryAddedAt` (when likes and saved collections were added) and `playlistMeta` (playlist description, cover song, timestamps); both are optional in old snapshots. Search and Library projections live in `lib/app/session/search_feed.dart` and `library_feed.dart`; see `docs/SEARCH_LIBRARY.md`.

State collections are unmodifiable, including nested playlist lists. Actions create new snapshots; the UI cannot mutate feature state directly.

`MusicSession` is an application coordinator, not another state notifier. It exposes feature ViewModels, coordinates playback availability with offline/download preferences, and persists a combined snapshot. It closes its ViewModels, timers, repository, and engine. The app root owns `TrackThemeViewModel` and listens to it alongside preferences; navigation listens to its ViewModel, progress widgets subscribe to playback progress, and track metadata selectors exclude timer-only changes.

`TrackThemeViewModel` observes playback state and starts artwork work when the selected artwork changes. It resolves a 96-pixel image through the shared artwork cache, quantizes sampled colors with Material Color Utilities off the UI isolate, and ranks a seed with Material's color scoring. A 32-entry LRU cache avoids reprocessing previously played covers. The composition root passes the seed to the Studio theme for artwork ambience, while the shell uses monochrome roles. The Appearance preference controls this effect. Reduced motion disables theme animation.

## Discovery and playback data flow

`MusicRepository` and `HomeDiscoveryRepository` are domain contracts. `YoutubeMusicRepository` implements catalog search, source resolution, home discovery, and related-track lookup. The live Home adapter loads YouTube Music's provider shelves; its query and personalized arguments do not currently personalize those shelves. ARIA builds its personal feed locally rather than presenting the provider's anonymous feed as listening-based recommendations.

> **Update:** Home ranking now uses time-decayed scores from a listening event log, skip and hide signals, daily rotation and a memoised feed. See [HOME_RECOMMENDATIONS.md](HOME_RECOMMENDATIONS.md) for the current behaviour; the paragraph below describes the earlier fixed-weight model.

`MusicSession.homeFeed` projects available catalog tracks, successful-play counts, ordered recent history, likes, and cached related-track results into a playable mix and bounded shelves. Familiar tracks combine recency, capped play frequency, and likes. Discoveries exclude played/saved tracks and rank by artist affinity and related-track overlap across listening seeds. Results have stable ties and video-ID deduplication within each shelf. Quick picks alternate familiar tracks with unplayed recommendations from related music, familiar artists, and contextual search results, targeting six unique songs. Artist variety is preferred, with a soft quota so narrow tastes can still fill the grid. Sparse results use both visible columns instead of leaving an entire column blank. Provider and related-song explanation shelves retain their own taste-ranked entries even when those tracks also appear in Quick picks; removing those overlaps would strip the personalized entries from Trending. The mix intentionally combines familiar tracks with discoveries. Explanations identify actual listening/like seeds; no genre, mood, time-of-day, completion, or skip preferences are inferred without corresponding data. Fresh live installs defer generic discovery until onboarding chooses a song. A persisted `tasteSeed` supplies initial affinity and related-track seeds without writing plays, recent history or likes. Seeded refreshes search around the selected song (and later listening anchors) while independently fetching provider Home shelves. Trending and new-music shelves keep their provider titles and rank tracks using familiar-artist affinity, related tracks, and related artists. Other provider shelves also remain available after personalization, ordered by taste relevance. Provider and personal requests have separate failure handling and preserve useful cached results when either source fails. Before real listening evidence exists, the personal mix and grids admit only the chosen song, its targeted search results, related tracks, and typed discovery; unrelated cached catalog tracks are excluded from that personal pool. Provider trend and discovery shelves remain separate so broader discovery does not replace the personal mix. If discovery fails, the selected song remains available with a retry message. Existing users without a seed retain catalog/provider discovery with explicit labels. Offline projections include only supported downloaded local tracks.

Related music warms from up to five recent/frequent/liked seeds (including the onboarding choice) on launch and refresh, and automatically on successful track changes or new likes. Cached results are reused. Empty, invalid, unsupported, or failed related-radio results fall back to a bounded song search using the seed artist and title. Only valid stream tracks are accepted; seed repeats and duplicate video IDs are excluded. Recommendation overlap is weighted by each seed’s recency, frequency and preference score so new listening can change Quick picks without a manual refresh. Requests are bounded by timeouts, duplicate in-flight seeds are suppressed, and optional failures retain the cached feed. Plays, likes, catalog changes, and availability changes rebuild Home; position-only updates do not recompute rankings. Existing persisted history and related tracks restore the feed. Optional `homeDiscoveryItems` caches up to 24 typed artist, album and playlist cards; older snapshots without that field remain supported. Search state remains separate from Home discovery. On launch and pull-to-refresh, Home also requests typed artist, album and playlist results for a leading taste artist (or a recent search/discovery query). These optional, bounded requests have independent stale-result guards, retain cached cards on failure, and never run from progress ticks. Home blends these provider entities with artists and real albums represented in available tracks, provider playlist provenance, and saved local playlists. Familiar and unexplored entities alternate, with albums and playlists balanced within those groups. Missing remote album IDs are not turned into fabricated releases; artist portraits use provider artwork or a neutral placeholder. Cards open the existing collection screen without changing playback. Offline grids exclude remote-only cards and browse filtered saved-track snapshots.

`MusicSession.libraryFeed` projects saved playlists, liked music, listening history, downloaded tracks and the starting song into collection previews. It includes known albums and artists connected to that evidence rather than displaying the entire anonymous catalog. Album previews require real provider album IDs for stream tracks; artist images use real provider portrait metadata or a neutral placeholder. Home and Library share the domain `CollectionPreview` model and flat `CollectionPreviewGrid` widget. Library search/filter/sort state is local and does not write search history or trigger provider discovery. Offline previews contain only playable downloaded tracks and open filtered snapshots.

The YouTube repository attaches authoritative album/playlist context to collection tracks when provider rows omit it, retaining collection names/artwork across continuations in a bounded 32-entry metadata cache. Catalog registration preserves previously known album, artist and playlist metadata when a later search/radio row has less detail. This keeps listened collections available in Library without fabricating releases.

`PlaybackResolver` resolves temporary audio candidates at play time. `StreamingPlaybackController` coordinates generations, stale requests, retry, and user-facing errors. `NativeMedia3AudioEngine` adapts the Android background service; `JustAudioEngine` adapts the other platform players to `AudioEngine`. Optional remote-transport and transition contracts keep Android session lifetime and external commands behind the playback boundary. The existing UI and library ViewModels remain provider-neutral. Temporary signed stream URLs are not persisted.

`main()` selects live mode unless `ARIA_DEMO=true`. Live mode composes `YoutubeMusicRepository` with `JustAudioEngine`; the demo uses `MockMusicRepository` and a simulated playback timer.

## Home screen widgets

`MusicSession` owns a `WidgetSync` (`lib/app/session/widget_sync.dart`) that projects playback, library, downloads, preferences and the Home feed into one JSON snapshot for the Android widgets and writes it through `WidgetBridge`. It is change-only and debounced (300 ms for playback, 2 s for the rest) and ignores position, so progress ticks never cost a push. Taps return as `WidgetCommand`s: the session runs them against the same playback, library and Home owners the UI uses, and `open` commands go to the app root, which navigates. Play state lives natively. See [WIDGETS.md](WIDGETS.md).

## Persistence

`shared_preferences` retains the `aria` JSON key so existing likes, playlists, downloads, history, EQ, and settings survive the migration. Writes are debounced and serialized. Position, in-progress download percentages, and transient navigation/query state are not written on every tick. Intro completion uses `intro_version`, with the old welcome flag retained for compatibility. Corrupted stored data cannot block startup.

Explore fields (all optional): `exploreSeen`, `exploreArms`, `exploreMode`, `exploreLoop`. Listening events may carry `x: true` (an Explore preview). `lastBackupAt` records the last library backup.

Queue fields (all optional): `repeatMode` (the old `repeat` bool is still written and read), `autoplay`, `queueSource`, `userQueued`, `autoplayQueued`, `playbackHistory`, `playbackPosition` (resume point). Sound fields: `monoAudio`, `perOutputEq`, `outputPresets`; `bands` and preset curves are ten values, and five-value snapshots are expanded on restore.

## UI and motion

The visual rules live in `docs/design/DESIGN_SYSTEM.md`; read it before any UI change.

- Studio uses monochrome roles and limits artwork ambience to Now Playing, album, playlist and mix headers, and Explore. The typography uses Manrope and Inter with a Space Grotesk wordmark, alongside Phosphor light icons and shared compact components.
- All app bars use transparent backgrounds, zero scrolled-under elevation and no surface tint; shared detail headers force material transparency so scrolling never adds an opaque/tinted band. The player shares Home’s blurred current-artwork backdrop in cover and lyrics modes, with a transparent pinned header and transport controls pinned in lyrics mode.
- The mini-player occupies its own row directly above compact navigation (or below content beside a navigation rail), leaving scrollable content unobscured. Compact navigation strips inherited top insets so a detail header cannot add blank space above its tabs.
- Playlist/mix/album pages use responsive artwork-led headers, compact metadata, numbered tracks and flat Play/Shuffle controls. Mixed playlists can build a collage from four distinct covers when no official artwork exists. Local playlists expose Add tracks alongside playback controls. Artist pages use real portraits or neutral placeholders, keep top songs before release/related-artist cover grids, and place expandable biography text below the music. Track counts/durations reflect available data and pagination.
- Library uses cover-led shortcuts and collection grids with category chips, local search, alphabetical sorting, playlist creation and shuffled likes. Collection covers open existing album/artist/playlist routes without autoplay.
- Settings uses flat, transparent icon rows, inline switches, section headings and subtle dividers, with two columns where space permits. No card groups cover the shared artwork background; equalizer controls and settings recovery screens use the same flat treatment.
- Compact spacing with accessible controls and large-text adaptation.
- Artwork grids scale from phone layouts to denser desktop grids.
- Home leads with a personal mix playlist that opens for browsing before playback, followed by compact quick picks and explained listening and discovery shelves. Section actions use View all to open an immutable playlist snapshot, preserving the current queue and playback until the user chooses Play or a song. Artist and album/playlist grids combine familiar and newly discovered entities in two to four columns. Horizontal artwork strips adapt to available width; wide players show the upcoming queue.
- Tab transitions retain the IndexedStack and page state.
- Shared entrance, route, artwork and transport-icon transitions use short curves; reduced-motion settings remove these transitions.
- Onboarding (see `docs/ONBOARDING.md`) has four steps over a drifting album wall: welcome (with backup restore), a feature tour, a taste picker (genre artist grid with related-artist expansion, artist and song search) and setup (theme, audio, notifications, widgets), followed by a building checklist. `MusicSession.seedTaste` follows picked artists and seeds Home from up to 8 interleaved songs (`tasteSeed` + `extraTasteSeeds`). Completion writes introduction version 4; versions 2–3 and legacy `welcomed` are still accepted. Upgrading users see a one-time What's new sheet. Reduced motion, keyboard resizing and large text are supported.

## Verification scope

Tests cover playback and queue behavior, library and playlist editing, download completion/cancellation, legacy persistence, search and navigation, immutable snapshots, selective rebuilds, intro completion/replay, reduced motion, and keyboard/focus behavior. The screen matrix includes phone, foldable, tablet, desktop and TV-size viewports in both themes, plus large-text checks. Native hardware validation is separate from layout tests.

Generated Home playlists use `GeneratedPlaylistViewModel` rather than treating a six/eight-item shelf preview as the full collection. The view model retains a stable snapshot, consumes provider radio continuations, fills toward 30 unique tracks, appends further batches and ignores late responses after close. Search similarly preserves All/category continuations and retains loaded results on pagination errors. The shared mini-player keeps a clipped artwork wash, background blur and translucent fill, with its existing inset placement above navigation.

On Android, `AriaApplication` owns one engine and its bridges so queue orchestration survives activity detachment. `AriaPlaybackService` explicitly registers its session, publishes Media3's notification/lock-screen metadata and standard controls, and retains the session during bounded source transitions. External queue commands are generation-tagged and sent to PlaybackViewModel; notification state stays native. Explicit stop/failure releases playback resources. The existing audio-focus and unplug handling remain enabled, with native network wake support for screen-off playback.
