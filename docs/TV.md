# TV: Android TV / Google TV port and the focus UI system

Status: **T0–T7 built; `tvInterface` and `tvInput` stable** (2026-12-26). Built: the
form factor and flags, device detection, the TV APK, the focus system, the
TV shell and every screen (Home, Search, Library, collections, the player
with lyrics and the ambient view, Explore, Settings, the equalizer,
onboarding), voice search, the release workflow's TV APK and bundle, the
screensaver and "Send from phone". All of it is checked by widget tests
and an APK inspection, and run on the Google TV emulator (API 36, x86_64).
`tvInterface` and `tvInput` were promoted to `stable` on 2026-12-26 at the
owner's request, before a real TV was checked, so release builds show the
TV interface. Real-device checks are still listed in §10. Phases T0–T7 below; what
was built and checked is in §10.

ARIA on a television: a 10-foot interface driven only by a remote (D-pad,
select, back, media keys, voice). TV runs Android, so the streaming core,
Media3 service, SABR, providers and the taste engine are reused unchanged.
The work is a **form factor**, not a platform: a TV shell, focus system and
design scale inside the Android app, shipped in the universal APK (which
detects TVs) and in a dedicated TV APK.

## 1. Summary

- **Two APKs, one codebase (D2).**
  - The **universal APK** (today's APK) detects a TV and shows the TV
    interface there.
  - The **TV APK** (`aria-<version>-tv.apk`) is the same code built with a
    TV switch. It always treats the device as a TV and carries a TV-only
    manifest: banner, `leanback required=true`, no widgets.
  - Both use the same application id and data, so either can replace the
    other.
- **When the TV interface shows (D1).** It depends on what the device is,
  not on screen shape:
  - **Automatic** (the default) shows it when the device is a TV (Android's
    TV UI mode or the `leanback` feature, or no touchscreen), or when this
    is the TV APK.
  - In both cases it also requires the window to be landscape
    (`width > height`); portrait always gets the phone shell.
  - **Settings → Appearance → Interface** (Automatic / TV / Phone)
    overrides it for boxes that misreport, projectors and personal taste.
- **Two new flags** in `lib/core/platform/features.dart`: `tvInterface` (the
  TV shell, layouts and scale) and `tvInput` (the D-pad focus system). They
  and the TV feature set are resolved in `features.dart` from the build and
  the device's TV signals, which Android reports once before `runApp`.
- **A focus system, not a widget fork.** `TvFocusable`, `TvRegion` (focus
  memory), `TvShelf`, a row-and-column traversal policy, one remote key map,
  and focus as the single visual state (scale plus outline). Screens reuse
  ViewModels, action lists and shared rows. Only the layout changes.
- **First release:** Home, Search (keyboard and voice), Library, the
  full-screen player with lyrics, Explore and Settings, with Play's TV
  quality checklist passing on a Google TV emulator and one low-end device.

## 2. Goals and non-goals

**Goals**
- Every action is reachable with the D-pad, select and back. No touch, no
  pointer and no hidden gesture is required (Play TV-NV).
- Readable from about 3 m away, inside the overscan safe area, with no
  clipped text (TV-OV).
- Smooth on a weak TV SoC (Chromecast with Google TV class: 4× A55, 2 GB).
- The phone, tablet, desktop and iOS builds don't change. Every TV
  difference sits behind `tvInterface` or `tvInput`.

**Non-goals (for now)**
- A separate Kotlin/Compose for TV app. Flutter keeps one codebase. Compose
  for TV is the fallback only if T0's focus spike fails (§9).
- Video, Watch Next rows, Cast receiver, live channels.
- Downloads, home screen widgets and file-based backup on TV (§6).
- Switching to the TV interface because of screen shape alone. A landscape
  phone, tablet or Chromebook keeps the phone interface (D1).
- Gradle product flavors. They would make `--flavor` mandatory for every
  Android build and run (D2).

## 3. Research

### 3.1 Play and Android TV requirements

| Requirement | Source | ARIA today |
| --- | --- | --- |
| Launcher activity with `CATEGORY_LEANBACK_LAUNCHER` (TV-ML) | TV app quality, create-a-TV-app | Present in the main manifest; stays in both APKs (D3) |
| `android.hardware.touchscreen` `required=false` | create-a-TV-app | Present |
| `android.software.leanback` declared; `required=true` for a TV-only APK | create-a-TV-app | `required=false` (right for the universal APK; the TV APK's overlay sets `true`) |
| Banner, 320 × 180 px xhdpi, text in the image, `android:banner` | TV app quality, TV-LB | **Missing**: the launcher shows a stretched icon |
| No touch-only interaction; full D-pad navigation (TV-NV) | TV app quality | Phone UI: swipes, long-press, sheets |
| Nothing cut off by the screen edge (TV-OV): 5 % margins, 48 dp left/right, 27 dp top/bottom | TV layouts guide | Not considered |
| Back returns toward the home screen; the app must not trap Back | TV navigation | Phone back stack only |
| 32- and 64-bit native code, 16 KB page size (TV-G6, required since 2026-08-01) | TV app quality | To verify: FFmpegKit, media_kit, SABR natives |
| Android App Bundle for Play | TV app quality | Release builds APKs today (docs/RELEASE.md) |
| Now Playing card: shown while a `MediaSession` is active and holds audio focus; deactivate after 5–30 min paused | Now Playing card guide | Media3 session already exists (`AriaPlaybackService`); verify on device |

### 3.2 Flutter on TV

- **Keys.** Android maps `KEYCODE_DPAD_*` to `LogicalKeyboardKey.arrow*`,
  `DPAD_CENTER` to `select`, `BUTTON_A` to `gameButtonA`, and `BACK` to a
  route pop. `WidgetsApp`'s default shortcuts already turn `select`, Enter,
  Space and `gameButtonA` into `ActivateIntent`, and arrows into
  `DirectionalFocusIntent`. To verify in T0 on the current Flutter.
- **Directional traversal is geometric.** `DirectionalFocusTraversalPolicyMixin`
  picks the nearest focusable in the direction pressed. On TV this goes
  wrong in three ways:
  1. Entering a shelf lands on the geometrically nearest card, not the one
     last focused.
  2. Lazy lists only build visible items, so focus can't move to a card that
     hasn't been built. Pressing right at the visible edge of a shelf does
     nothing.
  3. Moving up and down between shelves of different widths jumps sideways.

  Community packages (`dpad`, `coocaa_flutter_focus`) fix these with
  regions and per-direction overrides on top of Flutter's
  `FocusTraversalPolicy`, `Shortcuts` and `Actions`. ARIA builds the same
  ideas itself (§5.3). It needs only a few primitives, and owning them keeps
  them under the design system and tests.
- **Text input.** A focused `TextField` opens the Android TV IME. Reported
  issues: D-pad focus can get stuck after the keyboard closes
  (flutter#147772), and arrows inside text fields don't move focus by
  default (`ignoreTextFields: true`). Search therefore uses a field that
  opens the IME only on select, plus voice search (§5.7).
- **Rendering.** Impeller on Android needs Vulkan. Many TVs (Amlogic,
  MediaTek) have weak or missing Vulkan drivers, so Flutter falls back to
  OpenGL ES. Blur (`BackdropFilter`, `ImageFilter.blur`: 4 uses, including
  `TrackBackdrop` and the frosted mini player) is the main cost on such
  GPUs.

### 3.3 Patterns from shipping TV music apps

YouTube Music, Spotify, Apple Music and Plex on TV share one pattern:
- a collapsed left navigation rail that expands when focused;
- horizontal shelves of large square cards, where the focused card scales
  up and shows its title;
- one full-screen Now Playing view with art, lyrics and a transport row;
- search with an on-screen keyboard plus voice, and results as shelves;
- Back always walks outward: overlay, then content, then rail, then Home,
  then exit.

ARIA adopts this pattern in its own black-and-white style (§5.2).

## 4. Current state audit

| Area | On TV today (the phone APK on a TV) | TV version |
| --- | --- | --- |
| Launcher | Listed through `LEANBACK_LAUNCHER`, no banner | Banner in both APKs; the TV APK lists only on TV launchers (D3) |
| Navigation | Bottom bar (Home, Search, Player, Library, Explore), phone back stack | Left rail, focus memory per section, Back walks outward |
| Home shelves | Horizontal lists; touch scrolling | `TvShelf`: left/right moves a card and scrolls; up/down keeps the column |
| Rows | `TrackRow` with tap, long-press, swipe-to-dismiss | Focusable row; select plays; Menu or long select opens actions |
| Sheets | `showModalBottomSheet` (track actions, sleep timer, EQ) | Right-side panel (`showAdaptiveModal` gains a `tvPanel` shape) |
| Explore | Vertical `PageView` with swipe gestures | Up/down pages, left dislike, right like, select plays the full song |
| Full player | Swipe down to close, drag-to-scrub waveform | Back closes; the scrubber takes ±10 s steps on left/right |
| Search | `TextField`, autofocus, soft keyboard | Select opens the IME; voice key; recent searches and chips |
| Settings | Phone lists, switches, sliders, text fields | Focusable list; sliders step with left/right; text entry via IME or "Send from phone" (later) |
| Backdrop | Blurred artwork | Pre-blurred small image, no live blur |
| Desktop work | `InputModality`, action lists, `showAdaptiveModal`, focus rings in `app_theme.dart` (`pointer: true`) | Reused: the TV focus state builds on the pointer theme's focused states |

## 5. Design

### 5.1 Decisions

- **D1. The device decides, the shape guards, the listener can override.**
  - **TV device.** Android reports any of:
    - `UiModeManager.currentModeType == UI_MODE_TYPE_TELEVISION`;
    - `PackageManager.hasSystemFeature(FEATURE_LEANBACK)`;
    - no `FEATURE_TOUCHSCREEN`, for cheap boxes that report neither.

    The TV APK always counts as a TV device.
  - **Interface setting** (Settings → Appearance), persisted in the `aria`
    blob:
    - **Automatic** (default): the TV shell on a TV device;
    - **TV**: the TV shell anywhere, including a phone mirrored to a
      projector;
    - **Phone**: the phone shell even on a TV.

    The setting shows on every Android build. The TV APK opens on
    Automatic, which there means TV.
  - **Landscape guard.** The TV shell needs `width > height`. In portrait,
    for example a vertical monitor, the phone shell shows whatever the
    setting says.
  - The shell switch happens at the root on window size or setting changes,
    with a short debounce. Both shells read the same `MusicSession` and
    `NavigationViewModel`, so switching keeps the queue, playback and the
    current section.
  - Rejected: `width > height` alone. Every landscape phone, tablet and
    Chromebook would get the remote interface.
- **D2. Two APKs from one Gradle project, no product flavors.**
  - **Universal APK:** built as today, with unchanged commands. It contains
    the TV interface and turns it on through D1.
  - **TV APK:** built with
    `flutter build apk --release --dart-define=ARIA_BUILD=tv --android-project-arg=aria.tv=true`.
    - The Gradle property adds `android/app/src/tv/AndroidManifest.xml` as
      a manifest overlay through `androidComponents.onVariants`
      (`sources.manifests.addStaticManifestFile`).
    - The define tells `features.dart` this is the TV build.
    - The release workflow copies `app-release.apk` to
      `aria-<version>-tv.apk`. Gradle keeps the default name, because the
      Flutter tool looks for it.
  - Both builds use the same application id (`com.workwithafridi.aria`),
    signing key and version code. Installing one over the other keeps every
    setting, library and backup, so someone who put the universal APK on a
    TV can switch to the TV APK without losing anything.
  - Why no product flavors: with flavors, every existing `flutter run` and
    `flutter build apk` would need `--flavor`, and CI and docs/RELEASE.md
    would all change. A property plus a define keeps the universal build
    untouched. If AGP's static manifest overlay proves unreliable, T0 falls
    back to flavors and updates every command in the same commit.
- **D3. What each manifest carries.**
  - **Universal** (`src/main`): keeps `LEANBACK_LAUNCHER`,
    `leanback required=false` and `touchscreen required=false`, and gains
    `android:banner`, so a TV launcher shows it properly. Widgets stay
    declared; TV launchers ignore them.
  - **TV overlay** (`src/tv/AndroidManifest.xml`, TV APK only):
    - sets `leanback required=true`, so Play serves it only to TVs;
    - removes the phone `LAUNCHER` category, the widget receivers and
      `WidgetConfigActivity` (`tools:node="remove"`);
    - removes `REQUEST_INSTALL_PACKAGES` and `READ_MEDIA_AUDIO` unless T6
      and §6 turn those features on for TV.
- **D4. Flutter, not Compose for TV.** Reuse every ViewModel, the playback
  bindings and the design tokens. T0 is a go/no-go spike on the hard parts
  (lazy shelves, IME, performance on a real low-end device) before
  committing.
- **D5. Focus is the only interactive state.** There is no hover or pressed
  veil on TV. The focused element scales to 1.06 (cards 1.08), gets a 2 dp
  `onSurface` outline and raises its label to full contrast. Unfocused
  content stays as it is. ARIA stays black and white; artwork colour still
  appears only on Now Playing and collection headers.
- **D6. Back walks outward and never traps.** Back steps through: open
  overlay or panel, the content's in-page state (scrolled shelf → its first
  card), the rail, Home, and from Home exits to the launcher. There is no
  "press again to exit" dialog, per Android TV navigation guidance.
- **D7. Media keys stay with the Media3 session.** Play/pause, next and
  previous from the remote reach `AriaPlaybackService` natively, even when
  ARIA is in the background. Flutter only adds in-app keys that have no
  system meaning (§5.4).

### 5.2 Form factor resolution and flags

`features.dart` stays the only place that knows about the platform. It gains
a form-factor dimension with three inputs:

```dart
enum FormFactor { handset, tv }

// In features.dart only.
const _tvBuild = String.fromEnvironment('ARIA_BUILD') == 'tv';

/// Called once in main() before runApp, with what Android reported over
/// `aria/tv` (`deviceSignals`): TV UI mode, leanback, touchscreen.
static void configureDevice({required bool tvDevice});

FormFactor get formFactor =>
    _tvBuild || _tvDevice ? FormFactor.tv : FormFactor.handset;
```

- `main()` awaits one `aria/tv` `deviceSignals` call on Android, which
  returns in a few milliseconds, then calls
  `Features.configureDevice(tvDevice: …)` before resolving features. The
  call lives in a tiny data-layer helper that only returns booleans, so
  `test/platform_guard_test.dart` still holds: nothing outside
  `features.dart` branches on the platform.
- `Features.resolve(platform, formFactor: …)` applies `_tvTable`, an overlay
  of stages for `TargetPlatform.android` with `FormFactor.tv`:
  - `tvInput` is `preview`, then `stable`;
  - `homeWidgets`, `downloads`, `originalDownloads`, `backupFiles` and
    `notificationPermission` are `off` (§6);
  - `packageUpdates` stays `off` until T6.
- `tvInterface` (the TV shell exists in the build) is on for **all** Android
  builds, because the Interface setting can ask for it on any device. It
  starts at `preview` and goes `stable` in T7. `tvInput` and the TV feature
  set follow the form factor, so a phone forced into the TV interface keeps
  its phone features.
- `test/platform_features_test.dart` pins two Android rows: handset and TV.
  The generated matrix in docs/PLATFORM_FEATURES.md gains an "Android TV"
  column.
- `featureGaps` gets reasons for `tvInterface` and `tvInput` ("Android TV
  form factor; iOS and desktop have no TV build").
- The shell choice (D1: setting, TV device, landscape) is layout, not a
  feature. A `TvLayout.of(context)` inherited widget answers "TV shell now?"
  from `tvInterface`, the form factor, the Interface setting
  (`PreferencesViewModel`) and the window size. Screens ask that, and never
  `MediaQuery` directly.
- Local runs:
  - `flutter run` on a Google TV emulator (detected as a TV);
  - `flutter run --dart-define=ARIA_BUILD=tv` to act as the TV APK on
    anything;
  - Interface → TV on a landscape phone or tablet emulator.

### 5.3 The focus system (`lib/presentation/tv/`)

All new TV widgets live in `lib/presentation/tv/` and are gated by
`tvInput`.

| Primitive | What it does |
| --- | --- |
| `TvKeyMap` | The `Shortcuts`/`Actions` layer at the root (§5.4). |
| `TvFocusable` | Wraps any actionable widget: `Focus` plus `ActivateIntent`, optional long-select or Menu action, focus scale and outline (D5), and `Scrollable.ensureVisible` with a 120 ms ease on focus. Replaces ad-hoc `InkWell`s in the TV layouts; shared rows take it through a `focusable` builder slot. |
| `TvRegion` | A `FocusTraversalGroup` that remembers its last focused child. Re-entering the region restores that child, not the geometrically nearest one. Used for the rail, each shelf, the player transport and panels. |
| `TvShelf` | A horizontal lazy list that owns left and right. It moves by index, scrolls the controller to build the next card, then focuses it, so edge cards are always reachable. Up and down leave the shelf and land on the neighbouring shelf's card nearest the same x. |
| `TvGrid` | The same rules for grids (Library, artist picker in onboarding). |
| `TvTraversalPolicy` | Row-major: up/down go between regions, left/right stay inside a region until its edge, then move to the region beside it (content → rail). Entering a region without a remembered child picks the element in the same column; an element wider (or taller) than half the region, like a search field, enters at its start edge, so Down from the field lands on the first card. |
| `TvFocusDebug` | Debug overlay (debug builds only) showing the focused node and region. Essential on a real TV. |

Rules:
- Every screen states its **initial focus** (the first card of the first
  shelf, the play button on the player). Nothing opens with focus nowhere.
- Focus is restored on return: popping a route focuses the element that
  opened it (`TvRegion` memory plus the route's opener).
- Off-screen focus is impossible. Focusing always scrolls the target fully
  inside the safe area.
- `InputModality` gains a `remote` kind. On TV, focus rings always show,
  because there is no pointer to hide them from.

### 5.4 Remote key map

| Remote | Key | Action |
| --- | --- | --- |
| D-pad | arrows | Directional focus (`TvTraversalPolicy`) |
| Select / OK, Enter, gamepad A | `select`, `enter`, `gameButtonA` | Activate |
| Long select (≥ 500 ms, from key repeat) | `select` held | Item actions panel (same list as the phone sheet and the desktop context menu) |
| Menu (some remotes), gamepad Y | `contextMenu`, `gameButtonY` | Item actions panel |
| Back, gamepad B, Esc | `goBack`, `gameButtonB`, `escape` | D6 back chain |
| Play/pause, next, previous, stop | media keys | Media3 session (D7). Flutter also maps them when ARIA is in front, in case a TV routes them to the focused window. |
| Rewind / fast-forward | `mediaRewind`, `mediaFastForward` | Seek −10 s / +10 s |
| Search / mic | `search` (`KEYCODE_SEARCH`), voice assist | Opens Search with voice input |
| Channel up/down | `channelUp`, `channelDown` | Next and previous track on the player (optional, T7) |
| Info / guide | `info`, `guide` | Opens Now Playing |

### 5.5 TV scale and tokens

`TvTokens`, like `DesktopTokens`, applies when `TvLayout` says TV. A 1080p
TV reports a 960 × 540 dp canvas at xhdpi. On a TV that scale looked too
large (one and a half shelves on screen), so `TvZoom` draws the whole TV
interface at `TvTokens.zoom` = 0.5: screens lay out on a 1920 × 1080
canvas and are scaled down, with the media query to match. The values
below are on that zoomed canvas.

| Token | Value |
| --- | --- |
| Zoom | 0.5 (`TvTokens.zoom`, `TvZoom` in `_tvFrame`) |
| Safe area | 96 left/right, 54 top/bottom (5 %); backgrounds bleed to the edge |
| Type | Display 40/700, title 28/700, section 22/700, body 18/500, meta 15/500 (Manrope headings, Inter UI) |
| Shelf card | 168 dp square art, title and artist under it, 24 dp gap |
| Row | 64 dp, 48 dp art |
| Focus | scale 1.06 (cards 1.08), 2 dp `onSurface` outline, `Radii.card` + 4, 120 ms `StudioMotion.state` |
| Rail | 72 dp collapsed (icons), 240 dp expanded (icons and labels) while focused |
| Motion | Same `StudioMotion` curves; no parallax; durations at most 200 ms for focus moves |

The values go into docs/design/DESIGN_TOKENS.json and
docs/design/PLATFORM_ADAPTATIONS.md in T0, and the design QA checklist gains a
TV section. Distance readability is checked on a real TV, not only in
screenshots.

### 5.6 Shell and screens

**Shell (`TvShell`).** A collapsed left rail (Search, Home, Explore, Library,
Settings, and a Now Playing entry while something plays) beside the content.
Pressing left at a content edge opens the rail; right or select closes it.
The phone bottom bar, mini player and `NowPlayingBar` are absent; a small
now-playing chip sits top-right in content and opens the player.

| Screen | TV layout |
| --- | --- |
| Home | A hero row (Start listening, the last mix) and then the existing Home sections as `TvShelf`s, in `home_feed.dart` order. Chips become a focusable first row. |
| Search | A field at the top (select opens the IME, the mic opens voice), recent searches and suggestion chips under it. Results are shelves: top result, songs (rows), albums, artists, playlists. |
| Library | A left sub-tab column (Playlists, Liked, Albums, Artists, On this device), with a `TvGrid` or rows on the right. |
| Collection (album, playlist, artist, mix) | A header with artwork colour, title, meta, and Play / Shuffle / Radio / More buttons as one `TvRegion`. Rows below it. |
| Now Playing | Full screen. Art on the left. Title, artist, scrubber and the transport `TvRegion` on the right (initial focus: play). Down moves to tabs: Lyrics, Up next, Related, the same tabs as the desktop player. Lyrics are large and synced. Left/right in lyrics timing mode nudges ±0.1 s (docs/LYRICS.md). |
| Explore | One card centred. Up/down change cards, left dislikes, right likes, select plays the full song. Preview playback is unchanged (`nativePreview`). |
| Settings | A two-pane list: categories left, items right. Switches toggle on select; sliders and EQ bands step with left/right; choices open a panel. Text fields (Sources server URL) use the IME. |
| Onboarding | Two steps as `TvGrid`s; "Trending worldwide" works unchanged. The taste step has a `TvSearchField` under the title: from two characters, artists show as a shelf and songs as rows, and select picks or unpicks them (the phone's `searchSongs` / `toggleArtist` / `selectSong`). |
| Dialogs | `showAdaptiveModal` gains a `tvPanel` shape: a right-side panel, focus trapped inside, Back closes it and focus returns to the opener. |

**Idle.** While playing with no input for 5 minutes, the player dims chrome
and shows a large-art "ambient" view with lyrics. The system screensaver
still takes over when the TV wants it. Audio continues in the service.
`AriaDreamService` is ARIA's own screensaver (pick "ARIA now playing" in
the TV's screensaver settings): it reads the Media3 session and shows the
artwork, title and artist, drifting once a minute so nothing burns in.

### 5.7 Search input

- The field is `TvSearchField` (`tv_search.dart`, shared by Search and the
  onboarding taste step): a `TvFocusable` that shows the query as text.
  Select opens the system IME (Gboard for TV) on a hidden `TextField` and
  moves focus back to the field when the IME closes. This works around
  flutter#147772.
- The IME counts as closed only after it has reported its space
  (`viewInsets.bottom > 0`) and then gone back to 0. The first metrics
  after `TextInput.show` arrive before the keyboard animates in, so
  closing on any zero inset hid Gboard TV at once (the keyboard flashed
  and typing was impossible). Up, Down or Back reaching the hidden field
  also closes it, because an open IME takes those keys itself.
- Voice: the remote's mic or Search key and a mic button call
  `RecognizerIntent.ACTION_RECOGNIZE_SPEECH` through a new `aria/tv`
  method channel (every Android build), and the text goes into the query.
- Recent searches and the Home chips are one select away, so most searches
  need no typing.

### 5.8 Native work

- `android/app/build.gradle.kts`: the `aria.tv` property adds the
  `src/tv/AndroidManifest.xml` overlay (D2). The release workflow names the
  output `aria-<version>-tv.apk`.
- The banner drawable `res/drawable-xhdpi/banner_tv.png`, 320 × 180, with
  "ARIA" in the image, in `src/main` so both APKs carry it (one per locale
  if localised).
- `aria/tv` channel, in every Android build:
  - `deviceSignals`: TV UI mode, leanback, touchscreen, low-RAM;
  - voice recognition;
  - a `keepScreenOn` toggle for the ambient view.
- `AriaPlaybackService`: check that the Now Playing card appears and
  disappears correctly (session active plus audio focus, deactivation after
  a long pause), and that remote media keys reach it while another app is
  in front.
- ABIs: build and check `armeabi-v7a` and `arm64-v8a` for FFmpegKit,
  media_kit, SABR and NewPipe's natives (TV-G6), and 16 KB page alignment
  (`zipalign -P 16` / `check_elf_alignment`).
- WebView: PoTokens run BotGuard in `PoTokenService`'s WebView. Many TVs
  ship an old Android System WebView. Test on a real TV, and confirm the
  provider chain's fallback (NewPipe, explode) when PoTokens fail.

## 6. Features on TV

| Feature | TV | Why |
| --- | --- | --- |
| Streaming, providers, SABR, taste engine, Home, Search, Library, Explore, lyrics, sleep timer, EQ (`equalizer`, `dspEngine`, `parametricEq`) | On | Same Android code |
| `audioAnalyzer` | On, measured in T5 | CPU cost on weak SoCs |
| `homeWidgets` | Off | No widgets on TV launchers |
| `downloads`, `originalDownloads` | Off | 8 GB storage on most TVs; no notification shade to show progress |
| `backupFiles` | Off | Many TVs have no system document picker. Restore a backup from a phone with "Send from phone" instead. |
| `notificationPermission` | Off | Follows downloads |
| `localLibrary` (MediaStore, includes USB drives) | Preview | Useful for USB FLAC; the permission prompt needs a TV check |
| `packageUpdates` | Off until T6 | Installing from GitHub needs "unknown sources" per app on TV; Play builds never self-update |
| Playlist import, Sources server settings | On, with IME | "Send from phone" sends a playlist link (imported straight away) or a search from the phone |
| `discordPresence` | Off | Desktop only |

## 7. Phases

Estimates assume one person and include tests and docs.

### T0. Foundations and focus spike (4–6 days)
- The TV build switch: the `aria.tv` Gradle property with its manifest
  overlay and `ARIA_BUILD=tv` (D2). The universal build commands don't
  change.
- `aria/tv` `deviceSignals`, `Features.configureDevice` and the
  `FormFactor` resolution in `features.dart`; `tvInterface` and `tvInput`
  at preview; the handset and TV Android rows in the platform tests and
  matrix.
- The Interface setting (Automatic / TV / Phone) in `PreferencesViewModel`
  and Settings → Appearance; `TvLayout` with the landscape guard (D1).
- `TvLayout`, `TvTokens`, `TvKeyMap`, `TvFocusable`, `TvRegion`, `TvShelf`,
  `TvTraversalPolicy`, `TvFocusDebug`.
- **Spike (go/no-go):** a scratch Home with 6 shelves of 40 lazy cards on a
  Google TV emulator and one low-end device (Chromecast with Google TV or a
  Mi Box). Edge cards must be reachable, column memory must work across
  shelves, the IME must open and close without losing focus, and frames
  must stay under 16 ms while moving. If this fails, record why here and
  re-plan around Compose for TV hosting the Flutter content.
- The manifest overlay and banner (D3). Check that the universal APK still
  installs on phones and that the TV APK is TV-only (`aapt2 dump badging`).

### T1. Shell, navigation and Home (4–5 days)
- `TvShell` with the rail, safe area and the D6 back chain; initial focus
  and focus restore per route.
- Home as shelves; collection pages with the header region; track rows
  with `TvFocusable`; the actions panel (`tvPanel` + the existing action
  lists).

### T2. Player and lyrics (3–4 days)
- The full-screen TV player, transport region, ±10 s scrubbing, tabs, large
  synced lyrics with timing nudges, the now-playing chip, the ambient view.
- Device check: the Now Playing card on the Google TV home screen, and
  remote media keys with ARIA in the background.

### T3. Search and Library (3–4 days)
- The search field and IME handling, voice through `aria/tv`, results as
  shelves.
- Library sub-tabs, grids, rows; On this device at preview.

### T4. Explore, Settings and onboarding (3–4 days)
- Explore's D-pad controls; Settings in two panes with stepping sliders;
  the EQ editor on TV (bands as a focusable row, ±0.5 dB steps); Sources;
  onboarding grids.

### T5. Performance and device fit (3 days)
- No live blur under `tvInterface`: `TrackBackdrop` uses a small pre-blurred
  artwork image; the frosted mini player doesn't exist on TV.
- Artwork decode sizes at most 2× the card size; a smaller image cache on
  low-RAM devices (`ActivityManager.isLowRamDevice` through `aria/tv`).
- Profile on the low-end device: Impeller (Vulkan) versus Skia/OpenGL ES;
  pin the renderer in the TV manifest if Vulkan is worse.
- 32/64-bit and 16 KB checks (§5.8); the WebView and PoToken check.

### T6. Distribution (2–3 days)
- Release workflow: build `aria-<version>.apk` (universal, unchanged) and
  `aria-<version>-tv.apk` from the same commit, with the same version code
  and signing key. Add AABs for Play.
- `update.json` gains a `tv` asset (docs/UPDATES.md). Each build updates to
  its own asset (`ARIA_BUILD`), so a TV APK never updates itself into the
  universal one. `packageUpdates` turns on for TV sideload builds if the
  install flow passes on device.
- Release notes and README: which APK to pick (a TV or TV box: the TV APK;
  everything else: the universal APK, which also works on a TV).
- Play: the universal bundle on the phone tracks and the TV bundle on the
  TV form-factor track. Check in the Play Console that TV devices get only
  the TV track.
- Screenshots at 1920 × 1080, the banner, and the TV quality checklist (TV-ML, TV-LB, TV-NV, TV-OV, TV-G6) walked
  item by item and recorded in §10.

### T7. Polish and rollout (3–5 days)
- Channel keys, `DreamService` screensaver, "Send from phone" for links and
  server URLs, restore from a phone backup over the local network.
- Promote `tvInterface` and `tvInput` to stable after the device matrix
  passes (§8). Fire TV (Fire OS, no Play services) as a sideload target:
  record what works.

## 8. Testing

- **Interface choice.** Unit tests for D1: every combination of TV APK,
  TV signals (UI mode, leanback, touchscreen), Interface setting and
  landscape or portrait gives the expected shell. A test checks that the
  TV feature set follows the form factor, not the setting.
- **Key-driven widget tests.** Pump the TV shell at 960 × 540 with
  `Features.only({..., Feature.tvInterface, Feature.tvInput})` and drive it
  with `tester.sendKeyEvent(LogicalKeyboardKey.arrowDown)` and so on.
- **Reachability test (new harness).** For each TV screen, start at the
  initial focus and explore with arrow keys (breadth-first over the focus
  graph). Every widget that has an activate action must be reachable, and
  focus must never leave the safe area or land on nothing. This catches
  "can't get there with a remote" regressions automatically.
- **Back chain test.** From deep states (panel open on a collection opened
  from a shelf), repeated Back must walk D6's order and finally pop to the
  launcher (`SystemNavigator.pop` called).
- **Screenshots.** `CAPTURE_UI` captures of every TV screen at 960 × 540
  (2× pixel ratio) into `build/ui-review/tv/` for design QA.
- **Devices.** Android TV and Google TV emulator images (1080p, API 34+);
  Chromecast with Google TV (low-end reference); an NVIDIA Shield or a
  recent Google TV Streamer (high-end); one Amlogic TV box with an old
  WebView. Record every check in §10.

## 9. Risks

| Risk | Mitigation |
| --- | --- |
| Flutter's focus engine on lazy shelves feels wrong or janky | T0 spike with a go/no-go; `TvShelf` owns its keys; fallback to Compose for TV for the shell |
| IME focus bugs (flutter#147772) | The hidden-field pattern (§5.7), voice search, chips that avoid typing |
| Weak GPUs and old Vulkan drivers | No live blur, bounded image sizes, renderer choice measured in T5 |
| Old WebView breaks PoTokens | Provider chain fallback (NewPipe, explode); record per device |
| The manifest overlay without flavors misbehaves in AGP | T0 checks it with `aapt2 dump badging`; the fallback is product flavors with every command updated in one commit (D2) |
| A cheap box reports no TV signal, or a touch TV reports a touchscreen | The Interface setting; the TV APK, which is always TV; record such devices in §10 |
| Play TV review rejects the build (navigation, overscan, banner) | Walk the checklist in T6; the reachability test covers TV-NV |
| Listeners install the wrong APK | The universal APK also detects TVs, so the wrong pick still works; release notes say which to choose |
| TV interface code makes the universal APK larger | Measure in T0 (expected 1–2 MB of Dart and the banner); acceptable for one APK that works everywhere |
| Using YouTube Music streams on a TV form factor | Same terms risk as the phone app (docs/STREAMING.md); no new exposure |

## 10. Verification log

Record each device check with date, device, Android version, APK
(universal or TV), which TV signals it reported, and the result.

### T0 (2026-12-26)

**Built**
- `features.dart`:
  - `FormFactor`, and `Features.tvBuild` from `ARIA_BUILD=tv`;
  - `Features.configureDevice` and `shouldDetectTv`;
  - `tvInterface` (Android, preview) and `tvInput` (TV, preview);
  - the TV overlay table: widgets, downloads, original downloads, backup
    files, the notification prompt and package updates are off.
- The generated matrix has an Android TV column.
- `aria/tv` `deviceSignals` (`AriaTv.kt`), registered on the shared engine
  in `AriaApplication` before the Dart entrypoint runs, because the
  playback service can start Dart before the activity exists.
  `TvDeviceSignals` reads it, and `main()` awaits it only when
  `shouldDetectTv`.
- `-Paria.tv=true` adds `src/tv/AndroidManifest.xml` through
  `androidComponents.onVariants`. Checked in the merged manifest:
  - the TV build has `leanback required=true`, the `LEANBACK_LAUNCHER`
    filter only, no widget receivers, no `WidgetConfigActivity` and no
    `REQUEST_INSTALL_PACKAGES`;
  - the universal build is unchanged apart from `android:banner`.
- The banner (`drawable-xhdpi/banner_tv.png`) is rendered by
  `test/tv_banner_render_test.dart`.
- The Interface setting: `InterfaceMode` persisted as `interfaceMode`, a
  section on the phone Appearance page, `showsTvShell` and
  `TvLayout.scope` at the app root.
- `lib/presentation/tv/tv_focus.dart`: `TvTokens`, `TvKeyMap`,
  `TvFocusable`, `TvRegion`, `TvTraversalPolicy` (the root traversal
  group's policy under `tvInput`), `TvShelf` and `TvFocusDebug`
  (`--dart-define=ARIA_TV_FOCUS_DEBUG=true`).
  - Activation is on select release.
  - Long select is a 500 ms timer started on key down, not key repeats, so
    it works on remotes that don't repeat and in tests.

**Checked**
- `test/tv_focus_test.dart` (the spike as widget tests on the 960 × 540
  canvas), with 3 lazy shelves × 40 cards:
  - right reaches the unbuilt 40th card and back;
  - down keeps the screen column and up restores the remembered card;
  - the edges hold;
  - select activates on release, and a long select opens actions without
    activating;
  - Menu and Y open actions; Enter and A activate.
- `test/tv_form_factor_test.dart`: TV signals, every `showsTvShell`
  combination, persisting the setting, `TvLayout.scope`.
- Platform features, parity and guard tests pass.
- The full suite shows 44 failures, the same 44 on the pre-TV commit
  `9648f10` (none from this work).

**Not yet**
- The real-device spike: Google TV emulator and a low-end box, frame times,
  IME focus.
- `assembleRelease` of the TV APK, and `aapt2 dump badging`.

### T1–T7 (2026-12-26)

**Built**
- T1: `TvShell` with the rail, safe area, initial focus per tab and the D6
  Back chain (shelf or grid → its first item → rail → Home → leave);
  Home as shelves with the hero, chips, quick picks, artists and
  collections; collection pages with a header region and paged grids; the
  actions panel (`showTvPanel`), which also replaces `showAdaptiveSheet`,
  `showTrackActions` and the settings page on TV.
- T2: the TV player (transport region, ±10 s scrubbing, Lyrics / Up next /
  Related tabs that switch on focus), the now-playing chip, `TvAmbient`
  after 5 minutes idle with `keepScreenOn`, and the remote keys: media
  keys, channel up/down for next/previous, rewind/fast-forward, Info/Guide
  for the player, Search for the Search tab.
- T3: Search with the hidden-field IME pattern (§5.7), voice search through
  `aria/tv` `voiceSearch` (`RecognizerIntent`), results as shelves; Library
  with tabs and responsive grids, On this device opens the local library.
- T4: Explore on the D-pad (up/down change card, left passes, right likes,
  select plays the full song); Settings in two panes; `TvEqualizer` with
  ±0.5 dB steps; onboarding (welcome, then genres and an artist grid).
- T5: no live blur on TV (`TrackBackdrop` scales a 12-pixel artwork image);
  on low-RAM devices the image cache holds 90 images / 24 MB.
- T6: the release workflow builds `aria-<version>-tv.apk` and
  `aria-<version>-tv.aab` from the same commit and key, checks the TV APK
  with `aapt2 dump badging`, and `update.json` has a `tv` variant that only
  TV builds use (`pickAndroidAsset(tv: Features.tvBuild)`).
- T7:
  - `AriaDreamService`, the now-playing screensaver (§5.6);
  - "Send from phone" (`PhoneRelay`, `TvSendFromPhone`) from Search and
    Settings → Library:
    - a local page under a random 128-bit path, shown as a QR code and an
      address;
    - it runs only while the panel is open, and requests are capped at 8 MB;
    - a backup file is restored (additive, as on the phone), a playlist
      link is imported, and other text is searched for.

**Checked**
- `test/tv_shell_test.dart` (21 tests), `tv_focus_test` (7),
  `tv_form_factor_test` (9), `phone_relay_test` (5), the platform guard,
  features and parity tests: pass. The reachability harness (§8) covers
  Home, Search, Library, Settings, a collection and the player.
- `flutter analyze`: clean. `:app:compileDebugKotlin`: passes with
  `AriaTv` and `AriaDreamService`.
- The TV release APK (`flutter build apk --release
  --dart-define=ARIA_BUILD=tv --android-project-arg=aria.tv=true`,
  133 MB):
  - `aapt2 dump badging`: only a `leanback-launchable-activity`,
    `android.software.leanback` required, touchscreen not required;
  - `zipalign -c -P 16 -v 4`: passes (16 KB pages);
  - ABIs `arm64-v8a`, `armeabi-v7a`, `x86_64`.
  - `armeabi-v7a` has no FFmpegKit libraries (FFmpegKit ships no 32-bit
    ARM build here; the universal APK is the same). FFmpegKit is used only
    for MP3 downloads, which are off on TV, so 32-bit TVs lose nothing.
- The full suite has the 44 baseline failures plus
  `ios_downloads_test` (the iOS host test from develop, which also fails
  on a clean tree on Windows because of path separators): nothing from
  this work.

**Not yet (needs a TV)**
- The T0 spike on the Google TV emulator and a low-end box: frame times
  while moving, the IME opening and closing, Impeller (Vulkan) against
  Skia.
- The Now Playing card on the Google TV home screen, media keys with ARIA
  in the background, voice search, the screensaver, "Send from phone"
  across a real network, PoTokens in an old WebView.
- The Play TV checklist and 1920 × 1080 screenshots.
- Fire TV (Fire OS, no Play services): sideload the TV APK and record
  what works. Expected gaps: voice search (Fire OS routes the mic to
  Alexa, so the button may find no recognizer and does nothing) and the
  Google TV Now Playing card.
- `tvInterface` and `tvInput` are `stable` (2026-12-26) ahead of the
  device matrix (§8); if a TV check fails, fix forward or set the flag
  back to `preview`.

### Emulator: TV keyboard and onboarding search (2026-12-27)

**Fixed**
- The keyboard opened and vanished at once on Search, so nothing could be
  typed. Cause: the field closed the IME on the first zero
  `viewInsets.bottom`, which arrives before Gboard TV animates in (the
  log showed `HIDE_SOFT_INPUT` from the app). Now it closes only after the
  inset was seen (§5.7).
- The onboarding taste step had no search. It now has `TvSearchField`
  with artist and song results (§5.6).
- Down from a full-width element landed on the card under its centre
  rather than the first card (§5.3). Focused song rows in the onboarding
  results no longer grow past the scroll view's clip.

**Checked** on the Google TV emulator (`system-images;android-36;google-tv;arm64-v8a`,
AVD `tv_1080p`, Gboard TV), TV debug build:
- Search: select opens Gboard TV and it stays (`mInputShown=true`);
  typing with the D-pad on the keyboard and with `adb shell input text`
  updates suggestions live; Back closes the keyboard and focus stays on
  the field; Enter submits and shows the result shelves.
- Onboarding: select on the field, type "daft punk", Enter: an artists
  shelf and song rows; select picks an artist ("Picked") and a song (the
  heart, "Picked · artist"), and the count in the header goes up. Down
  from the field focuses the first artist.
- `test/tv_shell_test.dart` (22, including the keyboard staying open and
  the onboarding search), `tv_focus_test` (8, including the wide-element
  entry), `onboarding_test`, the platform guard and features tests: pass.
  `flutter analyze`: clean.

## Sources

- [TV app quality guidelines](https://developer.android.com/docs/quality-guidelines/tv-app-quality)
- [Create and run a TV app](https://developer.android.com/training/tv/get-started/create)
- [TV apps checklist](https://developer.android.com/training/tv/publishing/checklist)
- [TV navigation](https://developer.android.com/training/tv/get-started/navigation)
- [Build TV layouts (overscan, 10-foot UI)](https://developer.android.com/training/tv/playback/compose/layouts)
- [Build adaptive apps for TV](https://developer.android.com/develop/adaptive-apps/guides/tv/build-adaptive-apps-for-tv)
- [Display a Now Playing card](https://developer.android.com/training/tv/playback/now-playing)
- [Extend your media app to Android TV](https://developer.android.com/media/implement/surfaces/android-tv)
- [Media3 UI on Android TV](https://developer.android.com/media/media3/ui/androidtv)
- [Engage users on Google TV with excellent apps (2025)](https://android-developers.googleblog.com/2025/05/engage-users-google-tv-excellent-apps.html)
- [Flutter `DirectionalFocusIntent`](https://api.flutter.dev/flutter/widgets/DirectionalFocusIntent-class.html)
- [`dpad` package (region-based D-pad focus for Flutter)](https://github.com/fluttercandies/dpad)
- [`coocaa_flutter_focus`](https://pub.dev/packages/coocaa_flutter_focus)
- [`tv_textfield` (IME focus workaround, flutter#147772)](https://pub.dev/packages/tv_textfield/versions/0.1.1)
