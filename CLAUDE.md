@AGENTS.md

# Claude Code quick context

ARIA is a Flutter music player (Bloc/Cubit, MVVM naming) that streams YouTube Music audio. Android is the main target for real streaming. It uses a native Media3 service, InnerTubeX for search and stream resolution, SABR, and FFmpegKit for MP3 downloads. Other platforms use `just_audio` / `media_kit`, and demo mode is fully offline.

The long-form docs are the source of truth. Read the relevant one before a non-trivial change:
- `docs/ARCHITECTURE.md`: layers, which ViewModel owns which state, Home/Library feed ranking, persistence, UI/motion rules.
- `docs/STREAMING.md`: provider strategy, playback boundaries, EQ, background playback, pagination, Android downloads.
- `docs/RESEARCH.md`: background research notes.
- `docs/HOME_RECOMMENDATIONS.md`: how Home ranking works today, known weaknesses, and the phased improvement plan. Read it before touching `home_feed.dart` or discovery.
- `docs/design/DESIGN_SYSTEM.md`: ZORA Studio, the visual rules (ZORA baseline: monochrome Obsidian/Ivory roles, Manrope + Inter, spacing/radius tokens, button roles, rows, sections, motion, checklist). **Read it before any UI change** and follow it. Companions in `docs/design/`: `DESIGN_TOKENS.json`, `COMPONENT_CATALOG.md`, `SCREEN_INVENTORY.md`, `SCREEN_SPECIFICATIONS.md`, `MOTION_SYSTEM.md`, `PLATFORM_ADAPTATIONS.md`, `ACCESSIBILITY.md`, `DESIGN_DECISIONS.md` (product overrides D1–D16), `MIGRATION_STATUS.md` (verification log).
- `docs/TASTE_ENGINE.md`: the on-device taste engine (T1–T6: song embeddings in `taste_model.dart`, learned ranker, vibes and daily mixes, optional OS language models) and playlist import from Spotify/YouTube/YouTube Music (I0–I4). Read it before touching `taste_model.dart`, ranking terms in `home_feed.dart` or import code.
- `docs/RECOMMENDER.md`: the one recommendation engine behind the queue, Home and Explore (R0–R6 built: blended radios with a live queue, graded signals, shared learned ranker, separate tastes, controls), what was measured on real playlists and what differs from the plan. Read its Status before changing ranking, autoplay or shuffle, and run `test/recommend/` after.
- `docs/SEARCH_LIBRARY.md`: how Search and Library work today, their gaps, and the phased plan (S1–S2, L1–L3). Read it before changing the search or library views, view models or `library_feed.dart`.
- `docs/PLAYER_QUEUE.md`: how the player, queue, transitions and equalizer work today, their gaps, and the phased plan (Q1–Q5: endless autoplay queue, queue UI, gapless, loudness/EQ). Read it before touching `playback_view_model.dart`, `player_view.dart`, the streaming controller or the EQ.
- `docs/WIDGETS.md`: Android home screen widget research and the phased plan (W1 plumbing + Now Playing, W2 Start listening, W3 polish). Read it before adding widget code, the `aria/widgets` channel or `ACTION_PREPARE`.
- `docs/NAVIGATION_SETTINGS.md`: the bottom-bar redesign (Home, Search, Player, Library, Explore; Settings behind a header gear) and fixes for the Backup, Hidden music and Widgets pages (N1–N2). Read it before touching `AppNavigation`, `Page`/`DetailFrame` headers or those settings pages.
- `docs/EXPLORE.md`: the Explore swipe feed: free candidate sources, the on-device ranking/bandit engine, preview playback and the phased plan (E0–E4). Read it before adding Explore code or the `aria/preview` channel.
- `docs/PLATFORM_FEATURES.md`: the feature-flag table that keeps platforms apart. **Never read the platform outside `lib/core/platform/features.dart`**; use `Features.current.has(Feature.x)`. A guard test enforces it. Every feature that is off on Android, iOS, Windows or macOS needs a reason in `featureGaps`, and the matrix in that doc is generated (`test/platform_parity_test.dart`); port to the other platforms at `preview` instead of leaving a gap.
- `docs/WINDOWS.md`: Windows parity research and the phased plan (D0–D6 + DL: shared Kotlin core in a JVM sidecar, libmpv engine with EQ/gapless, desktop layout and shortcuts, SMTC/tray/jump list, downloads, packaging, CI, flag rollout). Read it before any Windows or `native/` work.
- `docs/MACOS.md`: macOS audit, parity matrix, architecture decisions (sidecar, WKWebView PoTokens, libmpv engine, shared `aria/desktop` host, no sandbox), risks, roadmap (M2–M13) and the verification log. Read it before any macOS or `macos/` work, and record checks there.
- `docs/MACOS_NOTCH.md`: the macOS notch player plan (NI0–NI5: native SwiftUI `NSPanel` over the notch fed by the existing `media` updates, compact artwork + level bars, click to expand into a Studio player, `Feature.notchPlayer`). Read it before any notch or `macos/Runner/Notch/` work.
- `docs/IOS.md`: iOS status, architecture (shared Kotlin core as a Kotlin/Native XCFramework behind `aria/catalog`, desktop `MpvAudioEngine` on media_kit_libs_ios_audio, `ios/AriaIOS` pod for Now Playing and the audio session), simulator limits, build and sideload steps, verification log. Read it before any `ios/`, `native/ios` or `native/core/src/ios` work.
- `docs/WEB.md`: the browser build (no server, relay or extension): the shared core and InnerTubeX compiled with Kotlin/JS in `native/web` behind `WebCoreTransport`, YouTube reached through a sandboxed iframe in `web/aria_fetch.js`, the `aria/desktop` host on Media Session, web flag tables, build steps, why EQ and downloads cannot work on YouTube audio, and open work. Read it before any web work.
- `docs/WEB_EMBED.md`: plan for the web "Install app" entry and the portfolio mini player (E0–E5: one persistent iframe resized between full and mini, ARIA draws the mini layout, `postMessage` protocol with allowed origins, separate GitHub Pages host). Read it before any embed, install or web hosting work.
- `docs/TV.md`: Android TV / Google TV port plan (T0–T7: one universal APK that detects TVs plus a TV-only APK built with `ARIA_BUILD=tv` and a manifest overlay, no product flavors; the TV shell shows on a TV device or by the Interface setting, only in landscape; flags `tvInterface`/`tvInput` and the form factor resolved in `features.dart`, the D-pad focus system in `lib/presentation/tv/` with `TvFocusable`/`TvRegion`/`TvShelf`, remote key map, TV tokens and safe area, manifest split, Play TV checklist). Read it before any TV, leanback or focus-system work.
- `docs/DESKTOP_UI.md`: adapting touch/gesture UI for mouse and keyboard (audit of swipes, long-presses, sheets, shelves, hover, focus; phases U0–U7, flags `desktopInput`/`desktopMenus`/`desktopExplore`/`desktopPlayer`/`desktopLayouts`). Read it before changing desktop input or layouts.
- `docs/DESKTOP_COMPACT.md`: the compact desktop scale (type, spacing, radius, icon and target tokens in `DesktopTokens`, icon-only rail, top bar search, track tables, desktop Equalizer; phases C0–C7, flag `desktopCompact`). Read it before changing desktop sizes or layouts.
- `docs/AUDIO.md`: audio quality and equalizer research and plan (A0–A7: one `AudioPipelineSpec` rendered by every engine, own Media3 DSP on Android, fuller libmpv on Windows, parametric EQ, headphone correction, Original downloads). Read it before touching the EQ, `AfChain`, the playback service DSP or stream quality.
- `docs/PROVIDERS.md`: backup stream providers and failover, research, plan and status (P0–P7 built and released, flags stable since 2026-12-26: `StreamProvider` chain with persisted health, NewPipeExtractor as a second YouTube engine, self-hosted Piped/Invidious, remote kill switch, Audius/Internet Archive matched with `TrackMatcher`, Settings → Sources and "Try another source"). Read it before touching stream resolution, `PlaybackResolver` or adding a provider.
- `docs/AUDIO_HIFI.md`: lossless and hi-fi listening research and plan (H0–H8: float decoding and overs, DRC, normalization 2.0, loudness compensation, dynamic and virtual bass, local FLAC/ALAC library, bit-perfect USB, OpenSubsonic server, Internet Archive). YouTube has no lossless; lossless means local files or the listener's own server. Read it before any lossless, decoder or output-path work.
- `docs/DISCORD_PRESENCE.md`: Discord Rich Presence ("Listening to ARIA") research and plan (D0–D4: local IPC on Windows/macOS/Linux, `Feature.discordPresence`, opt-in setting, mobile via Discord's Social SDK as a spike). Read it before any Discord code.
- `docs/RELEASE.md`: application ID `com.workwithafridi.aria`, release signing from a folder outside the repo, and release build commands. Read it before changing signing or the package name.
- `docs/UPDATES.md`: in-app updates from GitHub Releases (U0–U5: `update.json` release manifest, update check and notice, Android `PackageInstaller` updates, Windows silent Inno update, signed manifest). Read it before touching the release workflow, `installer/aria.iss` or any update code.
- `docs/ARTIST_CREDITS.md`: how a song's artists are worked out (provider `artists` runs with ids, then "feat."/","/"&"/" x " string and title parsing with known-act shielding and an online whole-name check) and the "Choose an artist" picker behind `openArtist`. Read it before touching `artist_credits.dart`, `artist_picker.dart` or the song row's artist fields.
- `docs/LYRICS.md`: lyrics timing (L1–L3: one `activeLyricLine` for every view, per-song offsets only in `LyricsTimingViewModel`, the timing bar under the lyrics with tap-to-sync that closes on the next song, no settings page; then duration-based suggestions, other LRCLIB versions, two-point sync). Read it before touching lyrics display or `LyricsRepository`.
- `docs/ONBOARDING.md`: the intro/onboarding audit and plan (O1–O4 built, then Revision 2, O5–O8 built: two steps, a Trending worldwide chip from the YouTube Music charts, monochrome covers, What's new v2). Read it before touching `intro_view.dart`, `IntroViewModel` or `seedTaste`.
- `.github/agents/*.agent.md`: focused guardrails for playback, discovery/catalog and Flutter UI work. Follow the one that matches the task.
- `.claude/skills/`: `macos-platform`, `macos-release`, `desktop-sidecar`, `desktop-audio`. Load the matching one for macOS and shared desktop work. Design skills live in `.agents/skills/` (linked into `.claude/skills/`): `zora-studio` (the upstream ZORA skill, installed from `WorkWithAfridi/ZORA-Studio`), `design-system`, `flutter-ui`, `motion-design`, `accessibility`, `design-qa`. Load them for any UI work.

## Non-obvious structure (read this first)

- **Domain and migrated ViewModels use explicit library boundaries.** Import `lib/domain/domain.dart` for music models and contracts. Standalone ViewModels depend on those contracts and the application's ports and use cases.
  - Files that still declare `part of '../../app/app.dart';` share the composition library's imports and private names. Check other parts before changing shared helpers.
  - The public Flutter entry point is `lib/main.dart`, which re-exports the app API for existing callers. Boundary tests can import standalone libraries directly.
- Entry point: `main()` in `lib/app/app.dart`. `--dart-define=ARIA_DEMO=true` selects `MusicSession()` (mock repo + timer). Otherwise it selects `MusicSession.live()`, which uses `YoutubeMusicRepository`, `NativeMedia3AudioEngine` on Android and `JustAudioEngine` elsewhere. `AriaApp()` without a session defaults to demo, and widget tests rely on that.
- `MusicSession` composes and closes the ViewModels, engine bindings, related-track cache and persistence. Views get ViewModels through `SessionScope` / `SessionView` (`lib/presentation/widgets/session_scope.dart`) and use selectors.
- ViewModels extend `Cubit`. `*Cubit` typedef aliases exist only for compatibility, so use the `*ViewModel` names in new code. State collections are unmodifiable snapshots.
- Persistence is one JSON blob under the `shared_preferences` key `aria`, with debounced writes. Keep old snapshot fields backward compatible.

## Key files

| Concern | File |
| --- | --- |
| Domain contracts | `lib/domain/repositories/music_repository.dart`, `lib/domain/playback/audio_contracts.dart` |
| Entities | `lib/domain/entities/music_entities.dart` |
| Streaming catalog repo / discovery | `lib/data/repositories/youtube_music_repository.dart`, `lib/data/datasources/youtube_music_discovery.dart` |
| Android provider bridge | `lib/data/datasources/catalog_platform.dart` ↔ `CatalogBridge.kt` (channel `aria/catalog`) |
| Android playback | `lib/data/audio/native_media3_audio_engine.dart` ↔ `AriaMedia3Bridge.kt` / `AriaPlaybackService.kt` (channels `aria/media3`, `aria/media3/events`) |
| Android downloads | `DownloadsViewModel` ↔ `AriaDownloads.kt` / `AriaDownloadService.kt` / `AriaMp3Encoder.kt` (channel `aria/downloads`) |
| SABR | `android/.../aria/sabr/` |
| Play request lifecycle | `lib/app/playback/streaming_controller.dart` |
| Home / Library projections | `lib/app/session/home_feed.dart` (pure ranking), `lib/app/session/listening_profile.dart` (decayed taste scores), `lib/app/session/library_feed.dart`; `MusicSession.homeFeed` memoises Home |
| Recommendation engine | `lib/app/recommend/` (pure Dart: signals, fusion, ranker, sequencer, tastes, taste model), `lib/app/session/recommender.dart` (session wiring, mixes, learning store `aria.learning`), `lib/presentation/viewmodels/autoplay_view_model.dart` (live queue), `tool/rec_eval/` (test data) |
| Theme / motion | `lib/core/theme/studio_tokens.dart` (Studio palette, `StudioColors`, `Space`, `Radii`, `StudioMotion`), `lib/core/theme/app_theme.dart` (`ariaTheme` adapter; Manrope headings, Inter UI, SpaceGrotesk wordmark), `lib/core/motion/app_motion.dart` |
| Shared widgets | `lib/presentation/widgets/common_widgets.dart` (TrackRow, ArtworkCard, MiniPlayer, PhosphorAssetIcon…) |

The biggest files are `common_widgets.dart`, `player_view.dart`, `library_view.dart`, `music_session.dart` and `home_view.dart`. For these, read targeted ranges instead of the whole file.

## Conventions

- Commit messages use conventional style with a scope: `ui(player): …`, `feat(audio): …`, `fix(nav): …`, `chore(branding): …`, `style(typography): …`. Use one behavior per commit.
- Icons are Phosphor *light* SVGs in `assets/icons/phosphor/light/`, rendered through `PhosphorAssetIcon`. To add an icon, add its SVG file to that folder.
- `analysis_options.yaml` ignores `deprecated_member_use` and excludes the platform folders.
- Run tests in demo mode, which is deterministic and needs no network. UI screenshots: `flutter test test/screen_audit_test.dart --dart-define=CAPTURE_UI=true`.
