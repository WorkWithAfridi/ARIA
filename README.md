# Stillwave

A compact Flutter music player prototype with local mock music, Bloc/Cubits, and the Monochrome Glass design system.

## Run

    flutter pub get
    flutter run

For a connected Android phone:

    flutter devices
    flutter run -d <device-id>

For a web release with local renderer resources:

    flutter build web --no-web-resources-cdn

Playback and downloads are local simulations. No account, API key, backend, or streaming connection is required. Artwork and Inter are bundled locally; exported design screens are not included.

## App structure

Each feature owns an immutable Cubit state under `lib/state/`: playback, library, downloads, preferences, equalizer, search, navigation, and intro. Playlist forms have a small validation Cubit. `MusicSession` coordinates the features and preference storage. `SessionScope` provides the Cubits; `SessionView` uses explicit BlocBuilder/BlocSelector subscriptions so progress ticks stay local to transport widgets.

The UI includes a three-step animated introduction, Home/discovery, categorized search/history, albums/artists, favorites, playlist editing, a player and queue, EQ/presets, mock devices, downloads/offline library, and settings. The intro is skippable and replayable from Settings.

The compact layout uses 16 px page padding, smaller artwork strips, denser rows, adaptive grids, and two-column Home/Settings/player layouts on wider screens. Route, tab, artwork, icon, and entrance animations respect reduced-motion preferences. Tab changes preserve each page's controllers and scroll state.

See [architecture notes](docs/ARCHITECTURE.md) for state ownership, persistence, and future API integration.

## Verify

    dart format lib test
    flutter analyze
    flutter test

Regenerate phone and desktop review captures under `build/ui-review/`:

    flutter test test/screen_audit_test.dart --dart-define=CAPTURE_UI=true

Keyboard transport: Ctrl+Space for play/pause; Ctrl+Left/Right for previous/next. Controls support Tab/directional focus and Select activation. Native runners are present for Android, iOS, Windows, macOS and Linux; their native toolchains are required to build them.
