# Windows: research and plan for Android parity

Goal: a Windows build that works and behaves the same as the Android app.
It should use the same catalog, the same stream resolution, the same
queue/gapless/EQ behaviour, downloads, previews, and system media controls.
Platform features that only exist on Android get the closest Windows
equivalent. Windows also gets a proper desktop layout and input model (§4)
and a short list of desktop-only improvements (§5). None of this may change
Android: every Windows difference sits behind a feature flag (§6).

Read with [PLATFORM_FEATURES.md](PLATFORM_FEATURES.md) (how platforms stay
apart), [STREAMING.md](STREAMING.md) (provider and playback boundaries),
[PLAYER_QUEUE.md](PLAYER_QUEUE.md) (engine contracts, gapless, EQ),
[EXPLORE.md](EXPLORE.md) (preview engine), [WIDGETS.md](WIDGETS.md) (what the
Android widgets do), [DESIGN_SYSTEM.md](DESIGN_SYSTEM.md) and
[RELEASE.md](RELEASE.md).

Contents: Status · 1 Today · 2 Research · 3 Architecture · 4 Desktop layout
and input · 5 Improvements · 6 Feature-flag rollout · 7 Repository layout ·
8 Build, packaging, CI · 9 Testing · 10 Phased plan · 11 Risks ·
12 Decisions · 13 Guardrails

## Status (as built)

This is a release candidate. The Windows features below run on real Windows,
in an AOT build against the packaged core, and every Windows flag is `stable`
(shipped in release builds). Where this differs from the plan below, this
section wins.

- **Feature flags** (`docs/PLATFORM_FEATURES.md`): every platform check in
  `lib/` goes through `Features.current.has(Feature.x)`. Tests freeze each
  platform's shipped set and fail on direct platform reads. Windows-only
  flags: `providerSidecar`, `mpvEngine`, `desktopShell`, `systemMediaControls`,
  `trayPlayback`, `windowChrome`, `desktopDownloads`, `pooledPreview` (and
  `downloads`). Android behaviour is unchanged.
- **Shared core and sidecar:** `native/core` runs on Android and as the
  `native/desktop` JVM sidecar (JSON lines, protocol 1). Verified live: search,
  Home, resolve. Android `compileDebugKotlin` passes; **the Android device has
  not been re-checked** after the bridge and track-action refactors.
- **Playback (`MpvAudioEngine`):** libmpv through media_kit with gapless
  (`playlist.index`), ten-band EQ as one `lavfi` `af`, gain through mpv
  `volume`, mono through `audio-channels`, remote transport and an injectable
  output list. The bundled audio-only libmpv has **only** the `equalizer`
  filter (volume, pan, aformat and the rest fail), which shaped `AfChain`.
  Integration test: resolve, play, EQ, pause, seek, gapless advance.
- **Desktop shell:** now-playing bar, queue/lyrics side panel (docked at
  1280+, overlay below), keyboard shortcuts, right-click track menu and a
  settings section. The phone layout is untouched when the flag is off.
- **System integration:** SMTC (C++/WinRT), tray with close-to-tray, single
  instance with launch-argument forwarding, saved window placement, minimum
  size and dark title bar. Verified by reading the Windows media session.
- **Downloads:** Dart in `DesktopDownloads` with 4 MB Range requests (whole
  file requests are throttled) and ffmpeg MP3 encoding (ID3v2.3), saved to
  `Music\Stillwave`. Without ffmpeg it saves the original m4a. Integration
  test downloads, then plays offline from disk.
- **Explore preview:** `MediaKitPreviewEngine`, a pool of up to three parked
  libmpv players with fades, loop and clip end. Integration test with a
  generated WAV.
- **Baseline:** `flutter analyze` is clean. 39 tests fail and all failed
  before this work (stale tests that look for the removed `MiniPlayer`);
  untouched pending a decision to update or delete them.
- **Packaging:** `tool/build_windows.ps1` builds the core, stages a jlink
  runtime (37 MB) with the jars, optionally ffmpeg, and CMake installs them
  beside `stillwave.exe`; the locator prefers `core\\runtime\\bin\\javaw.exe`.
  Needs a JDK with jmods (Temurin 21 works; Android Studio's JBR does not).
  The release build starts. Verified by hand that the bundled runtime answers
  a search.
- **Streams (loopback server):** the sidecar hands libmpv a `127.0.0.1` URL
  and fetches the real stream in 4 MB ranges (`StreamServer.kt`). googlevideo
  throttles a request with no `Range` header to ~30 KB/s, which made 11 of 12
  test songs stall; now 12 of 12 start (`integration_test/windows_reliability_test.dart`).
  SABR is ported too: `SabrInputStream` moved from `android/` into
  `native/core` (Android compiles it from there, unchanged) and the same server
  serves it to libmpv.
- **PoTokens (WebView2):** `DesktopTokenProvider` mints BotGuard tokens like
  Android's `AndroidTokenProvider`. `DesktopBotGuard` is the Android minter
  with the WebView swapped for `DesktopBrowser`, which drives a hidden WebView2
  in the runner (`webview_host.cpp`: one in-memory page under the youtube.com
  origin, every other request blocked) through Dart. A token pair takes ~2.5 s,
  is cached 10 minutes, and the browser closes after 4 idle minutes. If WebView2
  is missing or BotGuard fails the provider returns nothing for 30 s and the
  extractor keeps using the clients that need no token. Verified with real
  streams read past the first megabyte: `WEB_REMIX` (token-bound URL),
  `WEB_REMIX_SABR` and `WEB_SABR` (SABR through the loopback server) all
  deliver (`integration_test/windows_potoken_test.dart`). Today the extractor
  still tries VISIONOS first, so tokens are the fallback chain, as on Android.
  WebView2 SDK: pinned NuGet package, hash-checked at configure time. The
  runtime is Evergreen (in Windows 11; Windows 10 usually has it).
- **Output devices:** libmpv's device list in a picker (bar button and
  Settings), remembered, back to the system default when the device goes, and
  feeding per-output EQ presets. Integration test on real hardware.
- **Jump list:** play mix, shuffle liked, search, explore, downloads; the
  tasks launch or reach the running instance through the launch arguments.
- **Backup files:** native open/save dialogs; Dart reads and writes the file.
- **Installer:** `installer/stillwave.iss` (Inno Setup, per-user, ~87 MB with
  ffmpeg), plus a portable zip. Silent install, launch and uninstall verified.
  See `docs/RELEASE.md`. The core exits when the app does.
- **Not done:** a minimal ffmpeg of a few MB instead of the 127 MB build,
  code signing (needs a certificate), taskbar toolbar and progress,
  mini-player window, an update check, DPI/Narrator passes, and a CI run of
  `.github/workflows/windows.yml`. The Android device check after the shared
  core refactor is also still owed.

## 1. Where Windows stands today

The Windows build runs the shared Flutter UI. With the sidecar flag on (debug
builds), the catalog now comes from the shared core. Everything else is still
the generic desktop fallback.

| Feature | Android | Windows today |
| --- | --- | --- |
| Search, typed search, suggestions, continuations | `MetrolistPlatform` → `MetrolistBridge.kt` → `StillwaveCore` | Same core through the sidecar (debug builds). Release: `searchCategory` song fallback only |
| Home + chips, moods, related, radio, album/artist/playlist pages, Explore `hook` | same core | Same core through the sidecar (debug). Release: empty |
| Stream resolution | InnerTubeX extractor, client health, failure reports, SABR | Core resolve, direct URLs only (no SABR). Falls back to `youtube_explode_dart` |
| Playback engine | `NativeMedia3AudioEngine`: Positioned, Equalizer, RemoteTransport, Transition, Gapless, OutputAware | `JustAudioEngine` over `just_audio_media_kit`: Positioned, Equalizer (bypassed). No gapless, no remote transport, no output detection |
| 10-band EQ, preamp, auto headroom, loudness normalization, mono | `DynamicsProcessing` + `StillwaveMonoAudioProcessor` | Not applied |
| Background / system media controls | Media3 session, notification, lock screen | None. No SMTC (Windows media flyout), and media keys only work while the window has focus |
| Explore previews | `StillwavePreviewPlayer.kt` (pool of 3 ExoPlayers) | `JustAudioPreviewEngine` |
| Downloads (MP3 192k, ID3v2.3, `Music/Stillwave`) | `StillwaveDownloads.kt` + FFmpegKit | Disabled ("Downloads are supported on Android.") |
| Widgets + app shortcuts | RemoteViews widgets, `shortcuts.xml`, `MainActivity` forwards `open`/`command` | None |
| Backup file save/open | `stillwave/backup` (SAF) | Copy and paste only |
| Notification permission | `stillwave/permissions` | Not needed |
| Layout | Phone layout; rail at ≥760 for tablets | Same rail layout. No persistent now-playing bar, no context menus, three shortcuts, no window state |
| Lyrics (LRCLIB), persistence, Home/Library ranking, all views | Dart | Same Dart code, already works |

Other findings:

- **The Windows build does not compile on this machine yet.** `flutter build
  windows` stops with *"Building with plugins requires symlink support"*.
  Developer Mode has to be on (`start ms-settings:developers`). This is a
  host setting, not a code problem.
- `lib/data/audio/media_kit_audio_engine.dart` (`MediaKitAudioEngine`) exists
  but nothing constructs it. It is the starting point for the Windows engine.
- The runner (`windows/runner/main.cpp`) is the Flutter template: title
  `stillwave`, 1280×720 at (10,10), quit on close, no single instance.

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
request. No PoToken was needed for the client InnerTubeX picked.

### Options considered for the provider layer

| Option | Parity | Cost | Verdict |
| --- | --- | --- | --- |
| **A. Shared Kotlin core in a JVM sidecar process** | Same code as Android: same parsing, client fallback, health, SABR | Bundles a trimmed JRE (~40 MB). JVM start ~0.5 s, hidden behind the splash | **Chosen, built** |
| B. Port the bridge and InnerTubeX to Dart | Two implementations drift. Cipher, client strategy and SABR/UMP would need rewriting | Very large, ongoing | Rejected |
| C. Keep `youtube_explode_dart` and extend `YoutubeMusicDiscovery` | Different results and failure modes from Android | Medium, never equal | Rejected |
| D. JVM embedded in-process via JNI from the C++ runner | Same code | Hard to build; a JVM crash takes the UI down | Rejected |
| E. Kotlin/Native `mingwX64` | Same code, no JRE | InnerTubeX and QuackJS publish no mingw target | Revisit later |
| F. GraalVM `native-image` of option A | Same code, ~50 ms start, less RAM | Reflection config for kotlinx/ktor | Optional polish of A (D6) |

## 3. Target architecture

```
Flutter (Dart: shared views + view models; desktop frame behind Feature.desktopShell)
 ├─ MetrolistPlatform ──ProviderTransport──┬─ Android: MethodChannel stillwave/metrolist → MetrolistBridge.kt (adapter)
 │                                         └─ Windows: CoreProcessTransport (JSON lines) → stillwave-core (javaw)
 │                                                           └─ both call StillwaveCore (native/core, InnerTubeX)
 ├─ DownloadsViewModel ──same transport idea── stillwave/downloads → StillwaveDownloads.kt | core + ffmpeg.exe
 ├─ MpvAudioEngine (media_kit / libmpv)  ← https:// or http://127.0.0.1:<port>/s/<secret>/… from the core
 ├─ MediaKitPreviewEngine (Explore, pool of 3)
 └─ C++ runner (channel stillwave/windows): SMTC, audio endpoints, taskbar/jump list, single instance,
                                             window state, tray, WebView2 PoToken
```

### 3.1 Shared core (`native/core`) — built

- `StillwaveCore.handle(CoreCall, CoreResult)` holds the whole bridge. The
  method names and the returned maps are the same as before, so the Dart
  parsing in `metrolist_platform.dart` is reused unchanged.
- Platform pieces come through `CorePlatform`: `playerConfigRepository`
  (SharedPreferences on Android, `player-config.json` on Windows),
  `tokenProvider` (`AndroidTokenProvider`; none on Windows until D5),
  `callbackDispatcher`, `supportsSabr` and `registerSabr(bootstrap)`.
- Android compiles the folder through
  `sourceSets.main.java.directories.add("../../native/core/src/main/kotlin")`;
  the desktop app uses `kotlin.srcDir`. No Gradle module include is needed.
- D2 adds `native/core/.../sabr/` (the `SabrInputStream` part of
  `android/.../stillwave/sabr/`, minus the Media3 `DataSource` wrapper) and the
  download pipeline pieces that are not Android-specific.

### 3.2 Sidecar protocol and lifecycle

- One JSON object per line. Requests: `{"id":1,"method":"search","args":{…}}`.
  Replies: `{"id":1,"result":…}` or `{"id":1,"error":{"code","message"}}`.
  Events: `{"event":"ready","protocol":1}` today; D2 adds `port`/`secret` to
  `ready`, D4 adds `download` progress events, D5 adds `mintPoToken` (a
  request from the core to Dart) and `log`.
- **Protocol versioning:** any change to message shapes bumps `protocol`.
  Dart refuses a mismatched core (already enforced), so a stale `core/`
  folder can never half-work.
- Started with `javaw.exe` (no console window) from the bundled runtime.
  Options: `-Xmx256m -XX:+UseSerialGC -XX:TieredStopAtLevel=1`, plus an AppCDS
  archive built at package time to speed up start.
- The core exits when stdin closes. The runner also places it in a Job Object
  with `KILL_ON_JOB_CLOSE`, so a crashed or killed UI never leaves an orphan.
- If the core dies, Dart restarts it on the next call (built). In-flight calls
  fail with the same "can't be played right now" path Android already handles.
- **Warm start:** the transport starts the core during the splash, so the
  first Home request does not pay the JVM start.

### 3.3 Loopback stream server (SABR and bounded ranges)

- On Android, SABR streams and streams with `requireBoundedRange` /
  `useRangeChunks` are played through custom Media3 `DataSource`s.
  libmpv cannot speak SABR.
- The core runs a `com.sun.net.httpserver` server on `127.0.0.1:0`. It
  serves `/s/<secret>/<token>` with Range support. `SabrInputStream` moves
  to `native/core` almost unchanged. A per-launch random secret keeps other
  local processes out.
- `registerSabr` on desktop returns `http://127.0.0.1:<port>/s/<secret>/<token>`
  and `supportsSabr` becomes true; the resolver then makes the same split
  Android makes. Downloads reuse the same endpoint.

### 3.4 Playback engine (`MpvAudioEngine`, media_kit/libmpv)

Build it from the unused `MediaKitAudioEngine`. Name it for libmpv, not
Windows, so Linux can adopt it later by flipping a flag. Implement all six
contracts `NativeMedia3AudioEngine` implements:

| Contract | libmpv mechanism |
| --- | --- |
| Positioned | `open(Media(uri, httpHeaders), play: false)`, seek, then play |
| Gapless | 2-item playlist: `add(next)`, `gapless-audio=weak`, `prefetch-playlist=yes`. A `playlist-pos` change without a call from us is reported on `autoTransitions`. `clearNext` removes item 2 |
| Equalizer | `af` = `lavfi=[equalizer=f=31:t=o:w=1:g=…]…` ×10 (centres from `AudioEqualizerSettings.frequencies`) + `@pre:volume` + `@norm:volume` + `@mono:pan=stereo|c0=.5*c0+.5*c1|c1=.5*c0+.5*c1`. Rebuild the chain only when bands change; use `af-command` for the preamp and per-track normalization. Report `active` / `bypassed` like Android |
| Normalization | `AudioEqualizerSettings.normalizationGainDb(loudnessDb)` applied to `@norm` on each item start, including gapless transitions |
| OutputAware | C++ `IMMDeviceEnumerator` + `IMMNotificationClient` for the default render endpoint. Kind from `PKEY_Device_EnumeratorName` (`BTHENUM`/`BTHLEDEVICE` → bluetooth, `USB` → usb) and `PKEY_AudioEndpoint_FormFactor` (headphones/headset → wired, else speaker). libmpv `audio-device=auto` follows the default device |
| RemoteTransport | SMTC `ButtonPressed` (next/previous) → `remoteCommands`; `updateTransport` → `IsNextEnabled`/`IsPreviousEnabled` |
| Transition | Stop the old item and keep SMTC in "changing" state while the next track resolves |

Fallback to the second candidate on error, failure/success reporting to the
core (`reportPlaybackFailure` with the HTTP status), and the sanitized errors
all stay the same as in the other engines.

Pure Dart pieces with unit tests, no libmpv needed: `buildAfChain(settings,
loudnessDb)`, `outputKindFor(enumerator, formFactor)`, and the playlist
state machine that turns `playlist-pos` changes into `autoTransitions`.

### 3.5 System integration (C++ in `windows/runner`, channel `stillwave/windows`)

- **SMTC** (the Windows media flyout, hardware media keys, the lock screen,
  and Bluetooth headset buttons) through C++/WinRT
  `ISystemMediaTransportControlsInterop::GetForWindow`: title, artist, album,
  artwork, playback status, a timeline updated on state changes and seeks
  (never per tick), next/previous enabled states, and seek requests. Prefer
  in-repo C++ over the `smtc_windows` package, which needs a Rust toolchain.
- **Keep playing when the window closes.** Close hides to the tray (decision
  12.2); the tray menu has Play/Pause, Next, Previous, Like, Open Stillwave
  and Quit. This is the desktop version of Android's service-owned engine.
  Write it in the runner (`Shell_NotifyIcon`) or use `tray_manager` +
  `window_manager`. Prefer the runner: fewer plugins, and the runner already
  owns the window.
- **Single instance.** A named mutex; the second launch forwards its
  arguments (`--open=search`, `--command=shuffleLiked`) over `WM_COPYDATA`.
  Dart receives them as the same `WidgetCommand`s that `MainActivity`
  produces today, so the handling code is shared.
- **Window.** Minimum size, remembered size/position/maximized (restored only
  if the rectangle is still on a connected monitor), and a dark title bar
  that follows the app theme (`DWMWA_USE_IMMERSIVE_DARK_MODE`). Title
  "Stillwave".

### 3.6 Widgets and shortcuts: Windows equivalents

| Android | Windows |
| --- | --- |
| Now Playing widget (art, title, prev/play/next, like) | SMTC flyout (free once 3.5 exists), **taskbar thumbnail toolbar** (prev/play-pause/next via `ITaskbarList3::ThumbBarAddButtons`), tray menu |
| Start listening widget (For you / Liked / Downloads / Playlists) | **Compact mini-player window** (§5). Optional later: a Windows 11 Widgets Board provider |
| App shortcuts: Search, Shuffle liked, Downloads | **Jump list tasks** (`ICustomDestinationList`) launching `stillwave.exe --open=search`, `--command=shuffleLiked` or `--open=downloads`, forwarded by single instance |
| Widgets settings page | Becomes "Taskbar & tray" on Windows (close to tray, mini player, jump list, start with Windows) |

A Windows 11 Widgets Board provider needs package identity (MSIX), a COM
`IWidgetProvider` and Adaptive Card templates. That is a large job, so it is
optional (D6).

### 3.7 Downloads

- Same flow and same `stillwave/downloads` method names (`download`,
  `cancel`, `size`, `exists`, `delete`, `share`), implemented in the core and
  reached through a `ProviderTransport`, the same way as the catalog:
  1. Resolve the stream.
  2. Fetch it, including SABR and chunked ranges, through the same code.
  3. Encode with a bundled **`ffmpeg.exe`** (audio-only build with
     `libmp3lame`; LGPL as a separate process) using the exact
     `StillwaveMp3Encoder` arguments (`-c:a libmp3lame -b:a 192k
     -id3v2_version 3`, title/artist/album, cover art).
  4. Write to `%USERPROFILE%\Music\Stillwave` (`FOLDERID_Music`).
- `share` becomes "Show in folder" (`explorer /select,`). Downloaded files
  play through `LocalPlaybackResolver` unchanged.
- Progress events use the existing event stream shape. The taskbar button
  shows overall progress (`ITaskbarList3::SetProgressValue`).

### 3.8 Small items

- Backup files: `file_selector` (first-party, supports Windows) behind
  `Feature.backupFiles`.
- Permissions: `AppPermissions.notificationStatus()` stays `notNeeded`
  (`Feature.notificationPermission` is off on Windows).
- PoToken (D5): the core sends `mintPoToken` to Dart. The runner hosts a
  hidden WebView2 (preinstalled on Windows 10/11) that runs the same
  BotGuard flow as `BotGuardPoTokenMinter.kt`. It isn't needed for the
  client chosen today (see spike), but it keeps the fallback clients working
  as they do on Android.

## 4. Desktop layout and input

A desktop window is not a big phone. Android tablets already get a rail at
≥760, so **all of this sits behind `Feature.desktopShell`** (Windows first,
Linux/macOS later). Android, including tablets, keeps today's layout and its
screen captures do not change.

Principles:

- Same screens, same view models, same design tokens
  ([DESIGN_SYSTEM.md](DESIGN_SYSTEM.md)). The desktop shell adds a frame around
  the existing pages; it never forks a page.
- Playback is always visible. On a phone you swipe to the player; on desktop
  the transport is on screen all the time.
- Every action reachable by touch is reachable by mouse (hover, right-click)
  and by keyboard.

### 4.1 Size classes

| Class | Window width | Layout |
| --- | --- | --- |
| Compact | < 760 | Phone layout unchanged (bottom navigation), plus the now-playing bar above it instead of the record slot |
| Medium | 760 – 1279 | Rail + content + **now-playing bar**. The side panel opens as an overlay sheet |
| Expanded | ≥ 1280 | Rail + content + **docked side panel** (Queue / Lyrics / Related, 360 px) + now-playing bar |

The window's minimum size is 400×600, so every class gets tested. Content
keeps the 1120 `contentWidth` cap; the extra width goes to the side panel.

### 4.2 Shell

```
┌──────────────────────────────────────────────────────────────────────────┐
│ Stillwave (native title bar, dark mode follows the theme)       ─  ▢  ✕ │
├────┬───────────────────────────────────────────────┬─────────────────────┤
│ ⌂  │                                               │ Queue│Lyrics│Related │
│ 🔍 │   current page (Home/Search/Library/Explore)  │  ▸ now playing      │
│ ♫  │   centered, max 1120                          │  1 next song        │
│ ✦  │                                               │  2 …   (drag to     │
│    │                                               │        reorder)     │
│ ⚙  │                                               │                     │
├────┴───────────────────────────────────────────────┴─────────────────────┤
│ [art] Title          ⏮  ⏯  ⏭   0:42 ━━━━━━●──── 3:15   ♡ ≡ ✎ EQ 🔊━━ ⧉ │
│       Artist                     shuffle · repeat         (device name)  │
└──────────────────────────────────────────────────────────────────────────┘
```

- **Rail** (`AppNavigation(rail: true)`): the four tabs, with Settings as the
  trailing gear (as in NAVIGATION_SETTINGS.md). The leading record button
  stays, and it opens the full player.
- **Now-playing bar** (new `NowPlayingBar`, 80 px, full width under rail and
  content; on Explore it floats over the feed like the bottom bar does):
  - Left: artwork, title and artist. Clicking the artwork or title opens the
    full player; clicking the artist opens the artist page.
  - Centre: shuffle, previous, play/pause, next, repeat, and the seek slider
    with times. Reuse the player's slider widget, including the
    `increasedValue`/`decreasedValue` semantics.
  - Right: like, queue/lyrics panel toggles, EQ sheet, volume slider with
    mute (volume is new on all engines; desktop-only UI), output device
    name, mini-player button.
  - Rebuild rules: position updates rebuild only the slider and time labels,
    never the whole bar (AGENTS.md "keep state updates scoped").
- **Side panel** (new `PlayerSidePanel`): tabs for Queue (body of `QueuePage`,
  with drag handles for mouse reordering), Lyrics (the synced lyrics view)
  and Related. Open/closed state and tab persist in preferences.
- **Full player** (`PlayerPage`): on desktop it opens as a route with a fade
  instead of a slide-up, Esc closes it, and at Expanded width it is two
  columns (artwork + transport left, lyrics/queue right). The swipe-down
  dismiss stays for touch screens.
- **Detail pages** (`DetailFrame`): unchanged, with the now-playing bar kept
  under them so playback controls never disappear on navigation.

### 4.3 Pointer

- **Hover:** rows and cards already use ink responses; add a visible hover
  state on `TrackRow` that reveals a play button over the artwork and a
  trailing "more" button (hidden until hover on desktop, always shown on
  touch).
- **Right-click:** `TrackRow`, `ArtworkCard`, queue rows and playlist rows
  open a `MenuAnchor` context menu with the same actions as their long-press
  options sheet (play next, add to queue, like, go to artist/album, add to
  playlist, download, hide). Both menus read one action list, so they cannot
  drift.
- **Double-click** a track row plays it (single click selects/focuses on
  desktop, plays on touch, matching desktop music players).
- **Mouse back/forward buttons** pop/push the navigator.
- **Scrollbars** are visible and draggable on desktop (a `ScrollBehavior`
  installed at `MaterialApp` behind the flag). Horizontal shelves scroll with
  Shift+wheel and show arrow buttons on hover.
- **Explore** steps one card per wheel notch (with a debounce), and shows
  like/skip buttons since there is no swipe.
- **Drag and drop:** reorder the queue and playlists with the mouse. Dropping
  local files on the window is out of scope.

### 4.4 Keyboard

One `DesktopShortcuts` widget, installed beside the existing
`CallbackShortcuts` in `app.dart` behind the flag. Bindings are ignored while
a text field has focus (except Esc and the Ctrl chords).

| Keys | Action |
| --- | --- |
| Space / Ctrl+Space | Play/pause (Ctrl+Space exists today) |
| Ctrl+→ / Ctrl+← | Next / previous (exist today) |
| Shift+→ / Shift+← | Seek ±5 s (±10 s with Alt) |
| Ctrl+↑ / Ctrl+↓, M | Volume up/down, mute |
| Ctrl+S / Ctrl+R | Toggle shuffle / cycle repeat |
| Ctrl+L | Like the current song |
| Ctrl+F or / | Focus search |
| Ctrl+1 … Ctrl+4 | Home, Search, Library, Explore |
| Ctrl+P | Open/close the full player |
| Ctrl+Q / Ctrl+Y | Toggle queue / lyrics panel |
| Ctrl+, | Settings |
| Esc | Close player, sheet, menu or search |
| Alt+← / Alt+→ | Back / forward |
| F11 | Full-screen player |
| Ctrl+Shift+Q | Quit (needed once close hides to tray) |
| ? or Ctrl+/ | Shortcut help sheet |

Focus order and visible focus rings are checked with the existing keyboard
tests, extended to the shell.

### 4.5 Window behaviour

- Remembered size, position and maximized state (`stillwave/windows`
  `windowState` get/set; restored only on a connected monitor).
- Per-monitor DPI v2 (the template manifest already opts in); verify at 100%,
  150% and 200%.
- Dark/light title bar follows `ThemeMode`. Optional Mica backdrop behind the
  rail on Windows 11 (decision 12.6).
- Close → tray (12.2); minimize → taskbar as usual.
- The taskbar thumbnail toolbar and progress (§3.6, §3.7).

### 4.6 Density, text and accessibility

- List tiles already use `VisualDensity(-1, -1)`. Keep the design tokens;
  pointer targets stay at least 32 px, touch targets 48.
- Tooltips: every icon button already has one; on desktop they show on hover
  after 500 ms and include the shortcut ("Next (Ctrl+→)").
- Narrator: Flutter's UIA bridge reads the same `Semantics` TalkBack uses;
  verify the now-playing bar, slider and context menus with Narrator.
- High contrast: respect `MediaQuery.highContrast`; artwork-led backdrops get
  a solid surface instead.

### 4.7 How the shell is gated

- `Feature.desktopShell` decides the frame. `Shell`, `DetailFrame` and
  `PlayerPage` pick `DesktopShell`/`PhoneShell` once at the top; pages
  themselves stay shared.
- Size class comes from width only inside the desktop shell. The phone shell
  keeps its existing 760 rail rule, so Android tablets are untouched.
- `screen_audit_test` gains desktop captures (1280×800, 1920×1080 and 500×800)
  with `Features.debugUse` turning `desktopShell` on. The Android captures run
  with the flag off and must not change.

## 5. Improvements beyond parity

Desktop-native extras, ranked. P1 ships with the phases; P2 is after v1.

| # | Improvement | Why | Phase |
| --- | --- | --- | --- |
| P1 | Mini-player window (always on top, ~360×120, art + transport + like) | Replaces the Start listening widget; the most-requested desktop music feature | D4 |
| P1 | In-app output device picker (libmpv `audio-device-list`) | Desktop users switch speakers/headsets often; per-device EQ presets follow | D3 |
| P1 | Volume control in-app | Android uses hardware volume; desktop needs it in the bar | DL |
| P1 | Taskbar thumbnail toolbar + download progress | Control without restoring the window | D3/D4 |
| P1 | Diagnostics: core log file (rotated, sanitized) and "Copy diagnostics" in Settings | The sidecar adds a failure mode users cannot see | D5 |
| P1 | Start with Windows (off by default), start minimized to tray | Expected of tray apps | D3 |
| P2 | Update check against GitHub releases (notify only, never auto-install) | No store; users need to learn about fixes | D6 |
| P2 | Track-change toast (off by default) | Useful when the window is hidden | D5 |
| P2 | Exclusive WASAPI output toggle (`audio-exclusive=yes`) | Audiophile request; bypasses the system mixer | D5 |
| P2 | Windows 11 Widgets Board provider | Closest to Android widgets; needs MSIX | D6, optional |
| P2 | GraalVM native core | ~50 ms start, less RAM | D6, optional |

Improvements found on the way that help **both** platforms go into the shared
code as normal changes with Android verification: client-health persistence
across launches (core), the stale-test cleanup (D0), and the shared
context-menu action list (§4.3), which also gives Android one source of truth
for its options sheets.

## 6. Feature-flag rollout

Every Windows piece gets a flag that starts at `preview` on Windows only
(on in debug/profile, off in release). A flag moves to `stable` only when its
phase's done list passes; that move is its own commit, and it updates
`test/platform_features_test.dart`. Release builds therefore only ever gain
finished features.

| Flag | New? | Phase | Windows today → target | Notes |
| --- | --- | --- | --- | --- |
| `providerSidecar` | exists | D1 | preview → stable | Stable once the packaged core ships (D1 packaging) |
| `loopbackStreams` | new | D2 | preview → stable | Turns on `supportsSabr` in the desktop core |
| `mpvEngine` | new | D2 | preview → stable | Selects `MpvAudioEngine` over `JustAudioEngine` |
| `equalizer` | exists | D2 | off → stable | Already stable on Android |
| `systemMediaControls` | new | D3 | preview → stable | SMTC + media keys |
| `trayPlayback` | new | D3 | preview → stable | Close to tray, tray menu, start with Windows |
| `windowState` | new | D3 | preview → stable | Remembered window, dark title bar |
| `backupFiles` | exists | D3 | off → stable | `file_selector` implementation |
| `desktopShell` | new | DL | preview → stable | §4: shell, bar, side panel, context menus, shortcuts, scrollbars |
| `downloads` | exists | D4 | off → stable | Core + `ffmpeg.exe` |
| `pooledPreview` | new | D4 | preview → stable | `MediaKitPreviewEngine` for Explore |
| `singleInstance` | new | D4 | preview → stable | Also enables the jump list |
| `miniPlayerWindow` | new | D4 | preview → stable | |
| `poToken` | new | D5 | preview → stable | WebView2 minter |

Each new flag is added to the table in `features.dart` with Windows only;
`platform_features_test` already asserts that no other platform gets a
Windows preview flag.

## 7. Repository layout

Where every Windows piece lives. Everything Dart is a `part` of
`lib/app/app.dart`.

```
lib/
  core/platform/features.dart              flags (only place that reads the platform)
  data/datasources/provider_transport.dart  ProviderTransport, CoreProcessTransport (built)
  data/datasources/windows_platform.dart    stillwave/windows channel client (D3)
  data/audio/mpv_audio_engine.dart          MpvAudioEngine (D2, from media_kit_audio_engine.dart)
  data/audio/af_chain.dart                  pure af-string builder (D2)
  data/audio/media_kit_preview_engine.dart  Explore pool (D4)
  presentation/desktop/desktop_shell.dart   DesktopShell, size classes (DL)
  presentation/desktop/now_playing_bar.dart (DL)
  presentation/desktop/player_side_panel.dart (DL)
  presentation/desktop/desktop_shortcuts.dart (DL)
  presentation/desktop/context_actions.dart shared action list for menus + sheets (DL)
native/
  core/src/main/kotlin/.../core/            StillwaveCore, CoreApi (built); sabr/, downloads/ (D2/D4)
  desktop/                                  stillwave-core app: Main, DesktopPlatform, loopback server
windows/
  runner/                                   main.cpp, flutter_window.cpp (template today)
  runner/stillwave/                         smtc.cpp, tray.cpp, audio_endpoints.cpp, single_instance.cpp,
                                            jump_list.cpp, taskbar.cpp, window_state.cpp, potoken_webview.cpp
  CMakeLists.txt                            installs core/ and ffmpeg.exe next to stillwave.exe
tool/
  build_windows.ps1                         one-shot: core → jlink → flutter build → package
  fetch_windows_deps.ps1                    pinned ffmpeg.exe download with SHA-256 check
installer/
  stillwave.iss                             Inno Setup script (D6)
.github/workflows/windows.yml               CI (D1 onward)
test/
  platform_features_test.dart, platform_guard_test.dart, provider_transport_test.dart (built)
  af_chain_test.dart, output_kind_test.dart, mpv_playlist_test.dart (D2/D3)
  desktop_shell_test.dart, desktop_shortcuts_test.dart (DL)
  fixtures/core/*.json                      parity fixtures recorded from Android (D1)
integration_test/windows_playback_test.dart (D2)
```

## 8. Build, packaging and CI

### 8.1 Developer loop

```powershell
start ms-settings:developers                              # once: Developer Mode (symlinks)
android\gradlew.bat -p native\desktop installDist          # build the core
flutter run -d windows                                     # debug: sidecar via native/desktop/build/install
flutter run -d windows --dart-define=STILLWAVE_DEMO=true   # offline UI work
flutter run -d windows --dart-define=STILLWAVE_FEATURES=-desktopShell   # compare with the phone frame
```

The core is found through `STILLWAVE_CORE`, then `<exe>\core\bin`, then the
`native/desktop/build/install` dev path (built).

### 8.2 Release build (`tool/build_windows.ps1`)

1. `gradlew -p native\desktop installDist`.
2. `jdeps --print-module-deps` over the core jars, then
   `jlink --add-modules <deps>,jdk.httpserver --strip-debug --no-man-pages
   --no-header-files --compress=zip-9` → `core\runtime`.
3. Build an AppCDS archive by running the core once with
   `-XX:ArchiveClassesAtExit`.
4. Generate `core\bin\stillwave-core.cmd` that launches `runtime\bin\javaw.exe`
   (the Dart locator learns to prefer it over the `.bat`).
5. `tool\fetch_windows_deps.ps1`: download the pinned audio-only `ffmpeg.exe`
   and check its SHA-256.
6. `flutter build windows --release`; CMake `install()` copies `core\` and
   `ffmpeg.exe` into `build\windows\x64\runner\Release\`.
7. Inno Setup compiles `installer\stillwave.iss` (D6), then signs it if a
   certificate is configured through environment variables only.

Build products stay out of git (`build/`, `native/**/build`, `core/runtime`).

### 8.3 CI (`.github/workflows/windows.yml`)

There is no CI today. Add one Windows job, plus Android checks so a Windows
change cannot break Android unnoticed:

| Job | Runs | When |
| --- | --- | --- |
| `dart` (ubuntu) | `flutter analyze`, `flutter test` in demo mode | every push/PR |
| `android` (ubuntu) | `gradlew :app:compileDebugKotlin` | every push/PR touching `android/` or `native/` |
| `core` (ubuntu) | `gradlew -p native/desktop build` + stdio smoke test (search against a recorded fixture, no network) | touching `native/` |
| `windows` (windows-latest) | core build, `flutter build windows`, package, upload artifact | touching `windows/`, `native/`, `tool/`, or nightly |

Live network tests stay opt-in (`STILLWAVE_LIVE=true`) and never run in CI.

## 9. Testing strategy

| Layer | What | Where |
| --- | --- | --- |
| Flag isolation | Shipped set per platform frozen; no platform reads outside `features.dart` | `platform_features_test`, `platform_guard_test` (built) |
| Transport | Fake core: framing, errors, timeouts, restart, protocol | `provider_transport_test` (built) |
| Parity fixtures | Android channel payloads recorded once from a device, replayed through the JSON transport; same `Song`/section output | `test/fixtures/core` (D1) |
| Pure engine logic | af-chain, normalization gain, output kind, gapless playlist state machine | unit tests (D2/D3) |
| Desktop UI | Shell per size class, bar rebuild scope, context menu = options sheet, shortcuts, focus order | widget tests with `Features.debugUse` (DL) |
| Screens | Desktop captures added; Android captures unchanged | `screen_audit_test` |
| Live | Sidecar search/Home/resolve against the real service | `provider_sidecar_live_test`, opt-in (built) |
| Integration | Play, gapless next, seek, EQ on/off, retry after 403 on `-d windows` | `integration_test/windows_playback_test.dart` (D2) |
| Manual | Ear checks for gapless/EQ, Narrator, DPI, sleep/resume, Bluetooth switch | checklist in each phase's done list |
| Android gate | `compileDebugKotlin` + device smoke test (search, Home, play, SABR, download) whenever `native/core` changes | every phase |

## 10. Phased plan

Each phase ends with Android still passing its checks. D1–D2 are the
"works the same" core; DL can run in parallel with D2 (it only needs D0);
D3–D4 complete parity; D5–D6 harden and ship. Sizes are rough
engineer-days.

```
D0 ──► D1 ──► D2 ──► D3 ──► D4 ──► D5 ──► D6
  └──────► DL (desktop layout) ──┘ (needs D3 window channel only for volume/device names)
```

### D0. Baseline (1–2 days) — partly done
- [x] Feature flags and guard tests; analyzer clean.
- [ ] Developer Mode on; `flutter build windows` and `flutter run -d windows`
  in demo mode.
- [ ] Decide on the 41 stale tests (12.7): update them to the current UI or
  delete them, so the suite is green and new regressions show up.
- [ ] Record the Windows baseline screens with today's layout.

### D1. Shared core + sidecar (3–5 days left) — mostly built
- [x] `StillwaveCore` in `native/core`; Android adapter; desktop sidecar;
  Dart transport; live test.
- [ ] **Android device check** of the refactor (search, Home, play, SABR,
  downloads).
- [ ] Packaging: `tool/build_windows.ps1` steps 1–6, the `javaw` launcher,
  CMake install of `core/`, Job Object in the runner, warm start during the
  splash.
- [ ] Parity fixtures: record payloads on Android, replay on the transport.
- [ ] CI jobs `dart`, `android`, `core`.
- Done when Home, chips, moods, search tabs with paging, suggestions,
  album/artist/playlist pages, related and radio match Android for the same
  account-less session in a **release** build. Then `providerSidecar` →
  stable on Windows.

### D2. Playback parity (8–12 days)
- [ ] `af_chain.dart` + tests; `MpvAudioEngine` with Positioned, Gapless,
  Equalizer (incl. normalization, mono), Transition; fallback and failure
  reporting (flag `mpvEngine`).
- [ ] Loopback server + `SabrInputStream` in the core; `supportsSabr` on
  desktop (flag `loopbackStreams`; `ready` gains `port`/`secret`; protocol 2).
- [ ] Stop the `youtube_explode_dart` fallback on Windows when the core is
  present; keep it where no core exists.
- [ ] Volume on the engine contract (needed by the bar; Android maps it to
  player volume, UI stays phone-free).
- [ ] `integration_test/windows_playback_test.dart`.
- Done when queue, gapless next, repeat/shuffle, seek, retry on 403, EQ
  presets and normalization behave like on the device, by ear and in the
  integration test.

### DL. Desktop layout and input (6–9 days, parallel to D2)
- [ ] `desktopShell` flag; `DesktopShell` with size classes (§4.1–4.2).
- [ ] `NowPlayingBar` with scoped rebuilds; `PlayerSidePanel` (Queue, Lyrics,
  Related) with persisted state; full player two-column + Esc + fade.
- [ ] Shared `context_actions.dart`; right-click menus; hover play/more;
  double-click play; mouse back/forward; desktop scrollbars; shelf arrows;
  Explore wheel stepping.
- [ ] `DesktopShortcuts` (§4.4) + help sheet; tooltips with shortcuts.
- [ ] Desktop captures in `screen_audit_test`; Android captures unchanged.
- [ ] Design review against DESIGN_SYSTEM.md; add a "Desktop" section there.
- Done when every phone action is reachable by mouse and keyboard, focus
  order is sane, and the captures pass at 500, 1280 and 1920 widths.

### D3. System integration (5–7 days)
- [ ] Runner restructure: `windows/runner/stillwave/*`, channel
  `stillwave/windows`, Dart client `windows_platform.dart`.
- [ ] SMTC + media keys + RemoteTransport (`systemMediaControls`).
- [ ] Output device detection + in-app picker + per-device EQ presets
  (OutputAware).
- [ ] Tray, close to tray, start with Windows (`trayPlayback`).
- [ ] Window state, dark title bar, min size, thumbnail toolbar
  (`windowState`).
- [ ] `file_selector` backup (`backupFiles`).

### D4. Downloads, Explore, shortcuts (6–9 days)
- [ ] Downloads in the core + `ffmpeg.exe` + taskbar progress (`downloads`);
  intro and What's new copy follow the flag automatically.
- [ ] `MediaKitPreviewEngine`: pool of 3 parked players with fade in/out
  (`pooledPreview`). Measure swipe-to-sound latency against Android.
- [ ] Single instance + jump list (`singleInstance`); command forwarding into
  the shared `WidgetCommand` handling.
- [ ] Mini-player window (`miniPlayerWindow`). "Widgets" settings page
  becomes "Taskbar & tray" on Windows.

### D5. Hardening (4–6 days)
- [ ] WebView2 PoToken minter (`poToken`); client-health persistence across
  launches (shared core, helps Android too).
- [ ] Core crash/restart soak; memory and startup measurements (target:
  playable within 2 s of a cold launch; core under 200 MB RSS).
- [ ] Offline, slow network, sleep/resume, Bluetooth connect/disconnect.
- [ ] Diagnostics log + "Copy diagnostics"; optional toast and exclusive
  output (P2).

### D6. Packaging and release (3–5 days)
- [ ] Version and icon in `Runner.rc` from the brand icon; app name
  "Stillwave".
- [ ] Inno Setup per-user installer, uninstaller removes
  `%LOCALAPPDATA%\Stillwave\core` on request only.
- [ ] Authenticode signing (secrets outside the repo, as RELEASE.md
  requires).
- [ ] GPL/LGPL notices: InnerTubeX, ffmpeg, libmpv; source offer.
- [ ] Update check (P2), `windows` CI job publishes the installer artifact.
- [ ] RELEASE.md Windows section. All Windows flags at stable.
- Optional: GraalVM native core, Widgets Board provider (MSIX), arm64.

Rough installed size: Flutter ~25 MB + libmpv ~30 MB + jlink runtime ~40 MB +
core jars ~15 MB + ffmpeg ~15 MB ≈ 125 MB (≈60 MB compressed installer), to
confirm in D6.

## 11. Risks

| Risk | Impact | Mitigation |
| --- | --- | --- |
| YouTube changes break a client | Playback fails on both platforms | One shared core: one fix ships to both. Client health + fallback clients; PoToken in D5 |
| JVM start or RAM looks heavy | Slow first Home, users notice the process | Warm start behind splash, AppCDS, `-Xmx256m`; GraalVM native as the escape hatch |
| libmpv gapless/EQ differs by ear from Media3 | "Not the same" feel | Ear checks per phase; `af` chain is unit-tested; normalization uses the same gain formula |
| Antivirus flags an unsigned exe that spawns `javaw` and `ffmpeg` | Install friction | Authenticode signing (12.4); processes live next to the exe, no temp-dir execution |
| Desktop UI changes leak into Android | Android regressions | `desktopShell` flag, guard tests, unchanged Android captures, Android CI job |
| Shared core change breaks Android | Shipping product broken | Android compile in CI + device smoke test on any `native/core` change |
| Flutter plugin gaps on Windows | Blocked features | System pieces are in-repo C++ in the runner, not third-party plugins |
| Licensing (GPL core, LGPL ffmpeg/libmpv) | Distribution problems | Notices and source offer in D6; ffmpeg as a separate process |

## 12. Decisions to make (none block D1–D2 or DL)

1. Installer format: Inno Setup (simple, no identity; recommended for v1) or
   MSIX (identity; required for a Windows 11 Widgets Board provider).
2. Close button default: hide to tray and keep playing (recommended, matches
   Android's background playback) or quit.
3. Whether the Windows 11 Widgets Board provider is in scope at all.
4. A code-signing certificate (cost) and where its secrets live.
5. Title bar: native with dark mode (recommended for v1) or a custom
   Flutter-drawn title bar (more polish, more work, snap-layout care).
6. Mica backdrop on Windows 11: yes as an Appearance option, or no.
7. The 41 stale tests: update to the current UI (recommended) or delete.
8. Minimum OS: Windows 10 1809+ x64 (recommended; SMTC interop and WebView2
   are available) and whether arm64 is a v1 target.

## 13. Guardrails

- One provider implementation. Never fork bridge logic into Dart or a second
  Kotlin copy. Behaviour changes go into `native/core` and ship to both
  platforms. `native/core` never imports `android.*` or `io.flutter.*`.
- Keep the method names and map shapes of `stillwave/metrolist`,
  `stillwave/downloads` and the engine contracts. Windows adds transports,
  not new contracts. Sidecar message shape changes bump `protocol`.
- Every Windows difference is a `Feature` flag starting at `preview` on
  Windows only. No platform reads outside `features.dart`.
- The desktop shell frames shared pages; it never duplicates a page, view
  model or widget. Android captures must not change.
- Do not forward position ticks to SMTC, the tray or the taskbar. Update
  them only on state changes, the same rule as for widgets.
- The loopback server binds to `127.0.0.1` only, requires the per-launch
  secret, and never logs URLs, cookies or tokens (`sanitizeError`).
- Platform folders stay out of `flutter analyze`. Put testable logic (af
  builder, device-kind mapping, playlist state) on the Dart side.
- Build products, the jlink runtime, `ffmpeg.exe` and signing material never
  go into git.
