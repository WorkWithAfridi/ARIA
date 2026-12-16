# Stillwave UI completion and verification

The source folder contains **33 PNG exports** directly under `design/`; there is no `design/references/` directory. The exports were reviewed as a full inventory and the screen designs compared with rendered Flutter captures. The application bundles only cropped individual artwork and the Inter font, never exported screen PNGs.

## Reference inventory

| Export | Implementation and route |
| --- | --- |
| Home.png | HomePage: continue listening, recent albums, favorites and discovery |
| Albums.png | Library > Albums: adaptive two/three/four-column artwork grid |
| Album.png | Album detail: compact artwork header, play/shuffle and album tracks |
| Artist.png | Artist detail: artwork header and related top songs |
| Favorites.png | Library > Liked Songs: shared favorites collection |
| Playlists.png | Library > Playlists: artwork rows, counts and create action |
| Playlist.png | Playlist detail: play/shuffle, edit, remove and add songs |
| Now playing.png | NowPlaying: shared transport, seek, device, EQ and queue |
| Queue.png | QueuePage: pinned current track, reorderable upcoming songs, clear/remove and keyboard actions |
| Track menu.png | Track bottom sheet: play now/next, queue, playlist, favorite, artist, album and download |
| Equalizer.png | EqualizerPage: enable, presets, five labeled frequency bands, reset and save |
| Presets.png | Dedicated Equalizer presets screen with selected state and Custom recall |
| Audio output.png | Dedicated Audio output screen; selection appears in player |
| No internet.png | Settings > System status > No internet; retry and offline-library recovery |
| Playback failed.png | Settings > System status > Playback failed; actual shared player error and retry |
| Audio feature unsupported.png | Settings > System status > Audio processing; dedicated unsupported state |
| Mini-player.png | MiniPlayer in shell and collection navigation, synced track and progress |
| Mobile navigation.png | AppNavigation: phone bottom navigation with selected labels/icons |
| Desktop sidebar.png | AppNavigation: desktop/tablet rail with focus traversal |
| Track row with artwork.png | TrackRow: artwork, title, artist, selected playback and overflow action |
| Search field.png | SearchPage: clearable local search with focus styling and result categories |
| Playback control group.png | PlaybackControls: previous, play/pause, next, shuffle and repeat |
| Progress slider.png | Shared seek/progress colors and semantic time labels |
| Equalizer band.png | Rotated slider bands: enabled/disabled, values and focus interaction |
| Settings row.png | Styled settings/detail rows with meaningful destinations and selected values |
| Switch.png | Shared switch theme; preferences and EQ enabled/disabled states |
| Primary button.png | Shared filled, tonal, focus, disabled and pressed button states |
| Icon button.png | Shared accessible icon buttons and selected transport states |
| Icon.png | Flutter built-in Material icons selected to match the source iconography |
| Artwork.png | Twelve individual locally bundled covers, reused through stable artwork IDs |
| Foundations.png | Inter typography, semantic ink/paper/surface/status colors, spacing and radii |
| Cover and Guide.png | Monochrome Glass visual direction and lime progress/selection accents |
| Frame 1.png | Navigation, responsive and unavailable-state handoff guidance |

## Additional requested screens and flows

- Splash, loading and onboarding, with first-launch preference.
- Search landing, suggestions, recent history, category results and no results.
- Library overview, artists grid, downloads and offline library.
- Create/rename/delete playlist dialogs, validation and duplicate prevention.
- Add/remove tracks and stable playlist identity through renaming.
- Appearance, light/dark/system themes, playback and download preferences.
- Empty favorites/downloads/playlists/queue and offline Home/Search states.
- Download progress, completion, cancellation and removal.

## Verification evidence

- `dart format lib test`: clean formatting; `flutter analyze`: no issues.
- Final full test run: **37 tests passed**.
- Final release web build succeeded. Live production browser review covered phone Home/player/EQ and the wide two-column player. Browser resource inspection reported zero external resource requests; CanvasKit loaded from the local build.
- Focused state and widget tests in `test/`: all eight requested journeys, queue semantics, repeat/end behavior, playlist editing, downloads/cancellation, persistence, history and relationships.
- Screen sweep: 20 reference/derived destinations plus all four primary tabs and playback error, at 320x568, 390x844, 673x841, 1024x768, 1440x900 and 1920x1080 in light/dark themes.
- Additional 1.6x text-scale layout checks on compact phone and desktop.
- Keyboard transport, Tab focus and Select activation checks.
- Optional repeatable screenshots: `flutter test test/screen_audit_test.dart --dart-define=CAPTURE_UI=true`, saved under `build/ui-review/`.
- Release web build: `flutter build web --no-web-resources-cdn`. Artwork, font and renderer resources are local.

## Architecture and API handoff

- `lib/models.dart`: local catalog, album/artist relationships, stable IDs and MusicRepository interface.
- `lib/state/session.dart`: shared mock transport, queues, library, downloads and preferences.
- `lib/theme.dart` and `lib/widgets.dart`: reusable visual foundation and navigation.
- `lib/search.dart`, `lib/library.dart`, `lib/player.dart`, `lib/audio.dart`, `lib/settings.dart`: feature screens.
- `lib/main.dart`: app setup, safe foldable display segment, responsive shell and Home.

For the API phase, implement MusicRepository for catalog/search, then replace the MusicSession transport boundary with a real playback adapter. UI subscriptions remain on the feature Cubits. No prior YouTube Music services or Git repository existed in the supplied workspace.

## Platform scope

Flutter runners are present for Android, iOS, web, Windows, macOS and Linux. Phone navigation, responsive grids, wide Home/player columns, rails, safe foldable display segments and keyboard/TV focus are implemented. Native Android and physical TV/foldable testing have not been performed. Windows plugin builds require symlink support/Developer Mode; Apple builds require Xcode on macOS, and Linux requires its native toolchain. The available web target and Flutter renderer tests provide the verified runtime/layout evidence. Playback intentionally simulates music without streaming or emitting audio.
