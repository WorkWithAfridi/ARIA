# Android home screen widgets: research and plan

> **Status: built (W1–W3).** The app now ships both widgets, the config
> screen, generated previews and app shortcuts. The sections below are the
> original research and plan; **Section 7 records what was built and where it
> differs from the plan** (most importantly: plain `RemoteViews`, not Glance).

Stillwave had no home screen widgets before this work. The plan adds two:
- **Now Playing:** shows and controls what is playing.
- **Start listening:** one tap from the home screen into your music.

It also covers the plumbing both need, each widget's sizes and the content at
each size, and the order to build them in.

Read with `docs/STREAMING.md` (the Media3 service and bridges),
`docs/ARCHITECTURE.md` (who owns which state), `docs/design/DESIGN_SYSTEM.md` (look
and feel) and `docs/HOME_RECOMMENDATIONS.md` (where the picks come from).

## 1. Starting point

What already exists that widgets can build on:

- **`StillwavePlaybackService`** (Media3) owns playback and keeps running
  without the UI. It already handles `PAUSE`, `RESUME` and `STOP` intents. It
  can promote itself to the foreground straight away with a "Starting
  playback" notification.
- **`StillwaveApplication.playbackEngine`** is a lazily created Flutter
  engine. It survives the activity going away. Touching it from native code
  boots Dart, which restores the session, even with no UI on screen.
- **Dart owns the queue.** Next and Previous go through
  `RemoteTransportAudioEngine` to `PlaybackViewModel`. Likes live in
  `LibraryViewModel`. Native code cannot move the queue or like a song by
  itself.
- **`MusicSession.homeFeed`** (memoised) has `quickPicks`, `mix`,
  `collections` and `artists`. `TrackThemeViewModel` has the artwork seed
  colour of the current song.
- **Build:** no Jetpack Compose or Glance yet. Kotlin 2.5, AGP 9.3,
  `compileSdk` 37. OkHttp is already a dependency, for artwork.
- **Your test phone** is a Xiaomi (HyperOS, Android 16). Its stock launcher
  is not a Pixel launcher, so it must be tested on directly.

## 2. Research notes

### Platform rules that shape the design

- **Sizes and resizing.** On Android 12+ a widget declares its default
  footprint with `targetCellWidth` and `targetCellHeight`. It must lay out
  correctly at every size between `minResize*` and `maxResize*`. Launchers
  report the sizes they actually render through
  `AppWidgetManager.OPTION_APPWIDGET_SIZES`, and a change arrives in
  `onAppWidgetOptionsChanged`. Google recommends a few responsive layouts,
  each covering a size range, with breakpoints found by testing.
- **Quality tiers (2025).**
  - Tier 2 (the standard) needs:
    - an accurate preview in the picker;
    - filling the launcher grid cell;
    - the system corner radius;
    - no overridden system defaults.
  - Tier 1 adds:
    - resizing to at least 2×2 or 4×2;
    - dynamic colour (wallpaper colours with brand colours);
    - previews with generic and user content;
    - showing more content as the widget grows.
- **Canonical layouts.** Google's catalogue has toolbar, text-and-image,
  list and grid layouts, with Glance samples:
  - toolbars add 48 dp buttons at breakpoints;
  - image and grid layouts suit artwork.
  - There is no specific media-widget pattern, so the design below is
    assembled from these pieces.
- **No polling.** `updatePeriodMillis` cannot be shorter than 30 minutes,
  and live updates should be pushed by the app. A widget is a snapshot.
  Updating it on every progress tick would drain the battery and is
  rate-limited anyway.
- **Bitmap memory.** All bitmaps in one widget update must fit within about
  1.5 × screen width × height × 4 bytes, or the update is rejected. Responsive
  layouts carry a copy for each size. Artwork therefore has to be decoded to
  the size it is shown at, not passed at full resolution. Android 17 also adds
  RAM-based app memory limits.
- **Previews.**
  - `previewLayout` (Android 12+) and a `previewImage` PNG work everywhere.
  - Android 15 adds generated previews (`AppWidgetManager.setWidgetPreview`).
    They are rate-limited, so they are set once per app version, not per
    song.
- **Starting playback from the background.** Android limits starting a
  foreground service from the background. A tap on a widget counts as a user
  interaction, and a widget `PendingIntent` that targets the service directly
  (`getForegroundService`) may start it. The service must call
  `startForeground` within a few seconds. The current `ACTION_PLAY` path
  already does this with a bootstrap notification.

### Toolkit: Glance or plain RemoteViews

| | Jetpack Glance | XML `RemoteViews` |
| --- | --- | --- |
| Responsive sizes | `SizeMode.Responsive(setOf(DpSize…))`, one composable | `RemoteViews(Map<SizeF, RemoteViews>)`, one XML layout per size |
| Dynamic colour | `GlanceTheme` / `ColorProviders`, light and dark | `@android:color/system_accent1_*` resources on 31+, by hand before |
| Lists and grids | `LazyColumn`, `LazyVerticalGrid` | `RemoteCollectionItems` (31+) or a `RemoteViewsService` |
| Clicks | `actionRunCallback`, `actionStartService`, `actionStartActivity` | `PendingIntent`s by hand |
| Cost | Adds the Compose compiler plugin and Glance (no Compose UI); renders on a background coroutine | Nothing new; more XML and boilerplate |

**Recommendation at planning time: Glance. Reversed during the build, see Section 7.**
- It is Google's recommended path, and the canonical-layout samples are
  written for it.
- Responsive layouts and dynamic colour are much less code.
- It compiles to the same `RemoteViews`, so launchers like HyperOS see an
  ordinary widget.
- Cost: one Gradle plugin (`org.jetbrains.kotlin.plugin.compose`, matching
  Kotlin 2.5) and the `glance-appwidget` / `glance-material3` dependencies.
- Pin the latest stable at build time; the release notes I found disagree on
  1.1.1 or 1.2.0.

### Things to verify on device, not on paper

- **HyperOS grids.** A HyperOS 2 user reported that stock-launcher sizes
  labelled 4×1/4×2/4×4 render as 3×1/3×2/3×4. Breakpoints must therefore be
  in dp, not cells. The layouts below are checked at narrow widths for that
  reason.
- **HyperOS previews.** Whether the HyperOS widget picker uses
  `previewLayout` or only `previewImage` is unknown. Ship both.
- **Cold-start time.** From a tap on a song with the app killed: Flutter
  boots, the session restores, the stream resolves, and the service plays.
  The bootstrap notification keeps that legal, but the delay must be
  measured.

## 3. The widgets

All sizes are in dp. Cell counts are Pixel-launcher equivalents for
reference. Every layout fills its bounds and uses the system corner radius.
Every button has a 48 dp touch target and a content description. Text is in
`sp` and respects font scale, at 12 sp minimum. Content is always:
- title: one line, ending in …;
- artist: one line;
- art: rounded corners, with a placeholder note when missing.

### Look (from `DESIGN_SYSTEM.md`, adapted)

- **Flat and artwork-led.**
  - The widget surface uses the system dynamic colours (wallpaper-based on
    Android 12+, `GlanceTheme`).
  - Artwork is the hero.
  - The play button container and progress use the artwork seed colour from
    `TrackThemeViewModel`, as in the app, so it feels like Stillwave and
    matches the wallpaper.
  - Before Android 12: Stillwave's own light/dark palette.
- **Icons:** the same Phosphor light icons, as vector drawables converted
  from the existing SVGs; the liked heart uses `heart-fill`.
- **Type:** the system font in widgets. Manrope adds weight and Glance can't
  load assets fonts reliably. Use titleSmall/bodySmall-like sizes: 14 sp
  title, 12 sp secondary.

### Widget 1: Now Playing (`StillwaveNowPlayingWidget`)

Default 4×2. Resizable from 2×1 up to the full screen width and 4 rows.

| Size class | Min size (dp) | Cells | Content |
| --- | --- | --- | --- |
| **Pill** | 110 × 48 | 2×1 | 40 art · title · play/pause |
| **Strip** | 220 × 48 | 4×1 (3×1 on HyperOS) | 40 art · title + artist · previous, play/pause, next |
| **Square** | 110 × 110 | 2×2 | Full-bleed art with a bottom scrim · title · play/pause, next |
| **Card** (default) | 220 × 110 | 4×2 | Art (height-fit, square) · title (up to 2 lines) · artist · heart · previous, play/pause, next · elapsed / duration |
| **Tall** | 220 × 200 | 4×3, 4×4 | Card, plus an **Up next** list of 2–4 songs (art 40, title, artist), each tap jumps to it |

Behaviour:
- **Play/pause** reflects the real state.
  - If the process dies, the widget shows *paused*: the service marks it so
    in `onDestroy`, and so does process start.
  - With nothing played yet, the widget shows "Pick something to play" and a
    button that opens the app.
- **Elapsed time** is a `Chronometer` set from the last position and the
  play state, so it ticks on its own with no app updates.
  - Duration is static text.
  - No live progress bar: it would need per-second updates.
  - A static bar, set on pause and on track change, is the small-size option.
- **Taps:**
  - Art or title opens the app on the player.
  - The heart likes or unlikes, optimistically, then confirms.
- **Empty or offline:** if the last song isn't playable offline, the widget
  shows it greyed out with an "Unavailable offline" subtitle.

### Widget 2: Start listening (`StillwaveStartWidget`)

Default 4×2. Resizable from 2×2 to 4×4. A grid of one-tap starts, fed by
Home.

| Size class | Min size (dp) | Cells | Content |
| --- | --- | --- | --- |
| **Small grid** | 110 × 110 | 2×2 | 2×2 artwork tiles, no labels |
| **Row** (default) | 220 × 110 | 4×2 | Header (Stillwave mark, Search, Shuffle liked) · 4 tiles with one-line labels |
| **Grid** | 220 × 200 | 4×3, 4×4 | Header · 2–3 rows of 4 labelled tiles |

Tile order:
1. **Resume**, the last song with its position, if one exists. Its tile
   carries a small play badge.
2. **Quick picks** songs: `homeFeed.quickPicks`, already personalised and
   with hidden songs removed.
3. **Mixes and collections** you return to: `homeFeed.collections`, then
   `mix`.

The widget dedupes and caps at 12 tiles. In offline mode it shows only
downloaded songs, as Home does.

Taps:
- A **song** tile plays that song, with the rest of the Quick picks as the
  queue (`QueueSource('Home', 'Quick picks')`). Autoplay then carries on.
- A **collection** tile opens its page in the app. Playing a collection
  needs its tracks fetched first, and opening the page is honest about the
  wait.
- **Shuffle liked** starts Liked Songs shuffled.
- **Search** opens the app on Search with the field focused.

### Left out on purpose

- Lyrics and a seek bar: need per-second updates.
- Queue reordering: needs drag, which widgets don't have.
- Lock-screen widgets: Android 16 only supports them on tablets (the hub).
  Adding the `keyguard` category later is one line once the Now Playing
  layouts exist.

## 4. How it works

```
Dart (MusicSession)                Native (Kotlin)                      Launcher
───────────────────                ───────────────                      ────────
widgetSnapshot(session) ──update──▶ WidgetStore (own SharedPreferences)
 (debounced, change-only)            ├─ ArtworkCache (OkHttp, sized)
                                     └─ GlanceAppWidget.updateAll() ───▶ RemoteViews
                                                                          │ tap
PlaybackViewModel / Library ◀─command── WidgetCommands ◀──── action ──────┘
 (play song, next, like …)           (direct to service for play/pause)
```

### Data: one snapshot, pushed by Dart

- **Projection.** A pure function, `widgetSnapshot(...)` in
  `lib/app/session/widget_feed.dart`, builds a small map:
  - `nowPlaying`: id, title, artist, artworkUrl, liked, playing, positionMs,
    positionAt, durationMs, playable;
  - `upNext`: up to 4 songs;
  - `picks`: up to 12 tiles, each with kind, id, title, subtitle, artworkUrl
    and the song JSON for songs;
  - `seedColor`;
  - `offline`.
- **Bridge.** `WidgetPlatform` (`lib/data/datasources/widget_platform.dart`)
  sends it over a new channel, `stillwave/widgets`.
- **When it is sent.** Only when the snapshot's identity changes: the track,
  play state, like, the next 4 songs, the Home picks, offline mode or the seed
  colour.
  - Debounce: 300 ms for playback changes, 2 s for picks.
  - Never on progress ticks; the `Chronometer` covers elapsed time.
  - Same rule as `AGENTS.md`: no work on progress events.
- **Storage.** Native code keeps the last snapshot in its own
  `stillwave_widgets` SharedPreferences file. Widgets can then render after a
  reboot or with the process dead. The Flutter `stillwave` blob is
  unchanged, and there are no new Dart persistence fields.
- **Artwork.** `WidgetArtworkCache` downloads with OkHttp and decodes with
  `inSampleSize` to the display size: 256 px for the card and square, 128 px
  for tiles and up-next rows. It caches on disk by URL (LRU, about 10 MB)
  and fails to a placeholder.
  - Rough memory budget: 5 sizes × (256² × 4 + 4 × 128² × 4) ≈ 2.6 MB per
    update.
  - The limit on a 1080×2400 screen is about 15 MB.

### Commands: from a tap back to the queue owner

- **Play/pause:**
  - `actionStartService(isForegroundService = true)` goes straight to
    `StillwavePlaybackService` (`RESUME`/`PAUSE`), so it works instantly
    without Dart.
  - If the player has nothing loaded, the service promotes itself, keeps the
    "Starting playback" notification, and forwards *resume* to Dart.
  - Dart then calls `play(current, startAt: playbackPosition)`, the resume
    point already persisted.
- **Next, previous, like, play a pick, shuffle liked:**
  - These go through `actionRunCallback` → `WidgetCommands`.
  - With the engine alive, the command goes to Dart at once over
    `stillwave/widgets`.
  - Otherwise `WidgetCommands` touches `playbackEngine` (booting Dart) and
    stores the command as pending. Dart takes pending commands right after
    `restore()`.
  - Commands that start sound (play pick, shuffle liked, next/previous while
    stopped) also start the service with a new `ACTION_PREPARE`. That gets
    the foreground notification up within the deadline; `ACTION_PREPARE` is
    the existing bootstrap and *transitioning* path without a URL.
- **Open the app:** `actionStartActivity` with an extra (`open=player`,
  `open=search`, `open=collection:<kind>:<id>`). `MainActivity` hands it to
  Dart, at launch and on `onNewIntent`, through `stillwave/widgets`, and Dart
  navigates.
- **Optimistic state:** play/pause and like update the stored snapshot and
  the widget immediately. Dart's next snapshot confirms or corrects it.

### Previews

- `previewLayout` (Glance XML preview) and a `previewImage` PNG of each
  default size with sample content.
- On Android 15+, a generated preview set once per app version with
  `setWidgetPreview`, using a generic layout (no personal content), so it
  stays within the rate limit.

## 5. Plan

### Phase W1: Plumbing + Now Playing (large)

1. **Gradle:**
   - the Compose compiler plugin;
   - `androidx.glance:glance-appwidget` and `glance-material3`, latest
     stable at build time.
2. **Dart:**
   - the `widgetSnapshot` projection, with tests;
   - `WidgetPlatform`;
   - the MusicSession subscription, debounced and change-only;
   - the command handler (resume, pause, next, previous, like, open);
   - pending-command pickup after restore;
   - open-intent navigation.
3. **Kotlin:**
   - `WidgetStore`, `WidgetArtworkCache` and `WidgetCommands`;
   - `ACTION_PREPARE` in the service;
   - the service marks *paused* on `onDestroy`;
   - the `stillwave/widgets` bridge, registered in `StillwaveApplication`
     next to the others.
4. **`StillwaveNowPlayingWidget`:**
   - the five size classes above;
   - `GlanceTheme` with the seed-colour accent;
   - Phosphor vector drawables;
   - receiver and provider XML (`targetCellWidth=4`, `targetCellHeight=2`,
     `minResize` 2×1, `resizeMode=horizontal|vertical`,
     `updatePeriodMillis=0`);
   - preview layout and image.
5. **Verify:**
   - `dart analyze`, the test suite and `assembleDebug`;
   - on the Xiaomi: add, resize through every class, play/pause/next/like
     with the app open, in the background, and after
     `adb shell am kill com.workwithafridi.stillwave`;
   - a Pixel emulator (API 36) for the Pixel-launcher sizes;
   - the cold-start delay, measured.

### Phase W2: Start listening (medium)

1. Picks in the snapshot: resume, Quick picks, collections, mix; deduped,
   capped at 12, offline-aware.
2. `StillwaveStartWidget` with three size classes (`LazyVerticalGrid`).
3. Commands:
   - play a song with Quick picks as context;
   - shuffle liked;
   - open a collection;
   - open search.
4. Picks refresh when `homeFeed` changes, which is daily rotation, likes or
   listening. They do not refresh on every play.

### Phase W3: Polish (small–medium)

- Generated previews (Android 15+) and preview PNGs tuned for HyperOS.
- An optional configuration screen for Start listening:
  - source: Quick picks / Liked / Downloads / a playlist;
  - colour: match artwork, or system colours only.
  - Uses `widgetFeatures="reconfigurable|configuration_optional"` so adding
    the widget never forces a screen.
- App shortcuts on the launcher icon (Search, Shuffle liked, Downloads).
  These reuse the same open-intents.
- The `keyguard` category on the Now Playing widget for tablet hubs.

## 6. Guardrails

- **Updates:** widgets never poll. Updates come only from Dart snapshots and
  native play-state changes. Nothing runs on progress ticks.
- **Background starts:** every path that starts sound from the background
  promotes the service to the foreground immediately, and reports failure
  through the existing error path (the widget shows paused, the notification
  shows the error).
- **Incomplete provider data:** treat it as incomplete. Missing art gets a
  placeholder, missing artist an empty line. Unplayable songs are never shown
  as playable.
- **Privacy:** the widget shows only what the app already shows on Home and
  in the media notification. Generated previews use sample content, never
  your library.
- **Memory:** keep the bitmap budget in §4. Decode on a background thread.
  Never put full-size artwork into `RemoteViews`.
- **Docs:** update `docs/STREAMING.md` (new channel, `ACTION_PREPARE`,
  commands) and `docs/ARCHITECTURE.md` (the widget snapshot, and which owner
  handles which command) in the phase that changes them.

## 7. As built

### Toolkit: plain RemoteViews, not Glance

Glance 1.2.0 built cleanly with AGP 9.3 and Kotlin 2.5, but it was dropped
after testing on the Xiaomi (HyperOS, Android 16):
- A Glance widget updates through a WorkManager `SessionWorker`. On HyperOS
  that job did not start for 30–60 s, so `provideGlance` was never called and a
  play/pause tap showed no change for up to a minute.
- Logs and `dumpsys jobscheduler` confirmed the job sat pending.
- Plain `AppWidgetProvider` + `RemoteViews` calling `AppWidgetManager` directly
  updates in about a second, including with the app in the background.

So there is no Compose plugin and no Glance dependency. Layouts are XML, one
per size class, picked from the size the launcher reports in dp.

### Pieces

Dart:
- `lib/data/datasources/widget_platform.dart`: `WidgetBridge`,
  `AndroidWidgetBridge` (channel `stillwave/widgets`: `update`, `takePending`,
  `pin`; native calls `command`).
- `lib/app/session/widget_sync.dart`: `widgetSnapshot` (pure projection) and
  `WidgetSync` (debounced, change-only; runs commands; position ticks are
  never pushed).
- `MusicSession` owns `WidgetSync`; the app root registers the open handler
  that navigates (`player`, `search`, `downloads`, `playlist:<name>`,
  `collection:<id>`).
- Settings → Home screen widgets (`WidgetsPage`) pins either widget with
  `requestPinAppWidget`.

Kotlin (`android/.../stillwave/widgets/`):
- `WidgetStore` (snapshot, play state, per-widget config), `WidgetUpdater`
  (conflated redraw, art from disk first then network), `WidgetRenderer`
  (layouts per size, tile grid, contrast-safe accent), `WidgetArtworkCache`,
  `WidgetCommands` (boots Flutter, queues commands until Dart collects them),
  `WidgetIntents`, `WidgetActionReceiver`, `WidgetConfigActivity`,
  `WidgetPreviews`, and the two receivers.
- The playback service reports play state and position itself, so Play/Pause
  works without Flutter. `ACTION_WIDGET_TOGGLE` toggles directly when a song is
  loaded and otherwise asks Dart to `resume`. `ACTION_PREPARE` keeps the
  service legal in the foreground while Flutter resolves a song, with a 30 s
  watchdog.
- A cold tap (process dead) takes about 5–15 s to start sound.

### Sizes

Now Playing classes (dp, from the launcher's reported size): Pill, Strip,
Square, Card (≥180×96) and Tall (≥180×170, shows up to four Up next rows).
Start listening: 2 columns below 180 dp wide, 4 columns above; 1–3 rows by
height. Launchers report slightly less than they draw, so tiles are sized from
the reported size and centred.

### W3 features

- **Config screen** (`WidgetConfigActivity`, reconfigurable and optional):
  Start listening shows For you, Liked songs, Downloads or Playlists; Now
  Playing can use the cover colour for buttons or the system accent. Choices are
  stored per widget id in `stillwave_widgets` and removed in `onDeleted`.
- **Generated previews:** `setWidgetPreview` on Android 15+, drawn once per app
  update from the real layouts with sample content. Older versions use the
  static `previewLayout`.
- **App shortcuts:** Search, Shuffle liked, Downloads (`res/xml/shortcuts.xml`).
  `MainActivity` forwards the `open` and `command` extras to Dart.
- **Keyguard category** on Now Playing for devices that show widgets on the
  lock screen.

### Deviations from the plan

- Glance replaced by RemoteViews (above).
- The Search widget action opens the Search tab; it does not focus the field.
- Before Android 12 the palette is a static light/dark fallback; 12+ uses the
  system dynamic colours.
- The play button colour is the artwork seed colour, nudged toward the text
  colour until it has 3:1 contrast against the widget surface, so a dark cover
  cannot make it vanish.
- Paused time shows static text (a stopped `Chronometer` drifts); playing time
  uses a `Chronometer` so nothing redraws per second.
- Playlist tiles open the playlist page rather than playing it.

### Verified on device (Xiaomi, Android 16)

Pinning, rendering, cold and warm play/pause, next/previous, like, tile tap
(plays the song), Search and Downloads open intents, the config screen and
sources (including empty states), and shortcut registration. Not verified:
resizing through every size class, a stock Pixel launcher, the generated
previews in a picker, and the keyguard category.

## Sources

- [Provide flexible widget layouts](https://developer.android.com/develop/ui/views/appwidgets/layouts)
- [Widget sizing](https://developer.android.com/design/ui/mobile/guides/widgets/sizing)
- [Widget quality](https://developer.android.com/docs/quality-guidelines/widget-quality) and [Widget quality tiers](https://developer.android.com/design/ui/mobile/guides/widgets/widget_quality_guide)
- [Introducing widget quality tiers](https://android-developers.googleblog.com/2025/03/introducing-widget-quality-tiers.html)
- [Canonical widget layouts](https://developer.android.com/design/ui/mobile/guides/widgets/layouts) and [Design with widget canonical layouts](https://android-developers.googleblog.com/2025/03/design-with-widget-canonical-layouts.html)
- [Glance releases](https://developer.android.com/jetpack/androidx/releases/glance)
- [Glance app widget updates and memory](https://composables.com/skills/android-glance-appwidget-updates-and-memory)
- [Building premium Android experiences (I/O 2026)](https://android-developers.googleblog.com/2026/06/building-premium-android-experiences-google-io-26.html)
- [Widget sizes on Xiaomi 13T (HyperOS user report)](https://forum.kustom.rocks/t/widget-sizes-on-xiaomi-13t/9912)
