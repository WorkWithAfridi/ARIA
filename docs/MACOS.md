# macOS: audit, architecture and plan for desktop parity

Goal: ARIA on macOS as the same product as Windows and Android. It uses
the same catalog, stream resolution, queue, gapless playback, EQ, downloads,
Explore previews and desktop UI, with native macOS window behaviour and
system media controls. This is a platform expansion. It reuses the Windows
desktop path (JVM sidecar, libmpv engine, desktop shell) wherever that path
is not Windows-specific, and every macOS difference sits behind a feature
flag (`docs/PLATFORM_FEATURES.md`).

Read with [WINDOWS.md](WINDOWS.md) (the reference desktop implementation),
[PLATFORM_FEATURES.md](PLATFORM_FEATURES.md), [STREAMING.md](STREAMING.md),
[DESKTOP_UI.md](DESKTOP_UI.md), [DESKTOP_COMPACT.md](DESKTOP_COMPACT.md),
[AUDIO.md](AUDIO.md) and [RELEASE.md](RELEASE.md).

Contents: Status · 1 Audit · 2 Parity matrix · 3 Architecture decisions ·
4 Dependencies and packaging · 5 Risks · 6 Roadmap · 7 Verification log ·
8 Developer setup

Status words used below: **Implemented** (code exists), **Build verified**
(compiles), **Runtime verified** (seen running), **Device verified** (on the
target Mac), **Release verified** (from the packaged app), **Blocked**.

## Status (as built)

The status table is updated per phase. Where it differs from the plan below,
the table wins.

| Phase | State |
| --- | --- |
| M0 Audit and baseline | Done (section 1, section 7) |
| M1 Docs and agent infrastructure | Done: this document, agent profiles, `.claude/skills/` |
| M2 Platform foundation | Done, runtime verified: name `ARIA`, macOS 12 minimum, no sandbox, transparent title bar, frame autosave, hide on close and Dock reopen, Dock menu |
| M3 Shared desktop host | Done: `aria/desktop` + `DesktopPlatform`, Swift `AriaHost`, `DesktopPaths`, bundle-aware sidecar locator. Windows C++ build not re-run (no Windows machine here) |
| M4 Catalog sidecar | Done, runtime verified in the app (`providerSidecar` preview) |
| M5 Audio engine | Done, runtime verified: vertical slice passes (`integration_test/macos_playback_test.dart`) |
| M6 PoTokens | Done, runtime verified: two mints in the app, SABR streams 206 (log 7) |
| M7 Desktop UI | Implemented, build verified, Flutter captures checked: desktop flags at preview, title band (D7), ⌘ shortcuts and menu bar (D6). Menu clicks and full-screen switching not yet checked by hand |
| M8 Features | Ported and released (2026-12-26) on the `develop` branch, not yet checked on a Mac: downloads (`downloads`, `desktopDownloads`, `originalDownloads`; ffmpeg from `Contents/Resources/ffmpeg` or Homebrew, Finder reveal through the host), backup panels (`desktopBackup`), `parametricEq`, `headphoneCorrection`, `audioQuality`, local folders (`localLibrary`, `localFolders`) |
| M9–M11 | Not started |
| Notch player | Released (2026-12-27): [MACOS_NOTCH.md](MACOS_NOTCH.md) (NI0–NI4; `notchPlayer` stable). VoiceOver and idle CPU not yet checked |
| M12 Packaging | In progress: `tool/build_macos.sh` bundles a jlink runtime and the sidecar jars in `Contents/Resources/core`, signs inside-out, builds the DMG/ZIP and notarizes when credentials exist. A packaged app run from outside the repository used its bundled runtime, searched and streamed (log 13). Still open: a check on a Mac with no Java, a Developer ID signed and notarized run |
| M13 CI and updates | In progress: `macos.yml` (checks and the packaged DMG on every PR and `main` push) and a `macos` job in `release.yml`, so every release ships `ARIA-<version>-macos-arm64.dmg` and `.zip`. Ad-hoc signed until the Developer ID secrets exist; no in-app updater |

Flags on macOS (all `stable` since 2026-12-23, promoted on request ahead of
M12, so release builds have them too): `providerSidecar`, `webmAudio`,
`mpvEngine`, `pooledPreview`, `systemMediaControls`, `trayPlayback`,
`windowChrome`, the desktop UI flags and `nativeTitleBar`,
`commandKeyShortcuts`. `notchPlayer` followed on 2026-12-27 (log 17). A plain `flutter build macos --release` still finds
the sidecar only as a development build does (Gradle output in the
repository and a system Java); `tool/build_macos.sh` is what bundles the
runtime and jars into `Contents/Resources/core` for a portable app.

The README label stays "🍳 Cooking" until macOS passes the M12 release
checklist.

## 1. Audit (December 2026, Mac mini M4, macOS 27.2, Xcode 27.3, Flutter 3.50.2)

### 1.1 Baseline before any macOS change

- `flutter analyze`: no issues.
- `flutter test`: **450 passed, 3 skipped, 41 failed**. The 41 failures
  predate this work. They are layout and widget tests in `accessibility`,
  `collection_design`, `cubit_motion`, `equalizer`, `home_browse`,
  `home_personalization`, `library`, `mini_player_gestures`, `playback_dock`,
  `quick_picks`, `remote_artwork`, `screen_audit` (setUpAll), `state` and
  `widget`. WINDOWS.md counted 39; the list is kept in section 7 so a macOS
  change is never blamed for one of them, and none is hidden.
- `./android/gradlew -p native/desktop installDist test` on macOS: **passes**.
  The sidecar build has nothing Windows-specific.
- `flutter build macos --debug` on the untouched runner: **failed** only
  because the local CocoaPods install was broken. After `brew install
  cocoapods` it builds and launches, as a phone-layout app with no catalog
  (no flag is on for macOS).

### 1.2 What runs where today

**Shared Dart, already portable** (needs only verification on macOS):
`MusicSession`, every view model, `home_feed`, `listening_profile`,
`library_feed`, `search_feed`, `explore_engine`, `explore_sources`,
`StreamingPlaybackController`, `AutoplayViewModel`, persistence
(`shared_preferences`, the `aria` blob), `CatalogPlatform`,
`CoreProcessTransport` and its JSON-lines protocol, `MpvAudioEngine`,
`MediaKitPreviewEngine`, `AfChain`, `DesktopDownloads`, the desktop shell
(`lib/presentation/desktop/`), `DesktopTokens`, `DesktopController`,
`ReleaseFeed` and the signature check.

**Shared Kotlin, already portable:** `native/core` (`AriaCore`, SABR,
DSP) and `native/desktop` (sidecar `Main.kt`, `DesktopPlatform`,
`StreamServer`, `DesktopTokenProvider`, `DesktopBotGuard`, `DesktopBrowser`).
`DesktopBrowser` only relays `load`/`eval`/`close` to the UI process, so
nothing in the sidecar knows about WebView2.

**Windows-only, needs a macOS counterpart:**

| Piece | Windows | macOS counterpart |
| --- | --- | --- |
| Host channel (`media`, `tray`, `toggleFullscreen`, `dark`, `jumpList`, `pickFile`, `potoken`, `quit`, `launch`) | `windows/runner/aria_host.cpp` | Swift in `macos/Runner/` implementing the same channel |
| Hidden browser for BotGuard | WebView2 (`webview_host.cpp`) | `WKWebView` (offscreen), same JSON events |
| Media flyout and keys | SMTC | `MPNowPlayingInfoCenter` + `MPRemoteCommandCenter` |
| Tray and close-to-tray | Notification area | Dock menu, then optionally a menu bar extra |
| Jump list | Taskbar | Dock menu items |
| Window placement, dark title bar | Win32 + INI | `NSWindow` frame autosave, system title bar |
| File dialogs | `IFileDialog` | `NSSavePanel` / `NSOpenPanel` |
| Reveal a file | `explorer.exe /select` | `NSWorkspace.activateFileViewerSelecting` |
| Single instance, launch args | Mutex + `WM_COPYDATA` | Free on macOS (LaunchServices); Dock menu sends commands in-process |
| Sidecar locator | `core\runtime\bin\javaw.exe` | `Contents/Resources/core/runtime/bin/java` |
| ffmpeg locator | `ffmpeg.exe` beside the app | `Contents/Resources/ffmpeg/ffmpeg` |
| App data | `%LOCALAPPDATA%\ARIA` | `~/Library/Application Support/ARIA` |
| libmpv filter probe | `libmpv-2.dll` beside the exe | `Contents/Frameworks/Avfilter.framework` |
| Installer and updates | Inno Setup, `installerUpdates` | DMG/ZIP; updater is later (M13) |

**Android-only (not part of macOS parity):** Media3 service, home screen
widgets, `PackageInstaller` updates, notification permission, the Android
`DynamicsProcessing`/ARIA DSP in the Media3 sink, the spectrum analyzer.

### 1.3 Findings that shape the design

1. **The sidecar runs on macOS unchanged.** Run by hand from the Gradle
   output: `ready` in 0.5 s, a real search (20 results) in 1.1 s, `resolve`
   in 0.3 s (VISIONOS client, Opus 147 kbps, no PoToken), served through the
   loopback `StreamServer` at `http://127.0.0.1:<port>/s/<id>`.
2. **libmpv for macOS exists as a maintained, pinned package.**
   `media_kit_libs_macos_audio` 1.1.4 vendors libmpv-darwin-build v0.6.0
   (SHA-256 checked by its Makefile) as **universal arm64 + x86_64**
   xcframeworks, macOS 11 minimum. It decodes Opus, AAC (AudioToolbox and
   `aac_fixed`), FLAC, ALAC, Vorbis and MP3, demuxes WebM/Matroska and MP4,
   and has HTTPS.
3. **Its FFmpeg has the same filters as the stock Windows build**: only
   `equalizer` (plus `aresample`). No `volume`, `pan`, `aformat`, shelves,
   `alimiter`, `crossfeed` or `stereotools`. So `AfChain`'s fitted 31-band
   fallback applies on macOS exactly as on Windows; the filter probe must read
   `Avfilter.framework` (the filters live there, not in the Mpv binary).
4. **The PoToken page needs no network.** `DesktopBotGuard` fetches the
   challenge and interpreter in the JVM; the page only runs script under a
   `youtube.com` origin and calls `window.PoTokenBridge.<name>(…)`. That maps
   onto `WKWebView.loadHTMLString(_:baseURL:)` plus a script message handler
   and a blocking content rule list. Tokens are a fallback anyway: the
   extractor tries VISIONOS first, which needs none.
5. **Desktop Dart code has a handful of Windows assumptions**, all small:
   the channel name `aria/windows`, the sidecar and ffmpeg locators,
   `%LOCALAPPDATA%`/`%USERPROFILE%`, `explorer.exe`, the libmpv probe path.
6. **Screen capture of the real window is not available** to the coding
   agent on this Mac (no Screen Recording permission). Flutter-rendered
   captures from an integration test work; the native title bar and traffic
   lights need a human look or that permission.

## 2. Feature parity matrix

Class: **P** already portable · **C** configuration · **A** minor adaptation
· **N** native implementation · **I** needs investigation · **X**
unsupported. Risk: L/M/H.

| Feature | Android | Windows | macOS current | macOS target | Class | Required work | Dependencies | Risk |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Catalog: search, home, charts, moods, related, collections | Native bridge | Sidecar | None | Sidecar | A | Locator, data dir, flag | Bundled JRE | L |
| Stream resolution, SABR, loopback ranges | Native | Sidecar | None | Sidecar | P | Verify through app | Sidecar | L |
| PoTokens (BotGuard) | WebView | WebView2 | None | WKWebView | N | Swift host + PoC | WebKit | M |
| Playback engine | Media3 | libmpv | just_audio (AVPlayer) | libmpv | C | Add libs package, flag | media_kit libs | L |
| Gapless, pre-resolve | Yes | Yes | No | Yes | P | Verify | libmpv | L |
| Queue, shuffle, repeat, history, autoplay | Shared | Shared | Shared | Shared | P | Verify | — | L |
| Resume position, session restore | Shared | Shared | Shared | Shared | P | Verify | — | L |
| Output device list and switching | Native | libmpv | None | libmpv (coreaudio) | A | Verify device names | libmpv | M |
| 10/15/31-band and parametric EQ | DSP | AfChain (31 peaks) | None | AfChain (31 peaks) | A | Probe path, flags | libmpv filters | M |
| AutoEQ headphone correction | Yes | Yes | No | Yes | P | Flag, verify | Network | L |
| Limiter, crossfeed, width, balance | DSP | Not in stock libmpv | No | Not in stock libmpv | X | Custom libmpv (AUDIO.md A3/H7) | Build infra | H |
| Spectrum analyzer | Yes | No | No | No | X | Out of parity | — | — |
| Audio quality (Auto/High/Saver), Opus first | Yes | Yes | No | Yes | C | Flag; metered state unknown on macOS → High | — | L |
| Explore preview player | Native pool | libmpv pool | libmpv pool (preview) | libmpv pool | C | Done, runtime verified (log 10) | libmpv | L |
| Downloads (Original, MP3 320k) | FFmpegKit | Dart + ffmpeg.exe | None | Dart + ffmpeg | A | ffmpeg locator, Music path, reveal | ffmpeg (LGPL) | M |
| Offline playback | Yes | Yes | No | Yes | P | Verify | — | L |
| Backup to and restore from file | SAF | Native dialogs | Clipboard only | Native panels | N | `pickFile` in Swift | AppKit | L |
| Desktop shell (rail, bar, side panel) | — | Yes | No | Yes | C | Flags, title bar inset | — | M |
| Compact scale, menus, input, layouts, desktop player/Explore | — | Yes | No | Yes | C | Flags, ⌘ shortcuts | — | M |
| Keyboard shortcuts | — | Ctrl-based | No | ⌘-based | A | Map Ctrl→⌘ via a flag | — | M |
| Native window: traffic lights, full screen, drag | — | Win32 | Default | NSWindow | N | Transparent title bar, inset, drag region | AppKit | M |
| Application menu | — | — | Default template | ARIA menus | N | NSMenu items → channel | AppKit | L |
| System media controls | Media3 | SMTC | None | Now Playing + remote commands | N | Swift `MediaPlayer` | MediaPlayer.framework | M |
| Media keys | Media3 | SMTC | None | Remote commands | N | Same as above | — | M |
| Close-to-tray / background playback | Service | Tray | Quits | Window close keeps playing; Dock reopens | N | `applicationShouldTerminateAfterLastWindowClosed` false | — | L |
| Jump list equivalents | Shortcuts | Jump list | None | Dock menu | N | `applicationDockMenu` | — | L |
| Home screen widgets | Yes | — | — | Later (WidgetKit) | X | Out of parity | — | — |
| In-app updates | PackageInstaller | Inno silent | None | Notify, then DMG swap | I | M13 | Signing | H |
| Persistence | prefs | prefs | prefs (NSUserDefaults) | prefs | P | Verify | — | L |
| Universal (Intel) build | — | — | arm64 debug | arm64 first, universal later | I | Universal JRE + ffmpeg | Build | M |
| Signing, notarization | Keystore | Optional | None | Developer ID + notarytool | I | Credentials | Apple account | H (credentials) |

## 3. Architecture decisions

### D1. Catalog and streams: the existing JVM sidecar

Run `native/desktop` on macOS exactly as on Windows: the Flutter process
starts it, speaks JSON lines over stdio, and plays the loopback URLs it
returns. One catalog implementation (the Kotlin core) for all three
platforms. Rejected: a Kotlin/Native or GraalVM native-image build (InnerTubeX
and OkHttp/Ktor reflection make native-image costly; the JVM start is 0.5 s)
and a Swift reimplementation (a third catalog).

Changes: the locator learns the app-bundle layout and a macOS data directory;
`Feature.providerSidecar` gets a macOS row. No protocol change.

### D2. PoTokens: offscreen WKWebView behind the same relay

The Swift host owns one `WKWebView` that is never shown. `load` builds a
fresh web view with a non-persistent data store, a content rule list that
blocks every URL, a user script defining `window.PoTokenBridge` as a Proxy
that posts `{name, args}` to `webkit.messageHandlers`, and loads the HTML
with base URL `https://www.youtube.com/__aria/potoken.html`. It reports
`ready` (with `navigator.userAgent`), `message`, `error` and `dead`
(`webViewWebContentProcessDidTerminate`) with the same JSON as the Windows
runner, so `DesktopBrowser` and `DesktopBotGuard` are unchanged. Validated by
the sidecar's `diagnostics.potoken` call before it is relied on.

### D3. Playback: `MpvAudioEngine` with `media_kit_libs_macos_audio`

Same engine class as Windows. It meets the whole `AudioEngine` contract set
already (positioned start, gapless through `playlist.index`, AfChain EQ,
remote transport, transitions, output awareness, device choice, volume),
plays the loopback SABR and HTTP streams, and comes as a pinned universal
framework. Rejected for now:

- **AVFoundation/AVAudioEngine:** no WebM/Opus in `AVPlayer` (the main YouTube
  format), so it would need its own demux path; it would be a third engine
  and a second set of gapless and EQ semantics.
- **just_audio on macOS (AVPlayer):** the current fallback. AAC only, no
  gapless contract, no EQ. Kept as the fallback when `mpvEngine` is off.

### D4. One desktop host protocol: `aria/desktop`

The Windows runner's channel was renamed from `aria/windows` to
`aria/desktop` (one string in `aria_host.cpp`), and the Dart client
from `WindowsPlatform` to `DesktopPlatform` (`desktop_platform.dart`). No
alias is kept: nothing outside the repo uses them. The macOS runner implements the same
methods in Swift. Methods a host does not have answer "not implemented" and
the Dart side already swallows that.

### D5. Distribution outside the Mac App Store; no App Sandbox

ARIA is distributed from GitHub Releases. It runs a bundled JVM child
process, a loopback HTTP server, ffmpeg and writes to `~/Music/ARIA` (or the
folder chosen in Settings → Download folder, `Feature.downloadFolder`).
The App Sandbox would require helper-tool entitlement inheritance for both
child binaries and security-scoped bookmarks for the Music folder, and the
Mac App Store would not accept the product anyway. So the release build uses
**Developer ID + hardened runtime + notarization**, without the sandbox.
Hardened runtime entitlements: `cs.allow-jit` (JVM), `cs.allow-unsigned-executable-memory`
(JVM), `cs.disable-library-validation` (libmpv frameworks signed by a third
party until re-signed), network client and server. Without Apple
credentials the build is ad-hoc signed (arm64 needs at least that) and the
README explains the Gatekeeper prompt.

### D6. Shortcuts follow the platform modifier

Desktop shortcuts use Ctrl on Windows and ⌘ on macOS through one
`Feature.commandKeyShortcuts` (macOS) read in `desktop_shortcuts.dart`, not a
platform check. The macOS keys:

- ⌘ replaces Ctrl everywhere (`primaryShortcut`, `shortcutLabel`,
  `primaryModifierPressed` in `desktop_shortcuts.dart`). ⌘-click picks rows,
  because Ctrl+click is a right click on macOS.
- The queue moves from Ctrl+Q to ⌥⌘U (as in Music), Back is ⌘[, and full
  screen is ⌃⌘F from the View menu. Flutter never binds ⌘Q, ⌘H, ⌘M, ⌘W or
  ⌘,, so they reach the menu bar.
- `AriaMenu.swift` builds the menu bar: the app menu (About, Settings…,
  Services, Hide, Quit), Edit, View (Refresh Home, Enter Full Screen),
  Controls, Go, Window and Help (Keyboard Shortcuts). A ⌘ key reaches Flutter
  first, so the app's items only show their keys; a click sends the action
  name over `menu` to the same actions as the keys.

### D7. The title bar stays clear: `Feature.nativeTitleBar`

The window keeps the system title bar transparent over full-size content, so
the traffic lights sit on the app. Instead of moving controls around per
screen, `MacTitleBand` in `_desktopFrame` starts every route, dialog and
overlay 28 px down and paints that band with the surface colour (rail colour
above the rail in the wide shell). Nothing interactive can sit where the
title bar takes clicks for dragging and zooming. In full screen the title bar
is hidden, the runner sends `fullscreen`, and the band goes away. No custom
window buttons are drawn.

## 4. Native dependencies and packaging

| Dependency | Source | Arch | Licence | Bundled at |
| --- | --- | --- | --- | --- |
| libmpv + FFmpeg (audio) | `media_kit_libs_macos_audio` 1.1.4 → libmpv-darwin-build v0.6.0 | universal | LGPL-2.1+/GPL (mpv), LGPL (FFmpeg) | `Contents/Frameworks/*.framework` |
| JVM runtime | `jlink` from Temurin 21 (with jmods) | per arch | GPL-2.0 + Classpath Exception | `Contents/Resources/core/runtime` |
| Sidecar jars (InnerTubeX, OkHttp, Ktor, kotlinx) | Gradle `installDist` | JVM | GPL-3.0 (InnerTubeX), Apache-2.0 | `Contents/Resources/core/lib` |
| ffmpeg CLI (downloads) | LGPL static build (optional) | per arch | LGPL-2.1+ | `Contents/Resources/ffmpeg/ffmpeg` |

- Users never install Java, Homebrew, mpv or ffmpeg. Without ffmpeg,
  downloads keep the original stream (m4a/webm), as on Windows.
- A universal app needs a universal JRE: jlink arm64 and x86_64 runtimes
  separately and ship both under `runtime-arm64`/`runtime-x86_64`, or ship
  per-arch DMGs. Decided in M12; arm64 DMG first.
- Every bundled Mach-O is re-signed inside-out with the app's identity and
  the hardened runtime before notarization (`tool/build_macos.sh`).
- Notices: `THIRD_PARTY_NOTICES.md` gains the libmpv/FFmpeg and Temurin
  entries; the DMG carries the GPL source offer (the GitHub tag).

## 5. Risk register

| # | Risk | Likelihood | Impact | Mitigation |
| --- | --- | --- | --- | --- |
| R1 | BotGuard behaves differently in WebKit than in Chromium | M | M | Tokens are a fallback; PoC with `diagnostics.potoken`; VISIONOS path needs none |
| R2 | Hardened runtime blocks the JVM child or libmpv | M | H | Entitlements in D5; verify on a notarized build; jlink runtime signed with the same identity |
| R3 | No Apple Developer credentials | H | M | Ad-hoc signed DMG path documented; notarization job dormant until secrets exist |
| R4 | Universal JRE doubles the bundle | M | L | Per-arch DMGs first |
| R5 | Only `equalizer` in libmpv's FFmpeg | Known | M | 31-band fit (as Windows); custom build is AUDIO.md A3/H7 |
| R6 | Windows regression from the shared host rename | L | H | Single string change in C++; Windows CI job; owed manual run noted in section 7 |
| R7 | Screen capture unavailable to the agent | Known | L | In-app Flutter captures; human check of native chrome |
| R8 | Orphaned sidecar after a crash | L | M | Sidecar exits when stdin closes (already true); verified in M4 |
| R9 | Ctrl vs ⌘ shortcut drift between platforms | M | L | One flag, tests for both maps |

## 6. Roadmap

| Phase | Scope | Exit check |
| --- | --- | --- |
| M2 Foundation | Runner config: name, minimum macOS 12, entitlements, transparent title bar with traffic lights, window frame autosave, keep running when the window closes, Dock reopen | Debug app launches the desktop shell |
| M3 Shared host | `aria/desktop`, `DesktopPlatform`, Swift host skeleton, app data directory helper | Unit tests green, Windows code path unchanged |
| M4 Catalog | Sidecar locator and data dir, `providerSidecar` preview on macOS | Real search in the app |
| M5 Engine | `media_kit_libs_macos_audio`, `mpvEngine` preview, probe path | Vertical slice: search → resolve → play → pause → seek → next (integration test) |
| M6 Tokens | WKWebView host, `diagnostics.potoken` | Token minted on device |
| M7 Desktop UI | Desktop flags preview, title bar inset, ⌘ shortcuts, app menu | Flutter captures at 1440×900 and 1000×800 |
| M8 Features | Explore pool, downloads (ffmpeg, reveal), backup panels, audio quality, parametric EQ, AutoEQ | Integration tests per feature |
| M9 System | Now Playing, remote commands, Dock menu, lifecycle | Media keys and Control Center by hand |
| M10 Persistence | Paths, migration-free reuse of the blob, backup format round trip | Tests |
| M11 Performance | Startup, first sound, memory, idle CPU, sidecar overhead | Numbers in section 7 |
| M12 Packaging | jlink runtime, re-sign, DMG/ZIP, notarization path, notices | Packaged app plays with no developer tools installed |
| M13 CI and updates | `macos.yml`, release job behind a preview channel, update notice | Green CI; preview release artifacts |

Flags were meant to move from `preview` to `stable` only after their phase's
exit check passed. On 2026-12-23 all macOS flags were promoted to `stable`
at the owner's request, before M8–M13. Releases publish macOS packages since
2026-12-23, also at the owner's request (log 13); the README label still waits
for the M12 checklist.

## 7. Verification log

Newest last. Each entry: what, how, result, status level.

1. **Baseline** (2026-12-23): analyze clean; tests +450 ~3 −41 (list
   below); sidecar `installDist test` green on macOS; untouched macOS runner
   builds after a CocoaPods fix. *Build verified.*
2. **Sidecar on macOS** (2026-12-23): `aria-core` from Gradle answers
   `search` and `resolve` against YouTube Music; loopback URL returned.
   *Runtime verified* (outside the app).
3. **libmpv package** (2026-12-23): frameworks universal arm64+x86_64, minos
   11.0; filters `equalizer`, `aresample` only; decoders listed in 1.3.
   *Build verified.*

4. **Shared host rename** (2026-12-23): `flutter analyze` clean; unit
   tests +455 ~3 −42, the same 41 baseline failures plus
   `platform_features_test` "Windows ships its desktop features and no other
   platform gets them", which was updated on purpose (macOS may hold desktop
   features at preview; a new test pins the macOS preview set and an empty
   macOS release set). Windows runner: one string literal changed
   (`aria/windows` → `aria/desktop`); **not compiled here**, owed a
   Windows CI run and `windows_playback_test`. *Build verified (Dart).*
5. **Swift runner** (2026-12-23): `flutter build macos --debug` builds with
   `AriaHost`, `NowPlayingController`, `PoTokenWebView`. *Build verified.*
6. **Vertical slice** (2026-12-23, Mac mini M4):
   `flutter test integration_test/macos_playback_test.dart -d macos` passes
   three runs in a row. Real search through the sidecar from the app (20
   songs, 1.6–2.3 s including sidecar start), first sound 1.5–3.1 s after
   `playCollection`, pause holds position, resume, seek to 45 s then playback
   continues from there, manual next 1.4–4.5 s, and a gapless roll-over: the
   controller pre-resolves the next song about 8 s in and libmpv moves onto
   it by itself (one engine `autoTransitions` event, no re-resolve). The
   sidecar is gone a few seconds after the app exits (`pgrep`). Note: libmpv
   reports buffering for a moment at the boundary, so `busy` flickers there
   (same engine on Windows). *Runtime verified, device verified (Mac mini).*
7. **PoTokens** (2026-12-23, Mac mini M4):
   `flutter test integration_test/windows_potoken_test.dart -d macos` passes.
   First mint through the offscreen WKWebView 2.3 s (player token 708 chars,
   stream token 120), second 1.2 s. `sabrFirst` resolves to VISIONOS SABR
   and the loopback answers 206 with 300001 bytes; `WEB_REMIX`,
   `WEB_REMIX_SABR` and `WEB` SABR also answer 206. `WEB_CREATOR` fails with
   `metrolist_request_failed` (the test allows it; same on Windows).
   *Runtime verified, device verified.*
8. **Desktop UI** (2026-12-23): desktop flags, `nativeTitleBar` and
   `commandKeyShortcuts` at macOS preview. `flutter build macos --debug`
   builds with `AriaMenu.swift`. Unit tests +460 ~3 −41, the same 41
   baseline failures; new tests check ⌘S, that ⌘Q is left unhandled for the
   menu bar, ⌥⌘U for the queue, and the macOS labels. Flutter layer captures
   (`integration_test/macos_ui_capture_test.dart`, 1440×900, 1000×760,
   640×800) show the band clear of content and ⌘ labels. Screen Recording
   is not granted to the agent, so the real window (traffic lights over the
   band, menu clicks, full screen) is **not yet checked by hand**.
   *Build verified; layout runtime verified in Flutter.*
9. **Songs ending at one minute** (2026-12-23, Mac mini M4): reported as
   "pauses and switches to the next after 1 minute". The saved listening
   events showed every affected song "completed" at 59.7 s. A loopback
   stream that breaks mid-song (upstream refusal or a SABR session stopping
   early; the sidecar then answers the reconnect with an error) reaches
   libmpv as an ordinary end of file. `MpvAudioEngine` reported that as
   `ended`, or libmpv rolled onto the queued song, so the queue advanced.
   Reproduced in a scratch integration test with a server that stops after
   60 s of a real track: `buffering → paused → ended` at 58.9 s of 175 s.
   Fix: an end of file more than 5 s before the known duration is a failed
   source; the next candidate opens at that position, otherwise the
   controller resolves a fresh stream and resumes there. With the fix the
   same test, with and without a queued gapless song, resumes at 58.96 s on
   the same track; `test/mpv_early_end_test.dart` covers it. The upstream
   trigger was not reproduced: in later runs `VISIONOS`, `WEB_REMIX__po`
   and `WEB_REMIX_SABR__po` streams all delivered and played in full. The
   fix is in the shared engine, so Windows gets it too.
10. **Explore skipped every card** (2026-12-23, Mac mini M4): macOS had no
   `pooledPreview`, so Explore used `JustAudioPreviewEngine`, which is
   AVPlayer on macOS and cannot open WebM/Opus: a real clip failed with
   `-11828 Cannot Open` and the feed moved on. `pooledPreview` is now at
   macOS preview, as on Windows (`MediaKitPreviewEngine`, libmpv). The same
   clip now goes ready → playing and advances from 30 s to 35.8 s.
11. **Release build walkthrough** (2026-12-23, Mac mini M4): `flutter build
   macos --release` from a clean profile, with all macOS flags stable.
   Onboarding, the taste picker, artist and album pages, saving albums,
   likes from track rows, album playback, the Now playing panel, the
   full-window player with synced lyrics, Home, Library and Explore (libmpv
   clip from a followed artist) all worked. These are the README
   screenshots (`docs/screenshots/macos/`). Issues seen on the way, all
   fixed the same day and checked in a second clean-profile release run:
   the intro said "on this phone" and offered "Add a home screen widget"
   (`hasWidgets` now needs `homeWidgets`; the desktop host is only a media
   controls bridge), "Skip" wrapped, the intro artwork grid was empty on a
   fresh install (now filled from the bundled artwork), the Back tooltip
   said "Alt+←" (now `shortcutLabel`, ⌘[), and "About the artist" showed
   "Juice WRLD, YoungBoy Never Broke Again" as one artist (now the lead
   artist; Credits says "Artists"). Shared core: album tracks were credited
   to their play count ("2.2B plays"), which also broke lyrics lookup; seen
   on Android, same core on desktop. `creditedArtists` drops count text and
   album rows fall back to the album's artists.
12. **Crash on quit** (2026-12-23, Mac mini M4): two reports, both at
   shutdown (⌘Q, and the end of an integration test). An `mpv core` thread
   called media_kit's wakeup `NativeCallable` after the Dart isolate had
   gone: `abort` in `DLRT_GetFfiCallbackMetadata`, or `SIGSEGV` jumping to
   the freed trampoline. On macOS `FlutterAppDelegate` turns a quit into a
   `requestAppExit`, so `_AriaAppState` now answers it with
   `MusicSession.prepareExit()`: save, then dispose the libmpv engine and
   the Explore preview pool (media_kit clears the wakeup callback first),
   capped at 2 s. Release build, quit by menu and by ⌘Q, with a song and
   Explore clips playing and with a text field focused: clean exit, no new
   report. Windows runs the same hook.
13. **Packaging and CI** (2026-12-23, Mac mini M4): `tool/build_macos.sh
   --dmg --zip` built a 122 MB app (49 MB of it the jlink runtime and jars),
   ad-hoc signed inside-out, `codesign --verify --deep --strict` clean,
   plus `ARIA-1.4.0-macos-arm64.dmg` and `.zip`. The app unzipped
   outside the repository, launched without `JAVA_HOME`, started
   `Contents/Resources/core/runtime/bin/java`, searched and streamed, and
   quit with no crash report. The runtime is arm64 (jlinked from the
   build machine's JDK), so packages are named `macos-arm64`; Intel needs
   its own runtime and a check first. `macos.yml` and the `release.yml`
   job are not yet run on GitHub; Developer ID signing and notarization
   are wired but untested without credentials.
14. **Gatekeeper on a downloaded build** (2026-12-23, Mac mini M4, macOS
   27.2.1): the ad-hoc `ARIA-1.4.0-macos-arm64.zip` with a Safari
   quarantine flag, unzipped with every file inside quarantined. `spctl`
   rejects it and `open` shows "ARIA Not Opened" (Move to Trash /
   Done, no Open button). After approval (the bundle's quarantine flag
   marked user-approved, which is what Open Anyway records; the files
   inside stay quarantined) the app runs under App Translocation, starts
   the bundled `runtime/bin/java` with no further prompt, loads Home and
   lyrics through the sidecar, streams, and quits with no crash report.
   The Open Anyway click itself in System Settings was not driven (it needs
   the user's password). README, release notes and RELEASE.md now give the
   Open Anyway steps instead of right-click → Open.

Pre-existing failing tests (baseline, not caused by macOS work):
`test/accessibility_test.dart` (3), `collection_design_test.dart` (3),
`cubit_motion_test.dart` (1), `equalizer_test.dart` (1),
`home_browse_test.dart` (2), `home_personalization_test.dart` (2),
`library_test.dart` (2), `mini_player_gestures_test.dart` (6),
`playback_dock_test.dart` (12), `quick_picks_test.dart` (2),
`remote_artwork_test.dart` (2), `screen_audit_test.dart` (setUpAll),
`state_test.dart` (2), `widget_test.dart` (2).

15. **Downloads and the download folder** (2026-12-26): downloads failed in
   303 ms because the provider chain returned only the sidecar's loopback
   stream; the YouTube download resolver now adds the direct stream. A live
   integration run on macOS saved "Watch Me Bleed" into a chosen folder
   (`Feature.downloadFolder`, released the
   same day) in 5.1 s, and Settings showed the path
   with "Use default". The NSOpenPanel step itself is the local library's
   picker and was not clicked in this run. *Runtime verified* (preview).
16. **Notch player** (2026-12-27, MacBook Pro, built-in Liquid Retina XDR,
   notch 185×32 pt): `flutter build macos --debug` builds; a demo run
   showed the panel at window layer 27, 277×42 pt, centred on the notch.
   `ARIA_NOTCH_SNAPSHOT` renders of compact (artwork + resting bars), peek
   (title · artist) and expanded (shortcuts, artwork, title, progress,
   transport, volume) matched the spec in docs/MACOS_NOTCH.md §6. Mode
   changes resized the panel as planned (compact 277×42, peek 388×70,
   expanded 660×180). No clicks, drags, hover or VoiceOver were exercised:
   the agent has no input or Screen Recording access. *Runtime verified*
   (rendering, preview).
17. **Notch player in use** (2026-12-27, same MacBook Pro): the owner ran a
   live profile build (`flutter run --profile -d macos`), played songs and
   used the expanded player. They reported a single's title repeating as
   its album under the title; the panel now leaves out an album equal to
   the title. `notchPlayer` promoted to `stable` at their request.
   *Device verified* (by the owner; VoiceOver and idle CPU not checked).

## 8. Developer setup

```sh
brew install cocoapods                    # Flutter's macOS plugins use CocoaPods
./android/gradlew -p native/desktop installDist   # the sidecar, found by the debug app
flutter run -d macos                      # live
flutter run -d macos --dart-define=ARIA_DEMO=true   # offline demo
```

- JDK 17+ must be on the machine for the development sidecar (the packaged
  app bundles its own runtime). Temurin 21 is used.
- If an old `pod` shim shadows Homebrew's, put `/opt/homebrew/bin` first in
  `PATH` for builds.
