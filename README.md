<p align="center">
  <img src="docs/assets/cover.png" alt="ARIA, an open-source music player: music that settles in" width="100%">
</p>

<p align="center">
  <a href="https://github.com/WorkWithAfridi/ARIA/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/WorkWithAfridi/ARIA?style=for-the-badge&color=F5F5F5&labelColor=080808"></a>
  <a href="https://github.com/WorkWithAfridi/ARIA/releases"><img alt="Total downloads" src="https://img.shields.io/github/downloads/WorkWithAfridi/ARIA/total?style=for-the-badge&color=F5F5F5&labelColor=080808&label=downloads"></a>
  <a href="https://github.com/WorkWithAfridi/ARIA/actions/workflows/ci.yml"><img alt="CI" src="https://img.shields.io/github/actions/workflow/status/WorkWithAfridi/ARIA/ci.yml?branch=main&style=for-the-badge&labelColor=080808&label=CI"></a>
  <a href="LICENSE"><img alt="License: GPL-3.0" src="https://img.shields.io/badge/license-GPL--3.0-F5F5F5?style=for-the-badge&labelColor=080808"></a>
  <img alt="Built with Flutter" src="https://img.shields.io/badge/Flutter-02569B?style=for-the-badge&logo=flutter&logoColor=white">
</p>

<p align="center">
  <img alt="Android" src="https://img.shields.io/badge/Android-3DDC84?style=for-the-badge&logo=android&logoColor=white">
  <img alt="Android TV" src="https://img.shields.io/badge/Android_TV-3DDC84?style=for-the-badge&logo=android&logoColor=white">
  <img alt="Windows" src="https://img.shields.io/badge/Windows-0078D4?style=for-the-badge">
  <img alt="macOS" src="https://img.shields.io/badge/macOS-333333?style=for-the-badge&logo=apple&logoColor=white">
  <img alt="iOS" src="https://img.shields.io/badge/iOS-000000?style=for-the-badge&logo=apple&logoColor=white">
  <a href="https://workwithafridi.github.io/ARIA/"><img alt="Web" src="https://img.shields.io/badge/Web-525252?style=for-the-badge"></a>
</p>

<p align="center">
  <b><a href="https://github.com/WorkWithAfridi/ARIA/releases/latest">Downloads</a></b>
  &nbsp;·&nbsp; <b><a href="https://workwithafridi.github.io/ARIA/">Play in your browser</a></b>
  &nbsp;·&nbsp; <a href="#screenshots">Screenshots</a>
  &nbsp;·&nbsp; <a href="#-features">Features</a>
  &nbsp;·&nbsp; <a href="#%EF%B8%8F-getting-started">Build it</a>
  &nbsp;·&nbsp; <a href="#-under-the-hood">Under the hood</a>
  &nbsp;·&nbsp; <a href="CHANGELOG.md">Changelog</a>
</p>

---

Most music apps want an account, a subscription, your listening data and your attention. **ARIA wants none of that.** Open it, pick a few artists you love, and press play. Everything it learns about your taste stays on your device.

It looks like a modern streaming app, with big artwork, colours that follow the cover and smooth motion. But it's free, with no ads, no tracking and no server, and every line of it is open source.

## Platforms

| Platform | Build status |
| --- | --- |
| Android | **Ready** · [APK downloads](https://github.com/WorkWithAfridi/ARIA/releases/latest) |
| Android TV / Google TV | **Ready** · [TV APK](https://github.com/WorkWithAfridi/ARIA/releases/latest) |
| Windows (x64) | **Ready** · [Installer and portable ZIP](https://github.com/WorkWithAfridi/ARIA/releases/latest) |
| macOS (Apple Silicon) | **Ready** · [DMG and ZIP](https://github.com/WorkWithAfridi/ARIA/releases/latest) |
| iOS | **Ready** · [IPA for sideloading](https://github.com/WorkWithAfridi/ARIA/releases/latest) |
| Web | **Ready** · [Open it in your browser](https://workwithafridi.github.io/ARIA/) or [build it yourself](#build-for-the-web); no downloads or equalizer in the browser |
| Linux | 🍳 Cooking |

## Screenshots

<p align="center">
  <img src="docs/assets/social/aria-01-meet.png" width="48%" alt="Meet ARIA: the monogram in sound rings, music that settles in, free with no account, no ads and no tracking">
  <img src="docs/assets/social/aria-02-any-song.png" width="48%" alt="Almost any song, no account: Home, Now playing and Explore on iPhone">
</p>
<p align="center">
  <img src="docs/assets/social/aria-03-learns.png" width="48%" alt="It learns you, on your device: the taste engine, endless autoplay and the Explore swipe feed">
  <img src="docs/assets/social/aria-04-everywhere.png" width="48%" alt="Everywhere you listen: ARIA on macOS and iPhone, also on Android and Windows">
</p>
<p align="center">
  <img src="docs/assets/social/aria-05-tv.png" width="48%" alt="Now on your TV, built for the remote: Home, onboarding search, synced lyrics and Explore on Google TV">
  <img src="docs/assets/social/aria-06-notch.png" width="48%" alt="Lives in your notch: the ARIA player in the MacBook notch, compact at rest and expanded on click">
</p>
<p align="center">
  <img src="docs/assets/social/aria-07-mobile.png" width="48%" alt="In your pocket: Home, Now playing with synced lyrics and Explore on an Android phone">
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

### 📺 Made for the TV too
On an Android TV, Google TV or TV box, ARIA switches to an interface built for the remote. A side menu, big shelves and a full-screen player with lyrics move with the D-pad. You can search by voice, or send a search, a playlist link or a backup from your phone by scanning a code. While a song plays, *ARIA now playing* can be your screensaver. The TV interface can also be turned on or off in Settings → Appearance → Interface.

**And the small stuff:**
- An onboarding that builds your Home from the artists you pick.
- A fully offline demo mode.
- Reduced-motion and large-text support.
- Layouts that adapt from phones to tablets, desktop windows and TVs.

## 📥 Download

### Android APK

Grab the latest APK from **[GitHub Releases](https://github.com/WorkWithAfridi/ARIA/releases/latest)**.

| File | Pick it if |
| --- | --- |
| `aria-vX.Y.Z-arm64-v8a.apk` | You have a phone from the last ~8 years (most people) |
| `aria-vX.Y.Z-universal.apk` | You're not sure; it runs everywhere, it's just bigger |
| `aria-vX.Y.Z-armeabi-v7a.apk` | You have an older 32-bit phone |
| `aria-vX.Y.Z-tv.apk` | You're installing on an Android TV, Google TV or TV box (the universal APK also works there) |

It needs Android 7.0 or newer. The TV APK installs from a USB stick or with `adb install`, and it shows up in the TV's app row. Every push to `main` with user-facing changes ships a new release automatically, with notes in the [changelog](CHANGELOG.md).

### Windows x64

Windows releases include a per-user installer and a portable ZIP under the same tag as Android. Check [GitHub Releases](https://github.com/WorkWithAfridi/ARIA/releases) for the packages, or package both from source with [Build on Windows](#build-on-windows).

| File | How to use it |
| --- | --- |
| `ARIA-X.Y.Z-windows-x64-setup.exe` | Run the installer to add ARIA to your Start menu. |
| `ARIA-X.Y.Z-windows-x64.zip` | Extract the entire ZIP, then run `aria.exe` from the extracted folder. |

### macOS (Apple Silicon)

macOS releases include a DMG and a ZIP of the app under the same tag. They need an Apple Silicon Mac (M1 or newer); Intel Macs aren't supported yet. Nothing else to install: Java and the audio engine are inside the app. Package them from source with [Build on macOS](#build-on-macos).

| File | How to use it |
| --- | --- |
| `ARIA-X.Y.Z-macos-arm64.dmg` | Open it and drag ARIA to Applications. |
| `ARIA-X.Y.Z-macos-arm64.zip` | Unzip it and move `ARIA.app` to Applications. |

Builds aren't notarized by Apple yet, so macOS blocks the first launch with "ARIA Not Opened". To allow it once:

1. Open ARIA and click **Done** on the warning.
2. Go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to ARIA.
3. Confirm with your password or Touch ID. After that, ARIA opens normally.

On macOS 14 or older you can instead right-click ARIA in Applications and choose **Open**. If you prefer the terminal, `xattr -dr com.apple.quarantine /Applications/ARIA.app` does the same.

### iPhone and iPad

iOS releases include an unsigned IPA under the same tag, for sideloading. There is no App Store build. A sideloading tool signs the IPA with your own Apple ID when it installs it; [AltStore](https://altstore.io), [SideStore](https://sidestore.io) and [Sideloadly](https://sideloadly.io) all work. Build it from source with [Build on iOS](#build-on-ios).

| File | How to use it |
| --- | --- |
| `ARIA-X.Y.Z-ios.ipa` | Install it with AltStore, SideStore or Sideloadly (steps below). |

#### Sideload with AltStore

You need a Mac or a Windows PC, a USB cable, and a free Apple ID.

1. **Install AltServer** on your computer from [altstore.io](https://altstore.io). It runs in the menu bar on macOS and in the system tray on Windows (Windows also needs iTunes and iCloud from Apple's website, not the Microsoft Store).
2. **Install AltStore on your iPhone.** Connect the iPhone by USB, unlock it and tap **Trust**. Click the AltServer icon, choose **Install AltStore**, pick your iPhone and sign in with your Apple ID.
3. **Trust your Apple ID on the iPhone.** Go to **Settings → General → VPN & Device Management**, tap your Apple ID and tap **Trust**.
4. **Turn on Developer Mode** (iOS 16 and later): **Settings → Privacy & Security → Developer Mode**, turn it on and restart when asked.
5. **Download the IPA on your iPhone.** Open the [latest release](https://github.com/WorkWithAfridi/ARIA/releases/latest) in Safari and download `ARIA-X.Y.Z-ios.ipa`. It goes to **Files → Downloads**.
6. **Install ARIA.** Open AltStore, go to **My Apps**, tap **+** and choose the IPA. AltStore signs it and installs it on your Home Screen.

With a free Apple ID, sideloaded apps expire after 7 days, and you can have 3 active at once (AltStore counts as one). AltStore refreshes them for you in the background when your iPhone and the computer running AltServer are on the same Wi-Fi; you can also open **My Apps** and tap **Refresh All**. To update ARIA, download the new IPA and install it the same way; with the same Apple ID your library and settings are kept.

## 🛠️ Getting started

Clone the project and install its Flutter dependencies. You don't need an API key, an account or a server.

```sh
git clone https://github.com/WorkWithAfridi/ARIA.git
cd ARIA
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

For Android TV, add the TV build switches. These give the TV-only APK, which hides ARIA from phone launchers and always shows the TV interface:

```sh
flutter run --dart-define=ARIA_BUILD=tv --android-project-arg=aria.tv=true
flutter build apk --release --dart-define=ARIA_BUILD=tv --android-project-arg=aria.tv=true
```

No TV? Create a Google TV emulator in Android Studio (Device Manager → TV → a **Google TV x86_64** image; Flutter can't run on 32-bit x86 images). On the emulator, the arrow keys move, Enter selects and Esc goes back. See [docs/TV.md](docs/TV.md).

Release builds look for signing files outside the repo: `~/Desktop/aria-signing/`, or the folder named in `ARIA_SIGNING_DIR`. Without them they fall back to the debug key, so anyone can build. See [docs/RELEASE.md](docs/RELEASE.md).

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

### Build for the web

Use the Flutter SDK and JDK 21. The result in `build/web` is static files that any web server can host; there is no backend. It has been checked in Chrome on Windows so far. See [docs/WEB.md](docs/WEB.md).

```sh
./android/gradlew -p native/web installWebCore
flutter build web --release
python -m http.server 8080 -d build/web
```

### Offline demo

Demo mode uses bundled artwork and simulated playback. Pass `--dart-define=ARIA_DEMO=true` to `flutter run`.

## 🔍 Under the hood

| | |
| --- | --- |
| **UI** | Flutter, Material 3, a custom motion system, Manrope and Space Grotesk |
| **State** | MVVM with `flutter_bloc` Cubits, one view model per feature |
| **Architecture** | Clean Architecture: `domain`, `data`, `app`, `presentation` |
| **Playback (Android)** | AndroidX Media3 foreground service, a streaming data source, a 10-band EQ |
| **Catalog** | InnerTubeX through a Kotlin platform channel (`aria/catalog`) |
| **Recommendations** | A decayed on-device taste profile, candidate pools per surface, a bandit for Explore |
| **Downloads** | FFmpegKit MP3 encoding, saved to `Music/ARIA` |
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
android/app/src/main/kotlin/com/workwithafridi/aria/
├── CatalogBridge.kt          # Search, browse and stream resolution (channel aria/catalog)
├── AriaPlaybackService  # Media3 foreground playback service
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

ARIA is free software under the [GNU GPL v3.0](LICENSE). It builds on GPL-3.0 libraries, so forks and redistributions stay open too. Credits for the libraries, icons and fonts are in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

ARIA is an independent project. It isn't affiliated with or endorsed by YouTube, Google or any music service. Music and artwork belong to their owners.

<p align="center"><sub>Made with care for people who just want to listen.</sub></p>
