<p align="center">
  <img src="assets/brand/stillwave-icon.png" width="96" alt="Stillwave icon" />
</p>

<h1 align="center">Stillwave</h1>

<p align="center">
  A calm, artwork-led music player for Android, built with Flutter.<br/>
  Stream almost any song, learn what you love, and keep listening without an account.
</p>

<p align="center">
  <a href="https://github.com/WorkWithAfridi/Stillwave/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/WorkWithAfridi/Stillwave/actions/workflows/ci.yml/badge.svg"></a>
  <a href="https://github.com/WorkWithAfridi/Stillwave/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/WorkWithAfridi/Stillwave"></a>
  <a href="LICENSE"><img alt="License: GPL-3.0" src="https://img.shields.io/badge/license-GPL--3.0-blue.svg"></a>
  <img alt="Flutter" src="https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter">
  <img alt="Platform" src="https://img.shields.io/badge/platform-Android-3DDC84?logo=android">
</p>

---

## Screenshots

| Home | Search | Player | Equalizer |
| :---: | :---: | :---: | :---: |
| <img src="docs/screenshots/home.jpg" width="200" alt="Home"> | <img src="docs/screenshots/search.jpg" width="200" alt="Search"> | <img src="docs/screenshots/player.jpg" width="200" alt="Now playing with synced lyrics"> | <img src="docs/screenshots/equalizer.jpg" width="200" alt="Equalizer"> |

| Library | Explore | Playlist |
| :---: | :---: | :---: |
| <img src="docs/screenshots/library.jpg" width="200" alt="Library"> | <img src="docs/screenshots/explore.jpg" width="200" alt="Explore swipe feed"> | <img src="docs/screenshots/playlist.jpg" width="200" alt="Generated playlist"> |

## Features

- **Home that learns you.** Mixes, quick picks and shelves ranked on-device from what you play, skip, like and follow. Mood chips stay within your taste.
- **Explore.** A vertical swipe feed of 30-second previews from artists you know and ones you don't yet, tuned by an on-device bandit.
- **Search.** Top result, songs, albums, artists and playlists, with paging and recent searches.
- **Endless queue.** Song radio keeps going in the same vibe for as long as you listen, with gapless transitions and loudness levelling.
- **Player.** Synced lyrics, a waveform scrubber, sleep timer, and a 10-band equalizer with presets and A/B compare.
- **Library.** Likes, playlists, followed artists, saved albums, generated mixes and offline MP3 downloads.
- **Android native.** Background playback with Media3, lock-screen and headset controls, home-screen widgets and app shortcuts.
- **Private by design.** No account, no backend and no analytics. Everything is stored on the device, with file backup and restore.
- **Thoughtful onboarding.** Pick artists you love and Home is built for you on first launch.
- **Accessible.** Reduced motion, large text and adaptive layouts from phones to wide screens.

## Download

Grab the latest APK from [Releases](https://github.com/WorkWithAfridi/Stillwave/releases/latest) (`arm64-v8a` fits most phones; `universal` works everywhere). Every push to `main` also builds an APK, attached to its [CI run](https://github.com/WorkWithAfridi/Stillwave/actions/workflows/ci.yml). See [CHANGELOG.md](CHANGELOG.md) for what changed.

## Getting started

Requirements: Flutter 3.x (Dart 3.3+), Android SDK with JDK 17, and an Android 7.0+ device for real streaming.

```sh
git clone https://github.com/WorkWithAfridi/Stillwave.git
cd Stillwave
flutter pub get

# Live mode: real search and streaming (Android device, internet)
flutter run -d <device-id>

# Demo mode: fully offline, bundled artwork, simulated playback (any platform)
flutter run --dart-define=STILLWAVE_DEMO=true
```

No API key, account or server is needed.

### Release build

Release builds look for a signing folder outside the repository (`~/Desktop/stillwave-signing/`, or the folder named by `STILLWAVE_SIGNING_DIR`). Without it they fall back to debug signing, so anyone can build:

```sh
flutter build apk --release
flutter build appbundle --release
```

See [docs/RELEASE.md](docs/RELEASE.md) for signing your own builds.

## Architecture

Stillwave follows **Clean Architecture** with **MVVM** presentation (view models are `Cubit`s from `flutter_bloc`).

```text
lib/
├── app/            # Composition root, MusicSession coordinator, playback lifecycle, feed ranking
├── core/           # Theme and motion
├── domain/         # Entities, repository and audio contracts (no outward dependencies)
├── data/
│   ├── repositories/   # Contract implementations: streaming catalog, lyrics, demo
│   ├── datasources/    # Platform channels and HTTP: catalog, widgets, permissions, backups
│   └── audio/          # Native Media3, just_audio and media_kit engine adapters
└── presentation/
    ├── viewmodels/     # One view model per feature
    ├── views/          # Screens: home, search, player, library, explore, settings, intro
    └── widgets/        # Shared UI
android/app/src/main/kotlin/com/workwithafridi/stillwave/
├── CatalogBridge.kt          # Search, browse and stream resolution (channel stillwave/catalog)
├── StillwavePlaybackService  # Media3 foreground playback service
├── sabr/                     # Streaming data source
├── provider/                 # Proof-of-origin token helpers
└── widgets/                  # Home-screen widgets
```

```mermaid
flowchart LR
  V[Views] --> VM[View models]
  VM --> S[MusicSession]
  S --> D[Domain contracts]
  R[Data repositories and engines] --> D
  R --> P[Platform channels]
  P --> K[Kotlin: catalog bridge, Media3 service]
```

Views get their view models through `SessionScope` and rebuild with selectors. All state is persisted locally as one JSON snapshot. Read more in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Documentation

| Topic | Doc |
| --- | --- |
| Layers, state ownership, persistence | [ARCHITECTURE.md](docs/ARCHITECTURE.md) |
| Design tokens and UI rules | [DESIGN_SYSTEM.md](docs/DESIGN_SYSTEM.md) |
| Streaming, background playback, downloads | [STREAMING.md](docs/STREAMING.md) |
| Home recommendations | [HOME_RECOMMENDATIONS.md](docs/HOME_RECOMMENDATIONS.md) |
| Search and library | [SEARCH_LIBRARY.md](docs/SEARCH_LIBRARY.md) |
| Player, queue and equalizer | [PLAYER_QUEUE.md](docs/PLAYER_QUEUE.md) |
| Explore feed | [EXPLORE.md](docs/EXPLORE.md) |
| Onboarding | [ONBOARDING.md](docs/ONBOARDING.md) |
| Android widgets | [WIDGETS.md](docs/WIDGETS.md) |
| Navigation and settings | [NAVIGATION_SETTINGS.md](docs/NAVIGATION_SETTINGS.md) |
| Release and signing | [RELEASE.md](docs/RELEASE.md) |

## Testing

```sh
dart format lib test integration_test
flutter analyze
flutter test                                   # deterministic, offline (demo mode)
cd android && ./gradlew :app:assembleDebug     # native code
flutter test integration_test/streaming_device_test.dart -d <device-id>   # real streaming, device + network
```

## Contributing

Issues and pull requests are welcome.

1. Read [AGENTS.md](AGENTS.md) for the working rules and the doc that matches your change.
2. Follow the [design system](docs/DESIGN_SYSTEM.md) for any UI work.
3. Keep commits focused, using conventional messages with a scope (`feat(player): …`, `fix(search): …`). They become the changelog and release notes.
4. Run format, analyze and tests before opening a PR.

Note: every Dart file under `lib/` is a `part` of `lib/app/app.dart`. Add new files there, and put package imports only in that file.

## License

Stillwave is free software under the [GNU General Public License v3.0](LICENSE). It uses GPL-3.0 libraries, so forks and redistributions must stay under the GPL. Third-party credits are in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

Stillwave is an independent project and is not affiliated with or endorsed by YouTube, Google or any music service. Music and artwork belong to their respective owners.
