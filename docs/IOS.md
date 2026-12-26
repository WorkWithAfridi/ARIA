# iOS

ARIA on iPhone and iPad, distributed by sideloading (GitHub Releases,
AltStore/SideStore, Xcode). No App Store or TestFlight.

iOS is **release ready**: its rows in `lib/core/platform/features.dart` are
`FeatureStage.stable` (see [Feature flags](#feature-flags)). Releases carry an
unsigned `ARIA-X.Y.Z-ios.ipa` for sideloading (`tool/build_ios.sh`,
docs/RELEASE.md#ios).

## Status

Legend: **Device** = verified on a physical device · **Sim** = verified in the
simulator · **Build** = compiles and links · **Impl** = written, not yet
verified · **—** = not started.

| Area | State | Notes |
| --- | --- | --- |
| App builds | Sim, Build (device) | simulator runs; device build signs with a personal team |
| Shared Kotlin core as XCFramework | Sim | `native/ios`, `iosArm64` + `iosSimulatorArm64` |
| Search through the core | Sim | 20 results in ~0.7 s |
| Stream resolution | Sim | `webm/opus` ~165 kbps via the `VISIONOS` client, no PoToken |
| libmpv decode (Opus in WebM) | Sim | `null` output in the simulator (no `audiounit` there) |
| Pause, resume, seek, next | Sim | `integration_test/ios_playback_test.dart` |
| Gapless auto-advance | Sim | libmpv rolls into the pre-resolved item by itself |
| Audible output (`audiounit`) | Device | iPhone, `flutter run --profile` |
| Background / locked playback | Impl | `audio` background mode + `.playback` session |
| Lock screen and Control Center | Impl | `MPNowPlayingInfoCenter`, `MPRemoteCommandCenter` |
| Interruptions, route changes | Impl | calls and unplugged headphones pause through Dart |
| PoTokens (WKWebView BotGuard) | — | clients that need no token are used meanwhile |
| SABR | — | JVM-only today (`java.io` streams) |
| Equalizer, AutoEQ, audio quality | Impl | `parametricEq`, `headphoneCorrection`, `audioQuality` stable (2026-12-26), not yet checked on a device; libmpv has `equalizer` only, so the 31-band peak rendering |
| Local files | Impl | `filesAppLibrary`, stable, not yet checked on a device: the Documents folder in the Files app (docs/AUDIO_HIFI.md H4c). Before Downloads D0 it read `/Documents`, not the app's |
| Downloads | Sim | `downloads` + `containerDownloads` stable (2026-12-26, before the device checks): originals in the app container through a background `URLSession`, not in iCloud backup; see [Downloads](#downloads) |
| Explore previews | Device | `pooledPreview` + `exclusiveAudioOutput`: libmpv pool, one output at a time |
| Widgets, App Intents, CarPlay | — | |
| Release IPA | Build | `tool/build_ios.sh` builds it, `tool/release_ios.sh` adds it to a published release from a Mac; `ios.yml` builds it as a check. Sideload of a release IPA pending |

## Architecture

iOS adds no second catalog and no second player. It reuses:

```text
Flutter UI and view models (unchanged)
  ├─ CatalogPlatform ── MethodChannel 'aria/catalog' ── CatalogBridge.swift
  │                                                       └─ AriaCore.xcframework
  │                                                          (native/core, Kotlin/Native, InnerTubeX iOS)
  ├─ MpvAudioEngine ── media_kit ── libmpv (media_kit_libs_ios_audio, ao=audiounit)
  └─ WindowsIntegration ── 'aria/desktop' (media / button / seek) ── AriaHost.swift
                                                     ├─ NowPlayingController.swift
                                                     └─ AudioSessionController.swift
```

- **Catalog.** `native/core` is the same Kotlin the Android app and the desktop
  sidecar run. The few JVM-only pieces (OkHttp engine, `ConcurrentHashMap`,
  `UUID`, clock, `Dispatchers.IO`) sit in `CoreRuntime.kt`, one file per
  runtime: `native/core/src/jvm` and `native/core/src/ios` (Ktor Darwin,
  `NSRecursiveLock`, `NSUUID`). InnerTubeX publishes `iosArm64` and
  `iosSimulatorArm64` variants. `native/ios` compiles the core with
  Kotlin/Native into a static `AriaCore.xcframework`; `AriaIosCore`
  takes a method name and JSON arguments and replies with JSON, using the
  sidecar's value mapping (`JsonValues.kt`), so Dart's `CatalogPlatform` is
  unchanged and `Feature.nativeProvider` simply turns it on.
- **Player.** The desktop `MpvAudioEngine` (gapless through libmpv's playlist,
  pre-resolve, early-end recovery) is used as is. Opus/WebM plays, so
  `Feature.webmAudio` is on and the resolver may pick Opus.
- **System integration.** iOS implements the `media` method of the desktop
  host channel and sends back `button` and `seek`, so the shared
  `WindowsIntegration` drives the lock screen exactly as it drives the Windows
  flyout and macOS Now Playing. `NowPlayingController.swift` is the macOS one
  adapted for UIKit (no `playbackState` on iOS; the rate carries it).
- **Audio session.** `.playback` category set at launch (does not interrupt
  other apps), activated on the first play. An interruption that pauses us, or
  an unplugged headset, is sent to Dart as a `pause` button; a `shouldResume`
  interruption end sends `play`. Dart remains the single owner of the play
  state; the native side never pauses or resumes libmpv itself.
- **Background queue.** The queue advances in Dart. iOS keeps a process with an
  active `.playback` session running in the background, so pre-resolving and
  gapless hand-over work while locked. No silent audio or other keep-alive
  tricks are used.

### iOS-specific code

| Path | What |
| --- | --- |
| `native/ios/build.gradle.kts` | Kotlin/Native build, `installIosCore` copies the XCFramework into the pod |
| `native/core/src/ios/kotlin/.../CoreRuntime.kt` | Darwin runtime pieces for the core |
| `native/core/src/ios/kotlin/.../IosCore.kt` | `AriaIosCore` (Swift entry), `IosPlatform`, player config in `NSUserDefaults` |
| `ios/AriaIOS/` | local CocoaPod: `AriaPlugin`, `CatalogBridge`, `AriaHost`, `NowPlayingController`, `AudioSessionController` |
| `ios/Runner/AppDelegate.swift` | registers `AriaPlugin` |
| `ios/Runner/Info.plist` | `UIBackgroundModes: audio` |
| `integration_test/ios_playback_test.dart` | the Phase 0 vertical slice |
| `integration_test/ios_preview_test.dart` | Explore's pooled libmpv previews |

## Findings and limitations

- **Simulator has no audio output.** media_kit's iOS simulator libmpv slice
  is built without the `audiounit` driver (`nm` shows only `lavc`, `null`,
  `pcm`); `mpv` reports "Audio output audiounit not found". The device slice
  has it. Audible playback, background, lock screen and interruptions can only
  be verified on hardware.
- **No Intel simulator.** InnerTubeX has no `iosX64` variant, so `x86_64` is
  excluded for simulator SDKs (`ios/Flutter/*.xcconfig`, Podfile).
- **libmpv filters.** The iOS FFmpeg build has decoders for Opus, Vorbis, FLAC
  (AAC through AudioToolbox), demuxers `matroska,webm` and `mov,mp4,m4a`, the
  `https` protocol, and only the `equalizer` and `aresample` audio filters.
  `LibmpvFilters.probe()` finds `{equalizer}` on iOS. The full desktop chain
  (`desktopDsp`) is therefore not possible with the stock build.
- **mpv disk cache.** media_kit sets `cache-on-disk=yes`; mpv logs "Failed to
  create file cache" in the sandbox and falls back to memory (64 MB). Harmless,
  but worth pointing `cache-dir` at the app's temp directory.
- **libmpv owns the audio session.** Its iOS `audiounit` output calls
  `setCategory`/`setMode`/`setActive:YES` when it opens and
  `setActive:NO` when it closes; deactivating a session with running audio
  stops all of it. With several parked Explore players, opening or closing
  one silenced the clip that was playing after 1–2 s. Under
  `exclusiveAudioOutput` the preview pool parks clips on `ao=null` and hands
  the real output over (`ao-reload`), closing the old one before opening the
  new one. The main player is a single libmpv instance and is unaffected,
  but anything that adds a second sounding libmpv player must follow the
  same rule.
- **An output failure is not a stream failure.** When libmpv cannot open
  `audiounit` (always in the simulator; on a device when iOS refuses the
  session), it logs "Could not open/initialize audio device" and ends the
  file. `MpvAudioEngine` took that for a broken stream: it failed every
  candidate, then every provider ("Trying Built-in…"), cooling each one
  down, and playback died within a second or two. The engine now sets
  `audio-fallback-to-null` and watches `current-ao`; landing on `null`
  (unless `ao` asked for it) stops with one "No audio output" error that
  `StreamingPlaybackController` neither retries nor blames on a provider.
  In the simulator (executable under `CoreSimulator/Devices`, since Dart
  sees no `SIMULATOR_*` environment on iOS) the `null` fallback is
  accepted, so the app plays silently there instead of failing.
- **No PoTokens yet.** The extractor uses clients that need none (`VISIONOS`
  worked in testing). Port the macOS WKWebView BotGuard relay next.
- **No SABR.** `SabrInputStream` uses `java.io`/`RandomAccessFile`.

## Build

Requirements: Xcode, CocoaPods (`/opt/homebrew/bin/pod`; a stale gem shim
earlier on `PATH` breaks Flutter's pod step), JDK 17+, Apple Silicon.

```sh
# 1. The shared core as an XCFramework, copied into ios/AriaIOS/Frameworks
./android/gradlew -p native/ios installIosCore
# 2. Simulator
flutter build ios --simulator --debug
# 3. Device: copy ios/Signing.example.xcconfig to ios/Signing.xcconfig and set
#    your team ID (git-ignored), then
flutter run -d <device>              # USB; Wi-Fi needs flutter drive
# 4. Unsigned release IPA -> build/installer/ARIA-<version>-ios.ipa
tool/build_ios.sh
# 5. The vertical slice (simulator: null audio output, see above)
flutter test integration_test/ios_playback_test.dart -d <simulator>
```

Run step 1 again after any change under `native/core`.

Step 1 must come before the first `pod install` (which any `flutter build ios`
runs). CocoaPods links `AriaCore.xcframework` only if it exists at install
time, so the `AriaIOS` podspec refuses to install without it. If `ios/Pods`
was generated earlier without the framework, the build fails in Xcode with
"Unable to resolve module dependency: 'AriaCore'". Run step 1, then
`cd ios && pod install`.

`flutter test integration_test/...` rewrites the git-ignored
`ios/Flutter/Generated.xcconfig` to point at a temporary test entry
(`build/test/listener_0.dart`). Building from Xcode afterwards fails in the
Runner's "Run Script" phase ("Command PhaseScriptExecution failed"). Restore
the app entry with `flutter build ios --config-only --debug` (or any
`flutter run`/`flutter build`) before building in Xcode.

## Feature flags

| Feature | iOS |
| --- | --- |
| `nativeProvider` | stable |
| `mpvEngine` | stable |
| `webmAudio` | stable |
| `systemMediaControls` | stable |
| `pooledPreview` | stable |
| `exclusiveAudioOutput` | stable |

Promoted to `stable` on 2026-12-23 after playback and Explore were checked on
an iPhone; `test/platform_features_test.dart` pins the iOS set.

## Device checks (manual)

1. Play, lock the device, wait through two track changes.
2. Background the app from the player; use Control Center play/pause/next/seek.
3. Call the device (or start a Siri request) while playing; playback pauses and
   resumes after the call if iOS says it should.
4. Unplug wired headphones / disconnect Bluetooth while playing: it pauses.
5. Silent switch on: music still plays.
6. Toggle Wi-Fi ↔ cellular mid-song.

## Verification log

| Date | Device | Check | Result |
| --- | --- | --- | --- |
| 2026-12-23 | iPhone 17 Pro simulator, iOS 26.5 | `ios_playback_test.dart` | Pass. Search 20 songs (0.65 s); resolve `webm/opus` via `VISIONOS`; first sound 0.3 s after play; pause holds position; seek 45 s; next; gapless auto-advance (1 libmpv transition); output `null`, codec `opus`, format `mkv` |
| 2026-12-23 | iPhone 17 Pro simulator | libmpv `ao=audiounit` | Fails: "Audio output audiounit not found" (driver absent from the simulator slice) |
| 2026-12-23 | iPad (9th gen), iOS 27.0.1, Wi-Fi | signed debug build | Builds and signs (personal team); wireless install too slow to finish, device run deferred |
| 2026-12-23 | iPhone 17 Pro simulator | `ios_preview_test.dart` | Pass. Resolved `webm/opus` clip: ready → playing → ended at the 4 s clip length |
| 2026-12-23 | iPhone (user) | `flutter run --profile` | Playback works; Explore skipped every card (AVPlayer previews), fixed by `pooledPreview` |
| 2026-12-23 | iPhone 17 Pro simulator | `ios_preview_test.dart` (hand-over) | Pass. 3 parked clips on `null`/no output; playing clip holds the real output (`pcm` in the simulator), the previous one drops to `null` first |
| 2026-12-23 | iPhone (user) | Explore after `pooledPreview` | Clips stopped after 1–2 s: parked libmpv outputs reconfiguring the shared session; fixed by `exclusiveAudioOutput`, device re-check pending |
| 2026-12-23 | iPhone (user) | playback and Explore after `exclusiveAudioOutput` | Working; iOS flags promoted to `stable` |
| 2026-12-26 | iPhone 18 Pro simulator, iOS 27.3 | app engine (default `ao`) | Before: "Could not open/initialize audio device" failed every source and provider in ~0.5 s. After: one "No audio output" error at 0.8 s, no re-resolve. `ios_playback_test.dart` passes; some runs stop on a song the core cannot resolve (resolution, unrelated) |
| 2026-12-26 | iPhone 18 Pro simulator, iOS 27.3 | app engine, simulator `null` fallback | Plays (silently): position advances 1 → 9 s over 10 s, no error |
| 2026-12-26 | iPhone 16 Pro (user), iOS 27.2.1, USB | `flutter run --profile` with the output fix | Playback works. A debug launch stayed on a white screen (LLDB never attached); profile starts without it |
| 2026-12-26 | iPhone 18 Pro simulator, iOS 27.3 | Downloads D1 through `MusicSession` | Pass. "Get Lucky" saved in 1.5 s, 6.2 MB `.webm` in `Library/Application Support/ARIA/Downloads`; offline mode plays it from the file |
| 2026-12-26 | iPhone 18 Pro simulator, iOS 27.3 | Downloads D2 (background `URLSession`) | Pass. "Around the World" 8.9 MB `.webm` in 2.6 s (4 MB ranges), no `.part` left; offline play; cancel mid-download leaves no file; folder has `com.apple.metadata:com_apple_backup_excludeItem` |
| 2026-12-23 | macOS host | desktop sidecar tests, Android `compileDebugKotlin` | Pass (13/13) after the `CoreRuntime` refactor |

## Downloads

Research (2026-12-26):

- **Reuse the desktop downloader.** `DesktopDownloads` is plain Dart: 4 MB
  range requests (whole-file requests are throttled to playback speed),
  progress, cancellation. With no ffmpeg it keeps the stream as it came
  (`.webm` Opus or `.m4a` AAC). iOS cannot start processes, so that path is
  the iOS one; libmpv plays both, through `LocalPlaybackResolver` as
  `file://` URIs. No MP3: there is no encoder on the device.
- **Dart sees no environment on iOS** (no `HOME`) and runs in `/`, so
  `DesktopPaths.home()` was `.` and `FilesAppLocalLibrary` looked in
  `/Documents`. `Directory.systemTemp` is always `<container>/tmp`.
- **The container moves.** Every install or update (sideloads included)
  gives the app a new `Data/Application/<UUID>` folder, so stored absolute
  paths go stale. Saved files are re-rooted by name into today's folder.
- **Where.** `Library/Application Support/ARIA/Downloads`: private to the
  app, not in the Files app and not in the local library scan (both read
  `Documents`), so nothing is listed twice. "Share audio file" opens the
  share sheet (save to Files, AirDrop).
- **Background.** Dart runs only while the app runs. iOS keeps ARIA running
  while music plays (`audio` background mode); otherwise it suspends the
  app about 30 s after leaving it. A transfer survives that only in a
  background `URLSession`, so since D2 the host fetches
  (`DownloadController.swift`) and Dart keeps naming and managing files
  (`IosDownloads`). The session continues the song in flight while ARIA is
  suspended or ended (its job state is in `UserDefaults`, and iOS relaunches
  the app in the background to save each chunk). The next songs of a queue
  start when ARIA runs again, because each needs a fresh stream from the
  core; with music playing they keep going.
- **Range size.** The stream servers throttle large ranges as well as whole
  files: an 8.9 MB song took 34 s in 8 MB ranges and 1.8 s in 4 MB ones
  (simulator, 2026-12-26). The host asks for 4 MB, like the desktop.
- **Backup.** Downloads can be fetched again and would fill the listener's
  iCloud storage, so the folder carries `isExcludedFromBackup`, which covers
  everything in it (set on every start and before each download).
- **Wi-Fi only and storage.** Each request sets `allowsCellularAccess`, so
  with "Wi-Fi downloads only" a transfer waits for Wi-Fi instead of failing.
  After the first range the total size is known; a song that would leave
  less than 200 MB free fails with a clear message.
- **Ended mid-download.** A transfer that finishes while no Dart call waits
  is kept in `recovered` and adopted when the downloads restore at the next
  start (`DownloadsGateway.recovered`).

| Phase | What | State |
| --- | --- | --- |
| D0 | `DesktopPaths.home()`/`appData()` fall back to the container (`systemTemp`'s parent) when there is no environment; fixes Local files too | Done |
| D1 | `downloads` + `containerDownloads` (preview, iOS only): the Dart downloader into the container, original only; `DownloadsGateway.locate` re-roots moved files on restore and on play; every Download action checks `Feature.downloads`; `reveal` on `aria/desktop` is the share sheet | Done, simulator checked |
| D2 | Background `URLSession` transfers in 4 MB ranges through the host (`DownloadController.swift`, channel `aria/downloads`: `download`, `cancel`, `recovered`, `progress`), saved job state, relaunch hook in `AppDelegate`; Downloads folder out of iCloud backup; "Wi-Fi downloads only" via `allowsCellularAccess`; low-storage error | Done, simulator checked |
| D3 | Device checks: download; lock or leave the app mid-song (it finishes); swipe ARIA away mid-song (it finishes and appears at the next start); Wi-Fi only on cellular (waits); offline play; share; reinstall keeps files | Promoted to `stable` on 2026-12-26 before these checks; checks open |

## Remaining milestones

1. **Playback on hardware**: finish the device checks list above (locked
   track changes, interruptions, route changes, network changes).
2. **PoTokens**: WKWebView BotGuard (adapt `macos/Runner/PoTokenWebView.swift`
   and the desktop BotGuard relay, in process instead of over the sidecar).
3. **Explore previews**: check the libmpv pool (3 players) for memory on a device.
4. **SABR**: move `SabrInputStream` off `java.io` (kotlinx-io), serve it to
   libmpv through a loopback server bound to `127.0.0.1`.
5. **Equalizer**: expose the peak `equalizer` rendering; a fuller chain needs a
   custom libmpv/FFmpeg build.
6. **Downloads**: D0–D1 built, D2–D3 open; see [Downloads](#downloads).
7. **UI**: safe areas, iPad layouts, haptics, Dynamic Type.
8. **Release**: first `tool/release_ios.sh` upload; sideload a release IPA;
   optional AltStore/SideStore source JSON.
9. **Extras**: WidgetKit, App Intents, CarPlay (entitlements survive
   re-signing only on paid teams).
