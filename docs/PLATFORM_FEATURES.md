# Platform features: how one platform's changes stay out of another

ARIA is one Flutter codebase on several platforms. Every place where
platforms differ goes through one table, so a change for Windows cannot alter
Android's behaviour or UI by accident.

## The rule

**Nothing in `lib/` reads the operating system except
`lib/core/platform/features.dart`.** Everything else asks:

```dart
if (Features.current.has(Feature.downloads)) { ... }
```

`test/platform_guard_test.dart` fails if any other file uses
`defaultTargetPlatform`, `TargetPlatform.x`, `kIsWeb`, `Platform.isX` or
imports `dart:io` (except the single `import 'dart:io' as io;` in `app.dart`,
used only to spawn the Windows sidecar).

## How it works

- `Feature` lists capabilities (`nativeProvider`, `providerSidecar`,
  `nativePlayback`, `equalizer`, `downloads`, `homeWidgets`, …).
- `_featureTable` maps each feature to a `FeatureStage` per platform:
  - `off`: not available; shared code uses its existing fallback.
  - `preview`: built but unproven. On in debug and profile builds only.
  - `stable`: shipped.
- `Features.current` resolves the table for the running platform. The browser
  never gets native features.
- Overrides, for testing a build: `--dart-define=ARIA_FEATURES=+downloads,-homeWidgets`
  (`+name` forces on, `-name` forces off; unknown names are ignored).
- Tests pin a set with `Features.debugUse(Features.only({...}))`, or switch the
  platform with `debugDefaultTargetPlatformOverride`.

## Adding or changing platform behaviour

1. Add a `Feature` (or reuse one). Never branch on the platform name.
2. Give it `preview` on the one platform you are working on. Leave every
   other platform's row alone.
3. Put the code behind `Features.current.has(...)`. The shared path stays as
   it was.
4. Ship it with `stable` only when its phase checks pass (see
   [WINDOWS.md](WINDOWS.md)).
5. Update `_shipped` in `test/platform_features_test.dart` **in the same
   commit** and say why in the message. That test freezes each platform's
   shipped set, so an accidental change to Android fails CI.

Native code follows the same split:

- Shared Kotlin lives in `native/core` and must not import `android.*` or
  `io.flutter.*`. It is compiled into the Android app (extra source dir) and
  into the Windows sidecar (`native/desktop`). A change there ships to both, so
  re-check Android (`./gradlew :app:compileDebugKotlin`) and the sidecar.
- Android-only code stays under `android/`. Windows-only code stays under
  `native/desktop` and `windows/`.

## Windows rollout

All Windows desktop features are `stable` (`providerSidecar`, `mpvEngine`,
`desktopShell`, `systemMediaControls`, `trayPlayback`, `windowChrome`,
`jumpList`, `desktopDownloads`, `desktopBackup`, `pooledPreview`, `downloads`,
`desktopInput`, `desktopMenus`, `desktopExplore`, `desktopPlayer`,
`desktopLayouts`, `desktopCompact`).
They are in Windows' shipped set in `test/platform_features_test.dart`. To
roll one back for a build: `--dart-define=ARIA_FEATURES=-mpvEngine` (or
any name).

## macOS rollout (docs/MACOS.md)

macOS ships these as `stable` (release builds too, promoted 2026-12-23):
`providerSidecar`, `webmAudio`, `mpvEngine`, `pooledPreview` (Explore clips
on libmpv; AVPlayer cannot play WebM/Opus), `systemMediaControls`,
`trayPlayback`, `windowChrome`, the desktop UI flags (`desktopShell`,
`desktopInput`, `desktopMenus`, `desktopExplore`, `desktopPlayer`,
`desktopLayouts`, `desktopCompact`), and two macOS-only flags:
`nativeTitleBar` (keeps the top 28 px clear for the traffic lights) and
`commandKeyShortcuts` (⌘ instead of Ctrl). The test pins this as macOS'
shipped set. Packaging (docs/MACOS.md M12) is not done yet, so a release app
still needs the development sidecar on the machine to stream.

## Audio rollout (docs/AUDIO.md)

The audio flags below are enabled by default in release builds on the listed
platforms. The feature tests pin their platform availability.

| Flag | Android | Windows | What it turns on |
| --- | --- | --- | --- |
| `dspEngine` | stable | — | ARIA DSP in the Media3 sink instead of `DynamicsProcessing` |
| `desktopDsp` | — | stable | `AfChain` v2 filter probe and the exclusive output setting |
| `parametricEq` | stable | stable | 15/31 bands, parametric editor, tone and stereo controls |
| `headphoneCorrection` | stable | stable | AutoEQ search and per-output correction |
| `audioAnalyzer` | stable | — | Live spectrum behind the curve |
| `audioQuality` | stable | stable | Auto/High/Data saver, Opus first, stream info |
| `originalDownloads` | stable | stable | Original downloads (default) and MP3 at 320 kbps |

On Windows, the available libmpv filters determine which effects run. The
stock library uses the 31-band fallback described in [AUDIO.md](AUDIO.md#81-findings-so-far).

## Discord presence (docs/DISCORD_PRESENCE.md)

| Flag | Android | iOS | Windows | macOS | Linux | Web |
| --- | --- | --- | --- | --- | --- | --- |
| `discordPresence` | — | — | stable | stable | stable | — |

It talks to the Discord desktop app over its local IPC (a named pipe on
Windows, a Unix socket on macOS and Linux) from shared Dart. It uses the ARIA
Discord application id built into `DiscordPresence.configuredClientId`
(`ARIA_DISCORD_CLIENT_ID` overrides it; an empty id turns presence off). Phones have no
local IPC, and the browser can't reach it.

## Local files (docs/AUDIO_HIFI.md H4a)

| Flag | Android | iOS | Windows | macOS | Linux | Web |
| --- | --- | --- | --- | --- | --- | --- |
| `localLibrary` | stable | — | stable | — | — | — |
| `localFolders` | — | — | stable | — | — | — |

Library ▸ On this device lists the music files MediaStore knows (FLAC, ALAC,
WAV, MP3, AAC, Opus) and plays them from their `content://` URI through the
downloads route. It asks for `READ_MEDIA_AUDIO` only from that page. It is
stable on Android and Windows (promoted from preview on 2026-12-26). With
`localFolders` the library comes from folders the
listener picks instead, scanned in Dart (docs/AUDIO_HIFI.md §4.8).

## Stream providers (docs/PROVIDERS.md)

| Flag | Android | iOS | Windows | macOS | Linux | Web |
| --- | --- | --- | --- | --- | --- | --- |
| `providerChain` | stable | stable | stable | stable | — | — |
| `newPipeEngine` | stable | — | stable | stable | — | — |
| `pipedSource` | stable | stable | stable | stable | — | — |
| `catalogSources` | stable | stable | stable | stable | — | — |
| `serverSources` | stable | stable | stable | stable | — | — |
| `ytDlpEngine` | — | — | stable | stable | — | — |

With `providerChain` every song resolves through an ordered chain of providers with health,
failover and Settings ▸ Music sources. The other flags add providers to the chain. NewPipe
needs the JVM, so iOS has none. `platform_features_test.dart` pins these sets
(`_providers`). All were promoted from preview to stable on 2026-12-26; a
source can still be turned off remotely through the signed `update.json`
kill switch (docs/UPDATES.md).

## Playlist import (docs/TASTE_ENGINE.md)

| Flag | Android | iOS | Windows | macOS | Linux | Web |
| --- | --- | --- | --- | --- | --- | --- |
| `spotifyImport` | stable | stable | stable | stable | stable | — |

It reads Spotify's public embed page over HTTPS from shared Dart. It is off
on the web because the browser blocks the cross-origin request. YouTube links
and pasted song lists need no flag.

## Update rollout (docs/UPDATES.md)

| Flag | Android | Windows | What it turns on |
| --- | --- | --- | --- |
| `packageUpdates` | stable | — | Download the release APK and install it through `PackageInstaller` |
| `installerUpdates` | — | stable | Download the setup and run it silently with Inno Setup's progress window |

`MusicSession.updates` exists only when one of them is on. To turn them off for a
build: `--dart-define=ARIA_FEATURES=-packageUpdates,-installerUpdates`.
