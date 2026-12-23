<p align="center">
  <img src="docs/assets/banner.svg" alt="Stillwave: music that settles in" width="100%">
</p>

<p align="center">
  <a href="https://github.com/WorkWithAfridi/Stillwave/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/WorkWithAfridi/Stillwave?style=for-the-badge&color=C6F000&labelColor=141617"></a>
  <a href="https://github.com/WorkWithAfridi/Stillwave/releases"><img alt="Total downloads" src="https://img.shields.io/github/downloads/WorkWithAfridi/Stillwave/total?style=for-the-badge&color=C6F000&labelColor=141617&label=downloads"></a>
  <a href="https://github.com/WorkWithAfridi/Stillwave/actions/workflows/ci.yml"><img alt="CI" src="https://img.shields.io/github/actions/workflow/status/WorkWithAfridi/Stillwave/ci.yml?branch=main&style=for-the-badge&labelColor=141617&label=CI"></a>
  <a href="LICENSE"><img alt="License: GPL-3.0" src="https://img.shields.io/badge/license-GPL--3.0-C6F000?style=for-the-badge&labelColor=141617"></a>
  <img alt="Built with Flutter" src="https://img.shields.io/badge/Flutter-02569B?style=for-the-badge&logo=flutter&logoColor=white">
</p>

<p align="center">
  <img alt="Android" src="https://img.shields.io/badge/Android-3DDC84?style=for-the-badge&logo=android&logoColor=white">
  <img alt="Windows" src="https://img.shields.io/badge/Windows-0078D4?style=for-the-badge">
  <img alt="macOS" src="https://img.shields.io/badge/macOS-333333?style=for-the-badge&logo=apple&logoColor=white">
  <img alt="iOS" src="https://img.shields.io/badge/iOS-000000?style=for-the-badge&logo=apple&logoColor=white">
</p>

<p align="center">
  <b><a href="https://github.com/WorkWithAfridi/Stillwave/releases/latest">Downloads</a></b>
  &nbsp;·&nbsp; <a href="#screenshots">Screenshots</a>
  &nbsp;·&nbsp; <a href="#-features">Features</a>
  &nbsp;·&nbsp; <a href="#%EF%B8%8F-getting-started">Build it</a>
  &nbsp;·&nbsp; <a href="#-under-the-hood">Under the hood</a>
  &nbsp;·&nbsp; <a href="CHANGELOG.md">Changelog</a>
</p>

---

Most music apps want an account, a subscription, your listening data and your attention. **Stillwave wants none of that.** Open it, pick a few artists you love, and press play. Everything it learns about your taste stays on your device.

It looks like a modern streaming app, with big artwork, colours that follow the cover and smooth motion. But it's free, with no ads, no tracking and no server, and every line of it is open source.

## Platforms

| Platform | Build status |
| --- | --- |
| Android | **Ready** · [APK downloads](https://github.com/WorkWithAfridi/Stillwave/releases/latest) |
| Windows (x64) | **Ready** · [Installer and portable ZIP](https://github.com/WorkWithAfridi/Stillwave/releases/latest) |
| macOS (Apple Silicon) | **Ready** · [DMG and ZIP](https://github.com/WorkWithAfridi/Stillwave/releases/latest) |
| iOS | **Ready** · [IPA for sideloading](https://github.com/WorkWithAfridi/Stillwave/releases/latest) |
| Linux | 🍳 Cooking |

## Screenshots

### Windows

<p align="center">
  <a href="docs/screenshots/windows/home.png"><img src="docs/screenshots/windows/home.png" width="48%" alt="Windows Home with quick picks and the Now playing sidebar"></a>
  <a href="docs/screenshots/windows/player.png"><img src="docs/screenshots/windows/player.png" width="48%" alt="Windows full-screen player with synced lyrics and Up next"></a>
</p>
<p align="center">
  <a href="docs/screenshots/windows/explore.png"><img src="docs/screenshots/windows/explore.png" width="48%" alt="Windows Explore feed with a preview and upcoming tracks"></a>
  <a href="docs/screenshots/windows/library.png"><img src="docs/screenshots/windows/library.png" width="48%" alt="Windows Library with filters and the playback queue"></a>
</p>

### macOS

<p align="center">
  <a href="docs/screenshots/macos/home.png"><img src="docs/screenshots/macos/home.png" width="48%" alt="macOS Home with quick picks, mixes and the Now playing panel"></a>
  <a href="docs/screenshots/macos/player.png"><img src="docs/screenshots/macos/player.png" width="48%" alt="macOS full-window player with synced lyrics"></a>
</p>
<p align="center">
  <a href="docs/screenshots/macos/explore.png"><img src="docs/screenshots/macos/explore.png" width="48%" alt="macOS Explore feed with a clip from a followed artist and Up next"></a>
  <a href="docs/screenshots/macos/library.png"><img src="docs/screenshots/macos/library.png" width="48%" alt="macOS Library with filters, collections and mixes"></a>
</p>

### iOS

<p align="center">
  <img src="docs/screenshots/ios/home.jpg" width="23%" alt="iPhone Home with Curated and trending, Jump back in and Quick picks">
  <img src="docs/screenshots/ios/player.jpg" width="23%" alt="iPhone Now playing with artwork colours and synced lyrics">
  <img src="docs/screenshots/ios/explore.jpg" width="23%" alt="iPhone Explore swipe feed with Like, Follow and Play full song">
  <img src="docs/screenshots/ios/library.jpg" width="23%" alt="iPhone Library with albums and artists in your collections">
</p>

### Android

<p align="center">
  <img src="docs/screenshots/home.jpg" width="23%" alt="Android Home">
  <img src="docs/screenshots/player.jpg" width="23%" alt="Android Now playing with synced lyrics">
  <img src="docs/screenshots/explore.jpg" width="23%" alt="Android Explore swipe feed">
  <img src="docs/screenshots/library.jpg" width="23%" alt="Android Library">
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
Tap any song and song radio keeps going in the same vibe for as long as you listen, with gapless transitions.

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
- Layouts that adapt from phones to tablets and desktop windows.

## 📥 Download

### Android APK

Grab the latest APK from **[GitHub Releases](https://github.com/WorkWithAfridi/Stillwave/releases/latest)**.

| File | Pick it if |
| --- | --- |
| `stillwave-vX.Y.Z-arm64-v8a.apk` | You have a phone from the last ~8 years (most people) |
| `stillwave-vX.Y.Z-universal.apk` | You're not sure; it runs everywhere, it's just bigger |
| `stillwave-vX.Y.Z-armeabi-v7a.apk` | You have an older 32-bit phone |

It needs Android 7.0 or newer. Every push to `main` with user-facing changes ships a new release automatically, with notes in the [changelog](CHANGELOG.md).

### Windows x64

Windows releases include a per-user installer and a portable ZIP under the same tag as Android. Check [GitHub Releases](https://github.com/WorkWithAfridi/Stillwave/releases) for the packages, or package both from source with [Build on Windows](#build-on-windows).

| File | How to use it |
| --- | --- |
| `Stillwave-X.Y.Z-windows-x64-setup.exe` | Run the installer to add Stillwave to your Start menu. |
| `Stillwave-X.Y.Z-windows-x64.zip` | Extract the entire ZIP, then run `stillwave.exe` from the extracted folder. |

### macOS (Apple Silicon)

macOS releases include a DMG and a ZIP of the app under the same tag. They need an Apple Silicon Mac (M1 or newer); Intel Macs aren't supported yet. Nothing else to install: Java and the audio engine are inside the app. Package them from source with [Build on macOS](#build-on-macos).

| File | How to use it |
| --- | --- |
| `Stillwave-X.Y.Z-macos-arm64.dmg` | Open it and drag Stillwave to Applications. |
| `Stillwave-X.Y.Z-macos-arm64.zip` | Unzip it and move `Stillwave.app` to Applications. |

Builds aren't notarized by Apple yet, so macOS blocks the first launch with "Stillwave Not Opened". To allow it once:

1. Open Stillwave and click **Done** on the warning.
2. Go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to Stillwave.
3. Confirm with your password or Touch ID. After that, Stillwave opens normally.

On macOS 14 or older you can instead right-click Stillwave in Applications and choose **Open**. If you prefer the terminal, `xattr -dr com.apple.quarantine /Applications/Stillwave.app` does the same.

### iPhone and iPad

iOS releases include an unsigned IPA under the same tag, for sideloading. There is no App Store build. A sideloading tool signs the IPA with your own Apple ID when it installs it; [AltStore](https://altstore.io), [SideStore](https://sidestore.io) and [Sideloadly](https://sideloadly.io) all work. Build it from source with [Build on iOS](#build-on-ios).

| File | How to use it |
| --- | --- |
| `Stillwave-X.Y.Z-ios.ipa` | Install it with AltStore, SideStore or Sideloadly (steps below). |

#### Sideload with AltStore

You need a Mac or a Windows PC, a USB cable, and a free Apple ID.

1. **Install AltServer** on your computer from [altstore.io](https://altstore.io). It runs in the menu bar on macOS and in the system tray on Windows (Windows also needs iTunes and iCloud from Apple's website, not the Microsoft Store).
2. **Install AltStore on your iPhone.** Connect the iPhone by USB, unlock it and tap **Trust**. Click the AltServer icon, choose **Install AltStore**, pick your iPhone and sign in with your Apple ID.
3. **Trust your Apple ID on the iPhone.** Go to **Settings → General → VPN & Device Management**, tap your Apple ID and tap **Trust**.
4. **Turn on Developer Mode** (iOS 16 and later): **Settings → Privacy & Security → Developer Mode**, turn it on and restart when asked.
5. **Download the IPA on your iPhone.** Open the [latest release](https://github.com/WorkWithAfridi/Stillwave/releases/latest) in Safari and download `Stillwave-X.Y.Z-ios.ipa`. It goes to **Files → Downloads**.
6. **Install Stillwave.** Open AltStore, go to **My Apps**, tap **+** and choose the IPA. AltStore signs it and installs it on your Home Screen.

With a free Apple ID, sideloaded apps expire after 7 days, and you can have 3 active at once (AltStore counts as one). AltStore refreshes them for you in the background when your iPhone and the computer running AltServer are on the same Wi-Fi; you can also open **My Apps** and tap **Refresh All**. To update Stillwave, download the new IPA and install it the same way; with the same Apple ID your library and settings are kept.

## 🛠️ Getting started

Clone the project and install its Flutter dependencies. You don't need an API key, an account or a server.

```sh
git clone https://github.com/WorkWithAfridi/Stillwave.git
cd Stillwave
flutter pub get
```

### Build on Android

Install the Android SDK and JDK 17, then connect an Android device for real streaming.

```sh
flutter run -d <device-id>                        # live: real search and streaming
```

<details>
<summary><b>Android release builds and signing</b></summary>

```sh
flutter build apk --release
flutter build appbundle --release
```

Release builds look for signing files outside the repo: `~/Desktop/stillwave-signing/`, or the folder named in `STILLWAVE_SIGNING_DIR`. Without them they fall back to the debug key, so anyone can build. See [docs/RELEASE.md](docs/RELEASE.md).

</details>

### Build on Windows

Use PowerShell with the Flutter Windows toolchain, JDK 21 and Inno Setup 6. The installer and portable ZIP are written to `build/installer/`. See the [release guide](docs/RELEASE.md#windows) for FFmpeg bundling and signing.

```powershell
pwsh tool/build_windows.ps1 -Installer -Zip
```

### Build on macOS

Use Xcode, CocoaPods and JDK 21 (Temurin). The DMG and ZIP are written to `build/installer/`; the app bundles its own trimmed Java runtime. See the [release guide](docs/RELEASE.md#macos) for signing and notarization.

```sh
tool/build_macos.sh --dmg --zip
```

For development, build the catalog helper, then run the app.

```powershell
.\android\gradlew.bat -p native\desktop installDist
flutter run -d windows
```

### Build on iOS

Use Xcode, CocoaPods and a JDK (17 or newer) on an Apple Silicon Mac. The unsigned IPA is written to `build/installer/`. To run on your own device, copy `ios/Signing.example.xcconfig` to `ios/Signing.xcconfig` and set your team ID. See [docs/IOS.md](docs/IOS.md).

```sh
tool/build_ios.sh                                   # unsigned IPA
flutter run --profile -d <your-device>              # on your device
```

### Offline demo

Demo mode uses bundled artwork and simulated playback. Pass `--dart-define=STILLWAVE_DEMO=true` to `flutter run`.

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

[Architecture](docs/ARCHITECTURE.md) · [Design system](docs/design/DESIGN_SYSTEM.md) · [Streaming](docs/STREAMING.md) · [Home recommendations](docs/HOME_RECOMMENDATIONS.md) · [Search & library](docs/SEARCH_LIBRARY.md) · [Player & queue](docs/PLAYER_QUEUE.md) · [Explore](docs/EXPLORE.md) · [Onboarding](docs/ONBOARDING.md) · [Widgets](docs/WIDGETS.md) · [Navigation](docs/NAVIGATION_SETTINGS.md) · [Release](docs/RELEASE.md)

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
2. UI changes follow the [design system](docs/design/DESIGN_SYSTEM.md): flat and artwork-led, with no cards for the sake of cards.
3. Write commits as `type(scope): summary`, for example `feat(player): …` or `fix(search): …`. They decide the next version and become the release notes, so write them for listeners.
4. Run `flutter analyze` and the tests before opening a PR.

> **Heads-up:** every Dart file in `lib/` is a `part` of `lib/app/app.dart`. Add new files there, and keep package imports in that one file.

## 📄 License

Stillwave is free software under the [GNU GPL v3.0](LICENSE). It builds on GPL-3.0 libraries, so forks and redistributions stay open too. Credits for the libraries, icons and fonts are in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

Stillwave is an independent project. It isn't affiliated with or endorsed by YouTube, Google or any music service. Music and artwork belong to their owners.

<p align="center"><sub>Made with care for people who just want to listen.</sub></p>
