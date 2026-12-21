<p align="center">
  <img src="docs/assets/banner.svg" alt="Stillwave: music that settles in" width="100%">
</p>

<p align="center">
  <a href="https://github.com/WorkWithAfridi/Stillwave/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/WorkWithAfridi/Stillwave?style=for-the-badge&color=C6F000&labelColor=141617"></a>
  <a href="https://github.com/WorkWithAfridi/Stillwave/actions/workflows/ci.yml"><img alt="CI" src="https://img.shields.io/github/actions/workflow/status/WorkWithAfridi/Stillwave/ci.yml?branch=main&style=for-the-badge&labelColor=141617&label=CI"></a>
  <a href="LICENSE"><img alt="License: GPL-3.0" src="https://img.shields.io/badge/license-GPL--3.0-C6F000?style=for-the-badge&labelColor=141617"></a>
  <img alt="Built with Flutter" src="https://img.shields.io/badge/Flutter-02569B?style=for-the-badge&logo=flutter&logoColor=white">
  <img alt="Android" src="https://img.shields.io/badge/Android-3DDC84?style=for-the-badge&logo=android&logoColor=white">
</p>

<p align="center">
  <b><a href="https://github.com/WorkWithAfridi/Stillwave/releases/latest">Download the APK</a></b>
  &nbsp;·&nbsp; <a href="#-features">Features</a>
  &nbsp;·&nbsp; <a href="#%EF%B8%8F-getting-started">Build it</a>
  &nbsp;·&nbsp; <a href="#-under-the-hood">Under the hood</a>
  &nbsp;·&nbsp; <a href="CHANGELOG.md">Changelog</a>
</p>

---

Most music apps want an account, a subscription, your listening data and your attention. **Stillwave wants none of that.** Open it, pick a few artists you love, and press play. Everything it learns about your taste stays on your phone.

It looks like a modern streaming app, with big artwork, colours that follow the cover and smooth motion. But it's free, with no ads, no tracking and no server, and every line of it is open source.

<p align="center">
  <img src="docs/screenshots/home.jpg" width="23%" alt="Home">
  <img src="docs/screenshots/player.jpg" width="23%" alt="Now playing with synced lyrics">
  <img src="docs/screenshots/explore.jpg" width="23%" alt="Explore swipe feed">
  <img src="docs/screenshots/library.jpg" width="23%" alt="Library">
</p>

## ✨ Features

<table>
<tr>
<td width="50%" valign="top">

### 🏠 A Home that actually knows you
Mixes, quick picks and shelves are ranked **on your device** from what you play, finish, skip, like and follow. Mood chips like *Energise* or *Work out* stay inside your taste instead of showing global charts.

</td>
<td width="50%" valign="top">

### 🌊 Explore, one swipe at a time
A full-screen feed of 30-second previews that start at the song's best part. Swipe up for the next one; tap ❤️ to like a song or follow its artist. A small on-device bandit learns which sources you enjoy: *For you*, *Fresh*, *Right now* and *Following*.

</td>
</tr>
<tr>
<td valign="top">

### ♾️ The queue never runs dry
Tap any song and song radio keeps going in the same vibe for as long as you listen. Gapless transitions and loudness levelling mean nothing jumps out at you.

</td>
<td valign="top">

### 🎛️ Sound the way you like it
A 10-band equalizer with presets, your own saved curves and a hold-to-compare button. Synced lyrics that scroll with the song, a waveform scrubber and a sleep timer.

</td>
</tr>
<tr>
<td valign="top">

### 📚 A library that's yours
Liked songs, playlists, followed artists, saved albums, mixes made from your listening and **offline MP3 downloads**. Back everything up to a file and restore it anywhere.

</td>
<td valign="top">

### 📱 Feels native on Android
Media3 background playback, lock-screen and headset controls, *Now Playing* and *Start listening* home-screen widgets, app shortcuts, and Material 3 colours taken from the current artwork.

</td>
</tr>
</table>

**And the small stuff:**
- An onboarding that builds your Home from the artists you pick.
- A fully offline demo mode.
- Reduced-motion and large-text support.
- Layouts that adapt from phones to tablets.

## 📸 Screenshots

| Home | Search | Player | Equalizer |
| :---: | :---: | :---: | :---: |
| <img src="docs/screenshots/home.jpg" width="200" alt="Home"> | <img src="docs/screenshots/search.jpg" width="200" alt="Search"> | <img src="docs/screenshots/player.jpg" width="200" alt="Now playing with synced lyrics"> | <img src="docs/screenshots/equalizer.jpg" width="200" alt="Equalizer"> |

| Library | Explore | Playlist |
| :---: | :---: | :---: |
| <img src="docs/screenshots/library.jpg" width="200" alt="Library"> | <img src="docs/screenshots/explore.jpg" width="200" alt="Explore swipe feed"> | <img src="docs/screenshots/playlist.jpg" width="200" alt="Generated playlist"> |

## 📥 Download

Grab the latest build from **[Releases](https://github.com/WorkWithAfridi/Stillwave/releases/latest)**:

| File | Pick it if |
| --- | --- |
| `stillwave-vX.Y.Z-arm64-v8a.apk` | You have a phone from the last ~8 years (most people) |
| `stillwave-vX.Y.Z-universal.apk` | You're not sure; it runs everywhere, it's just bigger |
| `stillwave-vX.Y.Z-armeabi-v7a.apk` | You have an older 32-bit phone |

It needs Android 7.0 or newer. Every push to `main` with user-facing changes ships a new release automatically, with notes in the [changelog](CHANGELOG.md).

## 🛠️ Getting started

You need Flutter 3.x (Dart 3.3+), the Android SDK with JDK 17, and an Android device for real streaming. You don't need an API key, an account or a server.

```sh
git clone https://github.com/WorkWithAfridi/Stillwave.git
cd Stillwave
flutter pub get

flutter run -d <device-id>                        # live: real search and streaming
flutter run --dart-define=STILLWAVE_DEMO=true     # demo: fully offline, any platform
```

Demo mode comes with bundled artwork and simulated playback, so you can work on the UI on a laptop, on a plane or in CI.

<details>
<summary><b>Release builds and signing</b></summary>

```sh
flutter build apk --release
flutter build appbundle --release
```

Release builds look for signing files outside the repo: `~/Desktop/stillwave-signing/`, or the folder named in `STILLWAVE_SIGNING_DIR`. Without them they fall back to the debug key, so anyone can build. See [docs/RELEASE.md](docs/RELEASE.md).

</details>

## 🔍 Under the hood

| | |
| --- | --- |
| **UI** | Flutter, Material 3, a custom motion system, Manrope and Space Grotesk |
| **State** | MVVM with `flutter_bloc` Cubits, one view model per feature |
| **Architecture** | Clean Architecture: `domain`, `data`, `app`, `presentation` |
| **Playback (Android)** | AndroidX Media3 foreground service, a streaming data source, a 10-band EQ |
| **Catalog** | InnerTubeX through a Kotlin platform channel (`stillwave/catalog`) |
| **Recommendations** | A decayed on-device taste profile, candidate pools per surface, a bandit for Explore |
| **Downloads** | FFmpegKit MP3 encoding, saved to `Music/Stillwave` |
| **Storage** | One local JSON snapshot; no backend, no analytics |

<details>
<summary><b>Project layout</b></summary>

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
  P --> K[Kotlin catalog bridge and Media3 service]
```

</details>

Views read their view models through `SessionScope` and rebuild with selectors. The deep dives are in [docs/](docs/ARCHITECTURE.md):

[Architecture](docs/ARCHITECTURE.md) · [Design system](docs/DESIGN_SYSTEM.md) · [Streaming](docs/STREAMING.md) · [Home recommendations](docs/HOME_RECOMMENDATIONS.md) · [Search & library](docs/SEARCH_LIBRARY.md) · [Player & queue](docs/PLAYER_QUEUE.md) · [Explore](docs/EXPLORE.md) · [Onboarding](docs/ONBOARDING.md) · [Widgets](docs/WIDGETS.md) · [Navigation](docs/NAVIGATION_SETTINGS.md) · [Release](docs/RELEASE.md)

## 🧪 Testing

```sh
flutter analyze
flutter test                                   # deterministic and offline (demo mode)
cd android && ./gradlew :app:assembleDebug     # native code
flutter test integration_test/streaming_device_test.dart -d <device-id>   # real streaming
```

## 🤝 Contributing

Ideas, bug reports and pull requests are all welcome.

1. Skim [AGENTS.md](AGENTS.md) and the doc for the area you're changing.
2. UI changes follow the [design system](docs/DESIGN_SYSTEM.md): flat and artwork-led, with no cards for the sake of cards.
3. Write commits as `type(scope): summary`, for example `feat(player): …` or `fix(search): …`. They decide the next version and become the release notes, so write them for listeners.
4. Run `flutter analyze` and the tests before opening a PR.

> **Heads-up:** every Dart file in `lib/` is a `part` of `lib/app/app.dart`. Add new files there, and keep package imports in that one file.

## 📄 License

Stillwave is free software under the [GNU GPL v3.0](LICENSE). It builds on GPL-3.0 libraries, so forks and redistributions stay open too. Credits for the libraries, icons and fonts are in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

Stillwave is an independent project. It isn't affiliated with or endorsed by YouTube, Google or any music service. Music and artwork belong to their owners.

<p align="center"><sub>Made with care for people who just want to listen.</sub></p>
