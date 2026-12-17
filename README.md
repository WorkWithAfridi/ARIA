# Stillwave

A compact Flutter music player with Bloc/Cubits and the Monochrome Glass design system. The default native app searches YouTube and plays resolved audio streams using the working client strategy adapted from the local YTM Player project.

Source code is organized into app, core, domain, data, and presentation layers. Presentation Cubits are named ViewModels; see [architecture](docs/ARCHITECTURE.md) for the layer map and migration notes.

## Run

    flutter pub get
    flutter run -d <device-id>

No account, API key or backend is required. Search and streaming require an internet connection.

For the fully offline UI demo with bundled artwork and simulated transport/downloads:

    flutter run --dart-define=STILLWAVE_DEMO=true

Fresh installs show three introduction screens followed by a song picker. Users can skip the introduction slides, then choose a recent listening-vibe song to build their first Home feed. The choice is saved as a taste seed without starting audio or adding a play or like. Onboarding is replayable in Settings; users who completed an earlier introduction keep their existing launch behavior. Home, search/history, player/queue, likes, playlists, appearance and compact adaptive layouts share Cubit state. The Material 3 Expressive palette adapts to current track artwork in the dark theme by default; brightness remains selectable in Appearance. Likes, playlist membership, discovered track metadata, history, EQ and preferences persist locally.

## Verification

    dart format lib test integration_test
    flutter analyze
    flutter test

Explicit native streaming smoke test (network and a connected Android device required):

    flutter test integration_test/streaming_device_test.dart -d <device-id>

UI captures for the deterministic demo:

    flutter test test/screen_audit_test.dart --dart-define=CAPTURE_UI=true

Keyboard shortcuts: Ctrl+Space to play/pause and Ctrl+Left/Right for previous/next. Layouts adapt from phones to navigation rails and multi-column desktop views, with reduced-motion and large-text support.

Android streaming supports background playback with a Media3 foreground service, artwork/metadata notifications, lock-screen seek and transport, and headset controls. The application-owned Flutter engine keeps queue resolution alive when the activity is detached. Casting and offline audio downloads are not implemented. Live output follows system routing; remote download actions explain availability. Android EQ maps the five saved bands to the output's supported frequency bands. Web playback depends on browser CORS/autoplay restrictions and is not the verified streaming target. YouTube search returns video/channel metadata; album and artist groupings reflect loaded results, rather than a dedicated album/artist API.

See [architecture](docs/ARCHITECTURE.md) and [streaming integration](docs/STREAMING.md).
Repository guidance for coding assistants and focused agent profiles is in [AGENTS.md](AGENTS.md) and [docs/AI_AGENTS.md](docs/AI_AGENTS.md).

The player toolbar opens the flat equalizer with ten built-in curves, named custom band presets, half-decibel adjustments, preamp attenuation and automatic headroom. Android Media3 applies these to the active audio session; unsupported outputs retain settings and report their status.

Generated Home playlists open with up to 30 unique tracks and load further recommendation pages on scroll or with Load more. Compact Home previews remain short. Search fills short provider pages toward 30 results, keeps category and All continuations, and preserves loaded results when a later page needs retry. Provider availability determines the actual number of distinct tracks; missing results are never fabricated.
