# macOS notch player: research and plan

Goal: a small player that lives in the MacBook notch. At rest it is a slim
black "island" around the notch that shows what is playing. Clicking it
opens a full player panel that drops down from the notch with transport,
progress, volume and shortcuts into ARIA. It follows ZORA Studio, not the
look of other notch apps.

Read with [MACOS.md](MACOS.md) (host channel, decisions D1–D7, verification
log), [PLATFORM_FEATURES.md](PLATFORM_FEATURES.md),
[design/DESIGN_SYSTEM.md](design/DESIGN_SYSTEM.md),
[design/MOTION_SYSTEM.md](design/MOTION_SYSTEM.md) and
[PLAYER_QUEUE.md](PLAYER_QUEUE.md).

Status: **Released.** `Feature.notchPlayer` is `stable` on macOS since
2026-12-27, promoted at the owner's request after they used it on a
notched MacBook Pro in a profile build. Release builds have it. VoiceOver
and idle CPU have not been checked yet (§9). See "As built" below for where
the build differs from the plan.

## As built (2026-12-27)

| Phase | State |
| --- | --- |
| NI0 Spike | Done: `NotchPanel`, `NotchGeometry`, screen-change handling. The panel sat on the 185×32 pt hardware notch (layer 27, centred), seen in the window list |
| NI1 Compact | Done: flag, `notch` method, `StudioStyle.swift` + `test/notch_tokens_test.dart`, fonts from `flutter_assets`, icons in `Assets.xcassets/Notch` (`tool/notch_icons.py`), artwork and level bars |
| NI2 Expanded | Done: click to expand, close button, Escape, outside clicks, transport, extrapolated progress, seek |
| NI3 Actions | Done: `media` fields, shuffle/repeat/like, volume slider + `volume`, shortcuts that show the window (`search`, `showQueue`, `showLyrics`) |
| NI4 Polish | Mostly done: peek on song change, hover hint, Reduce Motion, VoiceOver labels and adjustable sliders, Settings → Desktop switches, drawn notch on other screens. Idle CPU not measured yet |
| NI5 Optional | Not started |

Differences from the plan below:

- Screens without a notch get a **drawn notch** at the top centre of the
  primary screen (menu bar height, 200 pt wide) instead of a pill under the
  menu bar. It uses the same shape and shows the title in the middle.
- Over other apps' full-screen windows the island is **hidden entirely**,
  peek included: the panel is not a full-screen auxiliary window.
- The artwork opens ARIA; there is no artist link in the panel (the artist
  picker needs the app's navigator).
- Files: `macos/Runner/Notch/{StudioStyle,NotchGeometry,NotchModel,NotchView,NotchController}.swift`.
  `NotchShape` lives in `NotchView.swift`, `NotchPanel` in
  `NotchController.swift`.
- Debug builds take `ARIA_FAKE_NOTCH=1` (draw a notch on any screen) and
  `ARIA_NOTCH_SNAPSHOT=<folder>` (render compact, peek and expanded PNGs
  offscreen with `ImageRenderer`, on a transparent background; window
  captures go stale while the display sleeps, and agents lack Screen
  Recording permission). `ARIA_NOTCH_SNAPSHOT_AFTER=<seconds>` waits that
  long first, so a song can be under way (the marketing renders in
  `docs/screenshots/macos/notch-*.png`).

Contents: 1 What exists today · 2 Research · 3 Product design ·
4 Architecture decisions · 5 Data contract · 6 Visual spec · 7 Risks ·
8 Roadmap · 9 Verification

## 1. What exists today

| Piece | Where | What it already gives us |
| --- | --- | --- |
| `media` updates | `WindowsIntegration._push` (`lib/app/session/windows_integration.dart`) → `AriaHost` → `NowPlayingController` | Title, artist, album, artwork URL, playing, canNext/canPrevious, position and duration. Sent on change and on seeks, never per tick |
| Host → Dart transport | `button` (`play`/`pause`/`next`/`previous`), `seek` (ms) | Play, pause, skip and seek from native UI with no new Dart handlers |
| Host → Dart actions | `menu` (macOS) handled by `desktop_shortcuts.dart` | `playPause`, `shuffle`, `repeat`, `like`, `volumeUp`/`volumeDown`, `queue`, `lyrics`, `player`, `search`, `home`, `library`, `explore` |
| Window show | `AppDelegate.showWindow()` | Brings the hidden main window back (needed before `queue`, `lyrics`, `search`) |
| Desktop settings | `DesktopController` (`closeToTray` …) and its panel in `desktop_shortcuts.dart` | A persisted place for a "Show player in the notch" switch |
| Tokens | `lib/core/theme/studio_tokens.dart`, `docs/design/DESIGN_TOKENS.json` | Obsidian palette, `Space`, `Radii`, `StudioMotion` |
| Fonts and icons | `assets/fonts/{Manrope,Inter}Variable.ttf`, `assets/icons/phosphor/light/*.svg` | Packed into `App.framework/.../flutter_assets` in the app bundle |

Missing before this work: shuffle, repeat, liked and volume in the `media`
payload, a way to set an exact volume from the host, and any window outside
the main one.

## 2. Research

### 2.1 Notch geometry (AppKit, macOS 12+)

- `NSScreen.safeAreaInsets.top > 0` means the screen has a camera housing.
  The insets are zero on non-notched screens and external displays.
- `NSScreen.auxiliaryTopLeftArea` and `auxiliaryTopRightArea` (macOS 12)
  are the menu bar rects on each side of the notch. Notch width =
  `screen.frame.width - left.width - right.width`; notch height =
  `safeAreaInsets.top` (about 32 pt on 14"/16", menu bar height elsewhere).
- The built-in display is the screen whose `localizedName` / `CGDisplayIsBuiltin`
  marks it. The notch only exists there, and only while that display is in
  use (lid open).
- `NSApplication.didChangeScreenParametersNotification` fires when displays,
  resolution or the lid change. The island recomputes its frame then.

ARIA's minimum is macOS 12.0 (`MACOSX_DEPLOYMENT_TARGET`), so all of these
are available without `#available` checks.

### 2.2 A window above the menu bar

The usual pattern, used by every notch utility:

- `NSPanel` with `styleMask = [.borderless, .nonactivatingPanel]`, so a click
  does not activate ARIA or steal focus from the frontmost app.
- `level = .mainMenu + 3` (or `.statusBar`) so it draws over the menu bar
  and the notch area. The top edge of the window sits at `screen.frame.maxY`.
- `collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]`
  so it stays on every Space and in full-screen apps, and stays out of ⌘` and
  Mission Control.
- `isOpaque = false`, `backgroundColor = .clear`, `hasShadow = false`
  (the shape draws its own shadow when expanded), `isMovable = false`.
- Mouse: an `NSTrackingArea` on the shape for hover; `ignoresMouseEvents`
  stays false only inside the visible shape. Outside the shape the panel
  passes clicks through (hit-testing returns nil), so it never blocks the
  menu bar items next to the notch.
- Outside clicks close the expanded panel through
  `NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown])`
  (observing mouse clicks needs no Accessibility permission; key events
  would) plus Escape while the panel is key.

### 2.3 Prior art

- **NotchNook** (commercial) and **boring.notch** (open source, GPL-3.0):
  a hover-to-grow black shape, media controls, a "live activity" peek on
  song change. Useful as UX references; ARIA does not copy their code or
  look.
- **DynamicNotchKit** (MIT): a SwiftUI helper for notch-shaped panels.
  Reference for the shape path and the window setup only. Not a dependency:
  the panel is ~300 lines of AppKit/SwiftUI and ARIA avoids pods for the
  Runner.
- Apple's Dynamic Island (iOS) sets the interaction model people expect:
  compact → expanded on tap, a short peek on a new event, smooth morph of one
  shape rather than a second window appearing.

### 2.4 Rendering options

| Option | How | For | Against |
| --- | --- | --- | --- |
| **A. Native SwiftUI in an `NSPanel`** | SwiftUI view hosted by `NSHostingView`, fed by the `media` updates the host already receives | Light (no second engine); works while the main window is hidden or minimized; native hover, hit-testing, VoiceOver; no Flutter multi-window dependency | Studio tokens and icons must be mirrored in Swift |
| B. Second Flutter engine in a panel | `FlutterEngine` + `FlutterViewController` in the panel, its own Dart entry point | Reuses Flutter Studio widgets | A second isolate with no shared session state (everything goes over a channel anyway); ~40–80 MB more memory; transparent click-through Flutter views on macOS are fragile; plugins register twice |
| C. Flutter multi-view (one engine, many windows) | Flutter's multi-window API | Shared state, shared widgets | Still experimental on macOS desktop; borderless above-menu-bar, non-activating windows are not supported by it |

## 3. Product design

### 3.1 States

| State | When | What shows |
| --- | --- | --- |
| **Hidden** | Nothing loaded, setting off, or the flag off | Nothing. The hardware notch stays as it is |
| **Compact** (default) | A song is loaded | The black shape widens a little past the notch: the artwork thumbnail on the left wing, a small live level indicator (three bars, still when paused) on the right wing |
| **Peek** | Song change, or play/pause from media keys | The shape grows down for ~3 s: title and artist under the notch, then returns to Compact. Skipped while expanded |
| **Hover** | Pointer over the shape | Compact grows slightly (scale 1.04, wings +4 pt) as a click hint, cursor stays an arrow |
| **Expanded** | Click on the shape | The full player drops down from the notch (layout below) |

Why artwork plus bars rather than "just the cover": the cover alone does not
say whether music is playing. The bars do, without text, and they keep the
left/right wings balanced around the notch.

### 3.2 Expanded layout (ARIA, not the reference screenshot)

```
 ┌────────────────────────────────[ notch ]────────────────────────────────┐
 │  ⌂ Open ARIA   ⌕ Search   ≡ Queue   ❝ Lyrics            ♡ Like    ✕    │
 │                                                                          │
 │  ┌────────┐  Song title (Manrope 600)            ⤨   ⏮   ( ▶ )   ⏭   ↻  │
 │  │artwork │  Artist · Album (Inter, secondary)                           │
 │  │ 88×88  │  0:32 ━━━━━━━━━━━━──────────── -3:59       🔈 ━━━━━━━─── 🔊   │
 │  └────────┘                                                              │
 └──────────────────────────────────────────────────────────────────────────┘
```

- Top row: icon buttons for app shortcuts. They open the main window, then
  send the existing `menu` action (`home`→ the player when a song plays,
  `search`, `queue`, `lyrics`). Like and close sit on the right.
- Main row: artwork (Radii.card), title and artist/album (artist tap opens
  the artist in the app), transport with the play button as the one filled
  circle (primary action), shuffle and repeat show their state by a filled
  glyph and a dot, never by colour alone.
- Progress: draggable; sends `seek` on release. Times are tabular figures.
- Volume: a slider that sets the ARIA volume (not the system volume).
- Things left out on purpose: the reference's Spotify badge, coloured accent,
  "Settings" pill and "add to playlist". Settings stay in the app.

### 3.3 Behaviour

- Expanded closes on: outside click, Escape, the close button, the pointer
  leaving for 1.5 s after a hover-open (if hover-open is ever enabled), or
  opening the main window from a shortcut.
- The panel never takes keyboard focus from the frontmost app, except while
  the progress or volume slider is dragged.
- Full-screen Spaces: the island does not show over other apps' full-screen
  windows, so the notch area is never drawn over video. Media keys still
  work. A "Show in full screen" setting can come later.
- Screens without a notch (Mac mini, external displays, lid closed): a
  drawn notch at the top centre of the primary screen, only when "Show on
  screens without a notch" is on (off by default).
- Settings → Desktop: "Player in the notch" (default on when the flag is
  on), "Show on screens without a notch" (default off).

## 4. Architecture decisions

### NI-D1. Native SwiftUI panel (option A)

The island is a native `NSPanel` with SwiftUI content, owned by `AriaHost`.
It reads the same `media` state that Now Playing reads and sends the same
`button`/`seek`/`menu` calls back. Dart stays the single owner of playback
state; Swift only renders and forwards clicks. Reasons: it must work while
the main window is hidden (the common case for a background player), it
must cost close to nothing when idle, and Flutter cannot yet host a
borderless, non-activating, above-menu-bar window.

Swift files under `macos/Runner/Notch/`:

| File | Role |
| --- | --- |
| `NotchController.swift` | `NotchPanel` (`NSPanel`: level, collection behaviour, above the menu bar) and the controller: show/hide, screen tracking, panel sizing per state, outside clicks, peek timer |
| `NotchGeometry.swift` | Notch rect from `safeAreaInsets` and auxiliary areas; drawn notch; shape sizes per state; pure |
| `NotchModel.swift` | `ObservableObject` with the `media` fields, extrapolated position, mode (compact/peek/expanded), commands |
| `NotchView.swift` | `NotchShape` and the SwiftUI compact, peek and expanded views; one shape morphs between them |
| `StudioStyle.swift` | ZORA Studio tokens for Swift (see NI-D3) |

The panel is sized to the current shape plus a small margin (10 pt compact
for the hover growth, 20 pt expanded for the shadow), grown before the shape
animates out and shrunk after it animates back, so it never covers more of
the menu bar than it draws.

### NI-D2. One state source, no per-tick traffic

The `media` payload grows by a few fields (section 5). Position is
extrapolated in Swift from `positionMs`, the time it arrived and the play
state, like `MPNowPlayingInfoCenter` does. A `TimelineView`/display link
runs only while Expanded is visible. Compact's level bars are a decorative
loop that runs only while playing and visible, and stops under Reduce
Motion. Nothing new is attached to Dart's position stream.

### NI-D3. Studio tokens in Swift, checked by a test

`StudioStyle.swift` holds the Obsidian roles, `Space`, `Radii` and
`StudioMotion` values ARIA needs (about 20 constants). A Dart test parses
the Swift file and fails if any value drifts from `studio_tokens.dart`, the
same way the platform guard tests enforce rules. Fonts: register
`ManropeVariable.ttf` and `InterVariable.ttf` from the app bundle's
`flutter_assets` with `CTFontManagerRegisterFontsForURL` at launch
(process scope). Icons: the ~12 Phosphor light SVGs the panel needs go into
`Assets.xcassets` as vector template images (Preserve Vector Data), so they
tint with the foreground role and stay the same set as the app.

### NI-D4. Always Obsidian, artwork colour allowed

The island merges with the black hardware notch, so it is pure black
(`#000000` shape edge, Obsidian roles inside) in both app themes. This is a
documented exception, recorded as a new entry in
`docs/design/DESIGN_DECISIONS.md`. It is a Now Playing surface, so the
expanded panel may carry a faint artwork ambience (a blurred artwork glow at
low opacity behind the content), the same rule the player uses. Default:
plain black; the glow is a later polish step.

### NI-D5. Feature flag and settings

`Feature.notchPlayer` on `TargetPlatform.macOS` only: planned to start at
`preview`, `stable` since 2026-12-27. Gaps in
`featureGaps`: Android and iOS ("no menu bar notch; the system shows Now
Playing"), Windows ("no notch; the media flyout covers it, a top-centre
flyout could follow"). Dart sends `notch` (`{enabled, anyScreen}`) to the
host when the flag is on and the setting changes; the host never decides on
its own whether the feature is on.

## 5. Data contract (`aria/desktop`)

Dart → host, `media` gains (all optional; old runners ignore them, Windows
included):

| Field | Type | Source |
| --- | --- | --- |
| `shuffle` | bool | playback state |
| `repeat` | `off` \| `all` \| `one` | playback state |
| `liked` | bool | library (current song id) |
| `volume` | double 0–1 | `MpvAudioEngine.volume` |
| `songId` | string | to key peeks and avoid repeat peeks on re-sends |

`WindowsIntegration._onPlayback`'s change key grows by shuffle, repeat and
liked, and a listener on `engine.volumes` pushes volume changes (debounced
100 ms). Still no per-tick sends.

Dart → host, new: `notch` `{enabled: bool, anyScreen: bool}`.

Host → Dart, reused: `button`, `seek`, `menu` (`shuffle`, `repeat`, `like`,
`search`, plus new `showQueue` and `showLyrics`, which open the side panel
without toggling it closed). The host brings the main window forward before
sending a shortcut's `menu`. New: `volume` (double 0–1) →
`DesktopController.setVolume`, so the slider sets an exact, persisted value
instead of repeated `volumeUp` steps. The slider sends at most every 50 ms
while dragging and once on release.

`volume` in `media` is `DesktopController.effectiveVolume` (0 when muted).

Windows: `aria_host.cpp` ignores `notch` and `volume` (unknown methods are
already ignored). Keep the JSON names identical so a Windows top-centre
flyout could reuse them.

## 6. Visual spec

| Element | Token / value |
| --- | --- |
| Shape fill | `#000000` (NI-D4), expanded shadow `black 40%`, blur 24, y 8 |
| Compact wings | 32 pt each side of the notch; artwork 24×24, `Radii.compact` (8) |
| Compact height | Notch height (safe-area top) |
| Expanded size | 620 pt (at least notch + 360) × notch height + 128 pt, bottom corners `Radii.sheet` (24), top corners flare 14 pt into the menu bar edge |
| Padding | `Space.s20` sides, `Space.s16` top row to content, `Space.s12` gaps |
| Artwork | 88×88, `Radii.card` (16); placeholder: Obsidian `placeholderDark` with the music note glyph |
| Title | Manrope 600, 17 pt, `obsidianForeground`, one line, middle truncation off (tail) |
| Subtitle | Inter 400, 13 pt, `obsidianSecondary` |
| Times | Inter 12 pt tabular, `obsidianMuted` |
| Icon buttons | 16 pt glyph (20 pt for skip) in a 32 pt target (desktop compact targets), hover fill `obsidianInteractive`, `Radii.compact`; a 3 pt dot under the glyph when on |
| Play button | 40 pt circle, fill `obsidianForeground`, glyph `obsidianCanvas` |
| Progress / volume | 4 pt track `obsidianInteractiveHigh`, fill `obsidianForeground`, 12 pt thumb on hover/drag only |
| Motion | Compact↔expanded: spring matching `StudioMotion.player` (350 ms, `standard` curve feel); hover 180 ms `enter`; peek in 250 ms `enter`, out 180 ms `exit`; Reduce Motion: cross-fade 100 ms, no scale, bars static |

Recorded in `docs/design/COMPONENT_CATALOG.md` ("Notch player") and as
decision D16 in `docs/design/DESIGN_DECISIONS.md`.

## 7. Risks

| Risk | Impact | Mitigation |
| --- | --- | --- |
| Crowded menu bars: wings cover status items near the notch | Hidden menu extras | Narrow wings (32 pt), click-through outside the shape, setting to turn it off |
| Some development Macs have no notch | Untested geometry | `ARIA_FAKE_NOTCH=1` draws a notch on the primary screen in debug builds; the drawn-notch setting; a final check on a MacBook by a human |
| Panel steals focus or blocks clicks | Annoys users in every app | `.nonactivatingPanel`, hit-testing limited to the shape, a regression item in section 9 |
| Full-screen video shows the island | Distracting | Hide Compact when the menu bar is hidden; show Peek only |
| Token drift between Dart and Swift | Off-brand panel | NI-D3 parity test |
| Main window hidden when a shortcut is clicked | Action lost | Host shows the window, then sends `menu` after the window is key |
| Screen Recording permission missing for agents | No screenshots of native UI | Human check, as for the title bar (MACOS.md skill) |
| Memory/CPU when idle | Background cost | No timers in Compact when paused; measure idle CPU in NI4 (target < 0.5 % with music playing, 0 % paused) |

## 8. Roadmap

| Phase | Scope | Exit check |
| --- | --- | --- |
| **NI0 Spike** | `NotchPanel` + `NotchGeometry`, a black shape over the notch (or fake notch), click-through outside it, screen-change handling | Shape sits on the notch on a MacBook; menu bar items beside it still click |
| **NI1 Compact** | `Feature.notchPlayer` (preview), `notch` method, `StudioStyle.swift` + parity test, fonts, icon assets, artwork thumbnail + level bars, hidden when nothing plays | Compact shows the playing song's artwork; bars stop on pause; flag off → nothing |
| **NI2 Expanded** | Click to expand/collapse, outside click and Escape close, artwork, title, subtitle, transport (`button`), progress with extrapolation and seek | Play/pause/next/previous/seek from the panel with the main window hidden |
| **NI3 Actions** | `media` payload fields (section 5), shuffle/repeat/like state and toggles, volume slider + `volume` method, app shortcuts (search, queue, lyrics, player) that show the window | Each action reflected in the app and back in the panel within one update |
| **NI4 Polish** | Peek on song change, hover hint, Reduce Motion, VoiceOver labels and actions, full-screen hiding, non-notch pill fallback, Settings → Desktop switches, idle CPU numbers | Accessibility checklist; numbers in MACOS.md section 7 |
| **NI5 Optional** | Artwork glow in Expanded, show in full screen setting, hover-to-open setting, a Windows top-centre flyout using the same contract | Decided per item |

Each phase is one or a few focused commits (`feat(macos): …`,
`ui(macos): …`). The plan was to make the flag `stable` once NI4 passed
on a notched MacBook; the owner promoted it on 2026-12-27 after using it,
with the VoiceOver and idle CPU checks still open.

## 9. Verification

Per phase, record in [MACOS.md](MACOS.md) section 7:

- `flutter analyze`, `flutter test` (parity test, payload test for the new
  `media` fields, `platform_parity_test.dart` for the new flag).
- `flutter build macos --debug`.
- Rendering without a person at the screen:
  `ARIA_NOTCH_SNAPSHOT=/tmp/notch flutter run -d macos --dart-define=ARIA_DEMO=true`
  writes `notch-compact.png`, `notch-peek.png` and `notch-expanded.png`.
- On a Mac without a notch, `ARIA_FAKE_NOTCH=1`: compact, expand,
  transport, seek, volume, outside-click close, main window hidden and shown.
- On a notched MacBook (human): alignment with the hardware notch at default
  and "More space" scaling, menu bar items beside the notch, full-screen app,
  external display plus lid closed, Reduce Motion, VoiceOver.
- `pgrep`/Activity Monitor idle CPU with music paused and playing.
