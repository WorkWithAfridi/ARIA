# Architecture

## State ownership

| Cubit | Owns |
| --- | --- |
| PlaybackCubit | Current track, real engine progress or demo timer, transport, queue, recent playback |
| LibraryCubit | Likes, playlists, stable playlist IDs, track membership |
| DownloadsCubit | Completed downloads, progress, cancellable simulation timers |
| PreferencesCubit | Theme, quality, offline mode, Wi-Fi download preference |
| EqualizerCubit | Enabled state, selected preset, bands, saved Custom preset |
| SearchCubit | Debounced async query, loading/results/errors, result category, search history |
| CatalogCubit | Discovered and persisted track metadata, Home loading/recovery |
| NavigationCubit | Active primary tab |
| IntroCubit | Intro loading/page/completion and replay |
| PlaylistFormCubit | Create/rename validation feedback |

Each feature file keeps its state beside its Cubit. State collections are unmodifiable, including nested playlist lists. Actions create new snapshots; the UI cannot mutate feature state directly.

`MusicSession` is a coordinator, not another state notifier. It exposes the features, coordinates playback availability with offline/download preferences, and persists a combined snapshot. `SessionScope` owns the Bloc provider wiring; the session explicitly closes its Cubits and timers. The app's theme subscribes only to theme selection. Primary navigation subscribes only to the navigation Cubit. Progress widgets subscribe to playback progress; track metadata selectors exclude timer-only changes.

## Persistence

`shared_preferences` retains the `stillwave` JSON key so existing likes, playlists, downloads, history, EQ and settings survive the migration. Writes are debounced and serialized. Position, in-progress download percentages, and transient navigation/query state are not written on every tick. Intro completion uses `intro_version`, with the old welcome flag retained for compatibility. Corrupted stored data cannot block startup.

## UI and motion

- Monochrome ink/paper surfaces, Inter typography, lime progress and selection accents.
- Compact padding and spacing with accessible controls and large-text adaptation.
- Artwork grids scale from two columns to denser desktop grids.
- Home and Settings use two columns where space permits; wide players show the existing upcoming queue.
- Tab transitions retain the IndexedStack and page state.
- Shared entrance, route, artwork and transport-icon transitions use short curves; reduced-motion settings remove these transitions.
- The intro uses three illustrated pages with Next, Back, Skip, page navigation and a replay entry in Settings.

## Data and future APIs

`MusicRepository` is asynchronous; `YoutubeMusicRepository` is the live implementation and `MockMusicRepository` keeps the offline design demo deterministic. `main()` selects live mode unless `STILLWAVE_DEMO=true`. `MusicSession.live()` composes the repository, streaming request coordinator and just_audio engine, while the existing feature Cubits continue owning UI state.

Live player snapshots drive playback status, progress and duration. The mock timer never advances live playback. Search and playback requests guard against stale completion. Discovered remote metadata is retained for favorites/playlists; temporary signed audio URLs are resolved afresh and never persisted. See [streaming details](STREAMING.md) for the adapted client strategy and platform limits.

Bundled covers and the font are app assets. The exported design directory and the obsolete reference inventory have been removed.

## Verification scope

Tests cover playback and queue behavior, library and playlist editing, download completion/cancellation, legacy persistence, search and navigation, immutable snapshots, selective rebuilds, intro completion/replay, reduced motion, and keyboard/focus behavior. The screen matrix includes small phone, phone, foldable-size, tablet, desktop and TV-size viewports in both themes, plus large-text checks. Native hardware validation is separate from these layout tests.
