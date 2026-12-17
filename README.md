# Stillwave

A compact Flutter music player with Bloc/Cubits and the Monochrome Glass design system. The default native app searches YouTube and plays resolved audio streams using the working client strategy adapted from the local YTM Player project.

Source code is organized into app, core, domain, data, and presentation layers. Presentation Cubits are named ViewModels; see [architecture](docs/ARCHITECTURE.md) for the layer map and migration notes.

## Run

    flutter pub get
    flutter run -d <device-id>

No account, API key or backend is required. Search and streaming require an internet connection.

For the fully offline UI demo with bundled artwork and simulated transport/downloads:

    flutter run --dart-define=STILLWAVE_DEMO=true

The three-step introduction is skippable and replayable in Settings. Home, search/history, player/queue, likes, playlists, appearance and compact adaptive layouts share Cubit state. The Material 3 Expressive palette adapts to current track artwork in the dark theme by default; brightness remains selectable in Appearance. Likes, playlist membership, discovered track metadata, history, EQ and preferences persist locally.

## Verification

    dart format lib test integration_test
    flutter analyze
    flutter test

Explicit native streaming smoke test (network and a connected Android device required):

    flutter test integration_test/streaming_device_test.dart -d <device-id>

UI captures for the deterministic demo:

    flutter test test/screen_audit_test.dart --dart-define=CAPTURE_UI=true

Keyboard shortcuts: Ctrl+Space to play/pause and Ctrl+Left/Right for previous/next. Layouts adapt from phones to navigation rails and multi-column desktop views, with reduced-motion and large-text support.

Streaming currently provides foreground audio. Background media services/notifications, casting and offline audio downloads are not implemented. Live output follows system routing; remote download actions explain availability. Android EQ maps the five saved bands to the output's supported frequency bands. Web playback depends on browser CORS/autoplay restrictions and is not the verified streaming target. YouTube search returns video/channel metadata; album and artist groupings reflect loaded results, rather than a dedicated album/artist API.

See [architecture](docs/ARCHITECTURE.md) and [streaming integration](docs/STREAMING.md).
Repository guidance for coding assistants and focused agent profiles is in [AGENTS.md](AGENTS.md) and [docs/AI_AGENTS.md](docs/AI_AGENTS.md).
