# Windows: research and plan for Android parity

Goal: a Windows build that works and behaves the same as the Android app.
It should use the same catalog, the same stream resolution, the same
queue/gapless/EQ behaviour, downloads, previews, and system media controls.
Platform features that only exist on Android get the closest Windows
equivalent.

Read with [STREAMING.md](STREAMING.md) (provider and playback boundaries),
[PLAYER_QUEUE.md](PLAYER_QUEUE.md) (engine contracts, gapless, EQ),
[EXPLORE.md](EXPLORE.md) (preview engine), [WIDGETS.md](WIDGETS.md) (what the
Android widgets do) and [RELEASE.md](RELEASE.md).

## Status (as built)

D0 is partly done and D1 is built but not shipped. Where this differs from the
plan below, this section wins.

- **Feature flags** (`docs/PLATFORM_FEATURES.md`): every platform check in
  `lib/` now goes through `Features.current.has(Feature.x)`. Tests freeze each
  platform's shipped set and fail on direct platform reads. Android behaviour
  is unchanged.
- **Baseline:** `flutter analyze` is clean. 41 tests still fail; all were
  failing before this work. Most look for the `MiniPlayer`, which `66b0ecb`
  removed on purpose, so they are stale tests, not bugs. Fixed on the way:
  the player slider's missing `increasedValue`/`decreasedValue`.
- **Shared core:** `MetrolistBridge` became a thin adapter over
  `StillwaveCore` in `native/core`, compiled into Android through an extra
  source dir. Android `compileDebugKotlin` passes; **not yet run on a device**.
- **Sidecar:** `native/desktop` runs the core as `stillwave-core` (JSON lines
  on stdin/stdout, protocol version 1). Build:
  `android\gradlew.bat -p native\desktop installDist`. Verified against the
  live service: search, Home (sections and chips), resolve, unknown-method
  error.
- **Dart:** `MetrolistPlatform` calls through `ProviderTransport`
  (`MethodChannelTransport` on Android, `CoreProcessTransport` on Windows with
  restart, timeouts and a protocol check). Windows has the `providerSidecar`
  flag at `preview`, so it is on in debug/profile builds and off in release.
  `STILLWAVE_CORE` overrides where the sidecar is found.
- **Not done:** the Windows build itself (Developer Mode is off on this
  machine, so `flutter build windows` stops at the symlink check), packaging
  the core with a trimmed JRE, SABR over loopback (`supportsSabr` is false on
  Windows, so only direct URLs are used), token minting, and D2 onward.

## 1. Where Windows stands today

Today's Windows build runs the shared Flutter UI. Nearly every live feature
sits behind an Android-only channel, so on Windows it silently returns empty
results or is disabled.

| Feature | Android | Windows today |
| --- | --- | --- |
| Search, typed search, suggestions, continuations | `MetrolistPlatform` → `MetrolistBridge.kt` (InnerTubeX) | Only the `searchCategory` song fallback through `YoutubeMusicDiscovery` (WEB_REMIX) |
| Home + chips, moods, related, radio/recommendations, album/artist/playlist pages, Explore `hook` | same bridge | **Empty.** `MetrolistPlatform.available` is false, so every call returns `const []` |
| Stream resolution | InnerTubeX extractor, client health, failure reports, SABR | `youtube_explode_dart` with a VISIONOS profile, plus persisted expiring URLs |
| Playback engine | `NativeMedia3AudioEngine`: Positioned, Equalizer, RemoteTransport, Transition, Gapless, OutputAware | `JustAudioEngine` over `just_audio_media_kit`: Positioned, Equalizer (bypassed). No gapless, no remote transport, no output detection |
| 10-band EQ, preamp, auto headroom, loudness normalization, mono | `DynamicsProcessing` + `StillwaveMonoAudioProcessor` | Not applied |
| Background / system media controls | Media3 session, notification, lock screen | None. No SMTC (Windows media flyout), and media keys only work while the window has focus |
| Explore previews | `StillwavePreviewPlayer.kt` (pool of 3 ExoPlayers) | `JustAudioPreviewEngine` |
| Downloads (MP3 192k, ID3v2.3, `Music/Stillwave`) | `StillwaveDownloads.kt` + FFmpegKit | Disabled: "Downloads are supported on Android." |
| Widgets + app shortcuts | RemoteViews widgets, `shortcuts.xml`, `MainActivity` forwards `open`/`command` | None |
| Backup file save/open | `stillwave/backup` (SAF) | Copy and paste only |
| Notification permission | `stillwave/permissions` | Not needed |
| Lyrics (LRCLIB), persistence, Home/Library ranking, all UI | Dart | Same Dart code, already works |

Other findings from the investigation:

- **The Windows build does not compile on this machine yet.** `flutter build
  windows` stops with *"Building with plugins requires symlink support"*.
  Developer Mode has to be on (`start ms-settings:developers`). This is a
  host setting, not a code problem.
- `flutter analyze` reports 1 error (`test/screen_audit_test.dart:45`,
  `SplashPage` is missing `s`). `flutter test` has 44 failing tests. Fix this
  baseline before porting, or it will hide regressions.
- `lib/data/audio/media_kit_audio_engine.dart` (`MediaKitAudioEngine`) exists
  but nothing constructs it. It is the natural starting point for the Windows
  engine.
- The intro (`intro_view.dart`) and `DownloadsViewModel` use
  `defaultTargetPlatform == TargetPlatform.android` as a stand-in for "has
  downloads". These checks must become capability checks.

## 2. Key research result: InnerTubeX runs on Windows unchanged

InnerTubeX is **Kotlin Multiplatform**. The pinned commit
(`1956379e…`) publishes `android`, `desktop` (JVM 17), `iosArm64` and
`iosSimulatorArm64` variants, and the JVM variant is
`innertubex-desktop`. Its JS helper QuackJS is pure Kotlin: no JNI, no
native libraries, no JS engine. The Android AAR's classes contain **no
`android.*` references**. Pages, extraction, cipher, strategy and the
`sabr` package all live in shared JVM code. The license is GPL-3.0, the same
obligation the Android app already has.

**Spike (2026-12-20, this machine, JDK 25, Gradle 9.5, Kotlin 2.5.0).** A
50-line JVM program used
`com.github.MetrolistGroup.innertubex:innertubex-desktop:<pinned sha>` and
`ktor-client-okhttp`, with a no-op `TokenProvider` and an in-memory
`PlayerConfigRepository`:

```
search: 20 songs in 1232 ms (cold JVM)
home: 2 sections
extract khnokW3Mw24: 238 ms client=VISIONOS mime=audio/webm br=165002 loud=3.49  fetch=206 bytes=65536
extract uSFXOBaqiR8: 178 ms client=VISIONOS mime=audio/webm br=158020 loud=-0.55 fetch=206
extract LxgnIhjQFuE: 250 ms client=VISIONOS mime=audio/webm br=146242 loud=3.39  fetch=206
extract dQw4w9WgXcQ: 191 ms client=VISIONOS mime=audio/webm br=136544 loud=0.98  fetch=206
```

Search, Home and extraction worked. Extraction returned loudness data for
normalization, and the direct audio URLs were fetchable with a range
request. No PoToken was needed for the client InnerTubeX picked. The
Android Home also merges charts and search shelves; that logic sits in the
bridge, so it comes along once the bridge is shared (D1).

### Options considered for the provider layer

| Option | Parity | Cost | Verdict |
| --- | --- | --- | --- |
| **A. Shared Kotlin core in a JVM sidecar process** | Same code as Android: same parsing, client fallback, health, SABR | Bundles a trimmed JRE (~40 MB). JVM start ~0.5 s, hidden behind the splash | **Chosen** |
| B. Port the bridge and InnerTubeX to Dart | Two implementations drift. Cipher, client strategy and SABR/UMP would need rewriting | Very large, ongoing | Rejected |
| C. Keep `youtube_explode_dart` and extend `YoutubeMusicDiscovery` | Different results and failure modes from Android | Medium, never equal | Rejected |
| D. JVM embedded in-process via JNI from the C++ runner | Same code | Hard to build; a JVM crash takes the UI down | Rejected |
| E. Kotlin/Native `mingwX64` | Same code, no JRE | InnerTubeX and QuackJS publish no mingw target | Revisit later |
| F. GraalVM `native-image` of option A | Same code, ~50 ms start, less RAM | Reflection config for kotlinx/ktor | Optional polish of A (D6) |

## 3. Target architecture

```
Flutter (Dart, unchanged UI + view models)
 ├─ MetrolistPlatform ──transport──┬─ Android: MethodChannel stillwave/metrolist → MetrolistBridge.kt (thin adapter)
 │                                 └─ Windows: CoreProcess (JSON lines over stdin/stdout) → stillwave-core (javaw)
 │                                                    └─ both call StillwaveCore (shared Kotlin, InnerTubeX)
 ├─ WindowsAudioEngine (media_kit / libmpv)  ← plays https:// or http://127.0.0.1:<port>/s/<token>/… from the core
 ├─ MediaKitPreviewEngine (Explore)
 └─ C++ runner plugins (channel stillwave/windows): SMTC, audio endpoints, taskbar/jump list, single instance, WebView2 PoToken
```

### 3.1 Shared core (`native/core`)

- Move the body of `MetrolistBridge.handle` into a plain Kotlin module,
  `StillwaveCore`, with `suspend fun call(method: String, args: Map<String,
  Any?>): Any?`. The method names and the returned maps stay exactly as they
  are today, so all the Dart parsing in `metrolist_platform.dart` is
  reused unchanged.
- Inject the platform pieces through a small `CorePlatform` interface:
  - `PlayerConfigRepository` persistence: SharedPreferences on Android, a JSON
    file in `%LOCALAPPDATA%\Stillwave\core` on Windows.
  - `TokenProvider`: `AndroidTokenProvider` on Android; on Windows, none at
    first, then WebView2 in D5.
  - Turning a SABR bootstrap into a playable URI (`toChannelMaps`).
- Android keeps a ~80-line `MetrolistBridge` that adapts the MethodChannel to
  `StillwaveCore`. Do this refactor first and verify it on the device, since
  Android is the shipping product.
- Gradle layout: `native/core` (Kotlin JVM library, the Android app depends
  on it through `include(":core")` with `projectDir`), and `native/desktop`
  (the `stillwave-core` application with the JSON-RPC main and loopback
  server).

### 3.2 Sidecar protocol and lifecycle

- One JSON object per line. Requests: `{"id":1,"method":"search","args":{…}}`.
  Replies: `{"id":1,"result":…}` or `{"id":1,"error":{"code","message"}}`.
  Unsolicited messages: `{"event":"ready","port":…,"secret":…}`, `log`, and
  later `mintPoToken` (a request from the core to Dart).
- Started with `javaw.exe` (no console window flash) from the bundled
  runtime. Options: `-Xmx256m -XX:+UseSerialGC -XX:TieredStopAtLevel=1`, plus
  an AppCDS archive built at package time to speed up startup.
- The core exits when stdin closes. The runner also places it in a Job Object
  with `KILL_ON_JOB_CLOSE`, so a crashed or killed UI never leaves an orphan
  process.
- If the core dies, Dart restarts it with backoff. In-flight calls fail with
  the same "can't be played right now" path Android already handles.
- Preserve the cancellation and timeout semantics: each Dart call has the
  same timeouts as on Android, and a cancelled `resolve` is dropped on both
  sides.

### 3.3 Loopback stream server (SABR and bounded ranges)

- On Android, SABR streams and streams with `requireBoundedRange` /
  `useRangeChunks` are played through custom Media3 `DataSource`s.
  libmpv cannot speak SABR.
- The core runs a `com.sun.net.httpserver` server on `127.0.0.1:0`. It
  serves `/s/<secret>/<videoId>` with Range support. `SabrInputStream` moves
  to `native/core` almost unchanged; only the `StillwaveSabrDataSource`
  wrapper is Media3-specific. A per-launch random secret keeps other local
  processes out.
- The resolver returns `http://127.0.0.1:…` candidates for SABR and
  chunked streams, and direct `https://` for everything else, the same split
  Android makes. Downloads reuse the same endpoint.

### 3.4 Playback engine (`WindowsAudioEngine`, media_kit/libmpv)

Build it from the unused `MediaKitAudioEngine` and implement all six
contracts `NativeMedia3AudioEngine` implements:

| Contract | libmpv mechanism |
| --- | --- |
| Positioned | `open(Media(uri, httpHeaders), play: false)`, seek, then play |
| Gapless | 2-item playlist: `add(next)`, `gapless-audio=weak`, `prefetch-playlist=yes`. A `playlist-pos` change without a call from us is reported on `autoTransitions`. `clearNext` removes item 2 |
| Equalizer | `af` = `lavfi=[equalizer=f=31:t=o:w=1:g=…]…` ×10 (centres from `AudioEqualizerSettings.frequencies`) + `@pre:volume` + `@norm:volume` + `@mono:pan=stereo|c0=.5*c0+.5*c1|c1=.5*c0+.5*c1`. Rebuild the chain only when bands change; use `af-command` to update the preamp and per-track normalization without rebuilding it. Report `active` / `bypassed` like Android |
| Normalization | `AudioEqualizerSettings.normalizationGainDb(loudnessDb)` applied to `@norm` on each item start, including gapless transitions |
| OutputAware | C++ `IMMDeviceEnumerator` + `IMMNotificationClient` for the default render endpoint. Kind comes from `PKEY_Device_EnumeratorName` (`BTHENUM`/`BTHLEDEVICE` → bluetooth, `USB` → usb) and `PKEY_AudioEndpoint_FormFactor` (headphones/headset → wired, else speaker). libmpv `audio-device=auto` follows the default device |
| RemoteTransport | SMTC `ButtonPressed` (next/previous) → `remoteCommands`; `updateTransport` → `IsNextEnabled`/`IsPreviousEnabled` |
| Transition | Stop the old item and keep the SMTC session in "changing" state while the next track resolves |

Fallback to the second candidate on error, failure/success reporting to the
core (`reportPlaybackFailure` with the HTTP status), and the sanitized errors
all stay the same as in the other engines.

Put the af-string builder in a pure Dart function so it can be unit-tested
without libmpv.

### 3.5 System integration (C++ in `windows/runner`, channel `stillwave/windows`)

- **SMTC** (the Windows media flyout, hardware media keys, the lock screen,
  and Bluetooth headset buttons) through C++/WinRT
  `ISystemMediaTransportControlsInterop::GetForWindow`:
  - Title, artist, album and artwork URI.
  - Playback status, and timeline updated on state changes and seeks (not on
    every position tick).
  - Next/previous enabled states.
  - Seek requests.

  This replaces the Media3 session and notification. Prefer in-repo C++ over
  the `smtc_windows` package, which needs a Rust toolchain.
- **Keep playing when the window closes.** Use `window_manager` to hide to
  the tray instead of quitting, and `tray_manager` for a menu with Play/Pause,
  Next, Previous, Like, Open Stillwave and Quit. This is the desktop version
  of Android's service-owned engine.
- **Single instance.** A named mutex, with the second launch forwarding its
  arguments (`--open=search`, `--command=shuffleLiked`) over `WM_COPYDATA`.
  Dart receives them as the same `WidgetCommand`s that `MainActivity`
  produces today, so the handling code is shared.
- **Window polish.** Minimum size, remembered size and position, and a dark
  title bar that follows the theme (`DWMWA_USE_IMMERSIVE_DARK_MODE`).

### 3.6 Widgets and shortcuts: Windows equivalents

| Android | Windows |
| --- | --- |
| Now Playing widget (art, title, prev/play/next, like) | SMTC flyout (free once 3.5 exists), plus **taskbar thumbnail toolbar** (prev/play-pause/next via `ITaskbarList3::ThumbBarAddButtons`), plus tray menu |
| Start listening widget (For you / Liked / Downloads / Playlists) | **Compact mini-player window** (always on top, about 360×120). Optional later: a Windows 11 Widgets Board provider |
| App shortcuts: Search, Shuffle liked, Downloads | **Jump list tasks** (`ICustomDestinationList`) launching `stillwave.exe --open=search`, `--command=shuffleLiked` or `--open=downloads`, forwarded by single instance |
| Widgets settings page | Becomes "Taskbar & tray" on Windows (Close to tray, Mini player, Jump list) |

A Windows 11 Widgets Board provider needs package identity (MSIX), a COM
`IWidgetProvider` and Adaptive Card templates. That is a large job, so it is
optional (D6).

### 3.7 Downloads

- Same flow and same `stillwave/downloads` method names (`download`,
  `cancel`, `size`, `exists`, `delete`, `share`), implemented in the core:
  1. Resolve the stream.
  2. Fetch it, including SABR and chunked ranges, through the same code.
  3. Encode with a bundled **`ffmpeg.exe`** (an audio-only build with
     `libmp3lame`; LGPL as a separate process) using the exact
     `StillwaveMp3Encoder` arguments (`-c:a libmp3lame -b:a 192k
     -id3v2_version 3`, title/artist/album).
  4. Write to `%USERPROFILE%\Music\Stillwave` (`FOLDERID_Music`).
- `share` becomes "Show in folder" (`explorer /select,`). Downloaded files
  play through `LocalPlaybackResolver` unchanged.
- Progress events use the existing event stream shape.

### 3.8 Small items

- Backup files: `file_selector` (first-party, supports Windows) behind
  `BackupFiles`.
- Permissions: `AppPermissions.notificationStatus()` → `notNeeded` on
  Windows.
- PoToken (D5): the core sends `mintPoToken` to Dart. The runner hosts a
  hidden WebView2 (preinstalled on Windows 10/11) that runs the same
  BotGuard flow as `BotGuardPoTokenMinter.kt`. It isn't needed for the
  client chosen today (see spike), but it keeps the fallback clients working
  as they do on Android.
- Replace every `defaultTargetPlatform == TargetPlatform.android` feature
  check with a `PlatformFeatures` value (`downloads`, `widgets`,
  `systemMediaControls`, `backupFiles`) owned by `MusicSession`. The intro,
  What's new and settings then read it.

## 4. Phased plan

Each phase ends with Android still passing its checks. Phases D1–D2 are the
"works the same" core; D3–D4 complete parity; D5–D6 harden and ship.

### D0. Baseline (small)
- Turn on Developer Mode; `flutter build windows` and `flutter run -d windows`
  in demo mode.
- Fix the analyzer error and the 44 failing tests so the suite is green.
- Add `PlatformFeatures` and replace the Android checks (no behaviour change
  yet).

### D1. Shared core + sidecar (large)
- Extract `StillwaveCore` into `native/core`; Android `MetrolistBridge`
  becomes an adapter. **Verify on the Android device** (search, Home, play,
  SABR, downloads).
- Add `native/desktop` with the JSON-RPC main, the file-backed
  `PlayerConfigRepository`, and a no-op token provider.
- Dart: a `_MetrolistTransport` interface with MethodChannel (Android) and
  `CoreProcess` (Windows) implementations. `MetrolistPlatform.available`
  becomes true on Windows once the core is ready.
- Build integration: a CMake custom step (or a `tool/build_windows.ps1`
  script) runs `gradlew :desktop:installDist` and `jlink` (modules from
  `jdeps --print-module-deps`) and copies `core/` next to `stillwave.exe`.
- Tests: decode recorded Android channel payloads through the JSON transport
  and assert identical `Song`/`SearchHit`/section output (parity fixtures).
- Done when Home, chips, moods, search tabs with paging, suggestions,
  album/artist/playlist pages, related and radio match Android for the same
  account-less session.

### D2. Playback parity (large)
- `WindowsAudioEngine` with all six contracts (3.4), including the EQ chain,
  normalization, mono and gapless.
- Loopback stream server + `SabrInputStream` in the core (3.3).
- Remove the `youtube_explode_dart` resolution path on Windows, and keep it
  only where no core exists (Linux/macOS/iOS). The persisted URL cache goes
  away with it on Windows.
- Done when queue, gapless next, repeat/shuffle, seek, retry on 403, EQ
  presets and normalization behave like on the device. Check by ear and with
  an integration test on `-d windows`.

### D3. System integration (medium)
- SMTC, media keys, close to tray, tray menu, output-device detection with
  per-device EQ presets, window polish, `file_selector` backup, and the
  `notNeeded` permission.

### D4. Downloads, Explore, shortcuts (medium–large)
- Downloads through the core + `ffmpeg.exe` (3.7).
- `MediaKitPreviewEngine`: a pool of 3 parked players with fade in/out,
  mirroring `StillwavePreviewPlayer.kt`. Measure swipe-to-sound latency.
- Single instance + jump list + thumbnail toolbar + mini-player window.
  Update intro/What's new copy through `PlatformFeatures`.

### D5. Hardening (medium)
- WebView2 PoToken minter, plus client-health persistence across launches.
- Core crash/restart tests, and memory and startup measurements (target:
  playable within 2 s of a cold launch).
- Offline and slow-network behaviour, and sleep/resume. Check that
  Bluetooth headset connect/disconnect moves the EQ preset.

### D6. Packaging and release (medium)
- Version and icon in `Runner.rc`, using the same brand icon as Android.
- Installer: **Inno Setup** for v1, unpackaged, with per-user install and no
  admin. MSIX only if the Widgets Board provider is wanted.
- Authenticode signing, so SmartScreen does not warn on every build.
- GPL/LGPL notices: InnerTubeX, ffmpeg, libmpv.
- Document it in `RELEASE.md`.
- Optional: GraalVM `native-image` core, Widgets Board provider, arm64 build.

Rough installed size: Flutter ~25 MB + libmpv ~30 MB + jlink runtime ~40 MB +
core jars ~15 MB + ffmpeg ~15 MB ≈ 125 MB (≈60 MB compressed installer).
These are estimates to confirm in D6.

## 5. Decisions to make (none block D0–D2)

1. Installer format: Inno Setup (simple, no identity) or MSIX (identity,
   required for a Windows 11 Widgets Board provider). Microsoft Store
   distribution is unlikely to be accepted for this kind of app.
2. What the close button does by default: hide to tray and keep playing
   (recommended, matches Android), or quit.
3. Whether the Windows 11 Widgets Board provider is in scope at all.
4. A code-signing certificate (cost) and where its secrets live. Follow the
   RELEASE.md rule: keep them outside the repo.

## 6. Guardrails

- One provider implementation. Never fork bridge logic into Dart or a second
  Kotlin copy. Behaviour changes go into `native/core` and ship to both
  platforms.
- Keep the method names and map shapes of `stillwave/metrolist`,
  `stillwave/downloads` and the engine contracts. Windows adds transports,
  not new contracts.
- Do not forward position ticks to SMTC or the tray. Update them only on
  state changes, the same rule as for widgets.
- The loopback server binds to `127.0.0.1` only, requires the per-launch
  secret, and never logs URLs, cookies or tokens (`sanitizeError`).
- Platform folders stay out of `flutter analyze`. Add C++ unit-free logic
  (af builder, device-kind mapping) on the Dart side where it can be tested.
