# Architecture

Stillwave is organized in Clean Architecture layers with MVVM-style presentation state. `lib/main.dart` is the public Flutter entry point; `lib/app/app.dart` composes the application and wires the layers.

## Layer map

| Layer | Location | Responsibility |
| --- | --- | --- |
| App | `lib/app/` | Composition root, `MusicSession` coordination and playback request lifecycle |
| Core | `lib/core/` | Shared visual theme and motion behavior |
| Domain | `lib/domain/` | Music entities, repository contracts, and audio engine/resolver contracts |
| Data | `lib/data/` | YouTube Music browse/search adapter, mock repository, and just_audio engine adapter |
| Presentation | `lib/presentation/` | Feature ViewModels, screens, and reusable widgets |

```mermaid
flowchart LR
  UI[Views] --> VM[Feature ViewModels]
  VM --> APP[MusicSession / playback coordinator]
  APP --> PORTS[Domain contracts]
  DATA[Data adapters] --> PORTS
  ROOT[App composition root] --> UI
  ROOT --> VM
  ROOT --> APP
  ROOT --> DATA
```

`presentation/views` are UI-only page and widget trees. `presentation/viewmodels` owns screen state and user actions through Cubits. The old `*Cubit` type names remain as aliases for source compatibility; new code should use the `*ViewModel` names. `SessionScope` provides the feature ViewModels to views, and views use selectors for targeted rebuilds.

The current migration keeps these files in one Dart library assembled by `app/app.dart` so existing cross-file private helpers and public imports continue to work. The folder and responsibility boundaries are in place, while compiler-enforced per-layer imports are a follow-up isolation step.

## State ownership

| ViewModel | Owns |
| --- | --- |
| PlaybackViewModel | Current track, engine progress or demo timer, transport, queue, recent playback |
| LibraryViewModel | Likes, playlists, stable playlist IDs, track membership |
| DownloadsViewModel | Completed downloads, progress, cancellable simulation timers |
| PreferencesViewModel | Theme, quality, offline mode, Wi-Fi download preference |
| EqualizerViewModel | Enabled state, selected preset, bands, saved Custom preset |
| SearchViewModel | Debounced query, loading/results/errors, result category, search history |
| CatalogViewModel | Discovered metadata, Home shelves, loading and recovery |
| TrackThemeViewModel | Current artwork palette, bounded seed cache and stale-extraction guards |
| NavigationViewModel | Active primary tab |
| IntroViewModel | Intro loading/page/completion and replay |
| PlaylistFormViewModel | Create/rename validation feedback |

State collections are unmodifiable, including nested playlist lists. Actions create new snapshots; the UI cannot mutate feature state directly.

`MusicSession` is an application coordinator, not another state notifier. It exposes feature ViewModels, coordinates playback availability with offline/download preferences, and persists a combined snapshot. It closes its ViewModels, timers, repository, and engine. The app root owns `TrackThemeViewModel` and listens to it alongside preferences; navigation listens to its ViewModel, progress widgets subscribe to playback progress, and track metadata selectors exclude timer-only changes.

`TrackThemeViewModel` observes playback state but starts artwork work only when the selected artwork changes. It resolves a 96-pixel image through the shared artwork cache, quantizes sampled colors with Material Color Utilities off the UI isolate, and ranks a seed with Material's color scoring. A 32-entry LRU cache avoids reprocessing previously played covers. The composition root builds light and dark Material 3 Expressive schemes from that seed, and Flutter animates the app-wide theme between tracks. Dynamic track colors are enabled by default and can be disabled in Appearance; dark brightness is the default and remains user-selectable. Reduced-motion accessibility disables theme animation.

## Discovery and playback data flow

`MusicRepository` and `HomeDiscoveryRepository` are domain contracts. `YoutubeMusicRepository` implements catalog search, source resolution, and home discovery. Search uses YouTube Music's no-key InnerTube search endpoint and falls back to the existing YouTube search extractor if that endpoint errors or returns no playable rows; returned video IDs go through the existing playback resolver. The no-key home discovery adapter calls YouTube Music's undocumented public InnerTube browse endpoints for home, charts, and Explore. It follows a bounded number of playlist/album cards to their track rows, then fills sparse shelves with parallel search queries. Once plays or likes reveal a taste profile, the app also fetches a “Made for you” search shelf from the leading artists. Local rankings combine artist affinity, likes, play counts, and recency; a debounced refresh updates the shelf when the leading artist profile changes. The feed stays separate from search state and metadata is registered in `CatalogViewModel` for favorites and playlists. Browse endpoint responses can change, so the app falls back to searches.

`PlaybackResolver` resolves temporary audio candidates at play time. `StreamingPlaybackController` coordinates generations, stale requests, retry, and user-facing errors. `JustAudioEngine` adapts the platform player to `AudioEngine`. The existing UI and library ViewModels remain provider-neutral. Temporary signed stream URLs are not persisted.

`main()` selects live mode unless `STILLWAVE_DEMO=true`. Live mode composes `YoutubeMusicRepository` with `JustAudioEngine`; the demo uses `MockMusicRepository` and a simulated playback timer.

## Persistence

`shared_preferences` retains the `stillwave` JSON key so existing likes, playlists, downloads, history, EQ, and settings survive the migration. Writes are debounced and serialized. Position, in-progress download percentages, and transient navigation/query state are not written on every tick. Intro completion uses `intro_version`, with the old welcome flag retained for compatibility. Corrupted stored data cannot block startup.

## UI and motion

- Material 3 Expressive palettes adapt to current-track artwork; Inter typography and shared compact components retain Stillwave's visual identity.
- The player uses an artwork-led `SliverAppBar` cover mode and a separate lyrics mode with the active line centered and transport controls pinned to the bottom.
- Compact spacing with accessible controls and large-text adaptation.
- Artwork grids scale from phone layouts to denser desktop grids.
- Home and Settings use two columns where space permits; wide players show the upcoming queue.
- Tab transitions retain the IndexedStack and page state.
- Shared entrance, route, artwork and transport-icon transitions use short curves; reduced-motion settings remove these transitions.
- The intro uses three illustrated pages with Next, Back, Skip, page navigation and a replay entry in Settings.

## Verification scope

Tests cover playback and queue behavior, library and playlist editing, download completion/cancellation, legacy persistence, search and navigation, immutable snapshots, selective rebuilds, intro completion/replay, reduced motion, and keyboard/focus behavior. The screen matrix includes phone, foldable, tablet, desktop and TV-size viewports in both themes, plus large-text checks. Native hardware validation is separate from layout tests.
