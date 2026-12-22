# Desktop compact design system

The Windows build uses the phone's design scale inside a desktop frame. Rail
labels, 24 px icons, 28 px page titles, 44 px buttons, 64 px song art and 48 px
round play buttons all fit a thumb, but on a 1440 × 900 window they waste
space and make the app look like a stretched phone. This document sets a
**compact desktop scale**, similar in density to the Spotify and YouTube Music
desktop apps, and plans how each page adopts it (phases C0–C7).

Read with [DESIGN_SYSTEM.md](DESIGN_SYSTEM.md) (the rules this extends),
[DESKTOP_UI.md](DESKTOP_UI.md) (mouse and keyboard input, which is built) and
[PLATFORM_FEATURES.md](PLATFORM_FEATURES.md) (flags). Where this document and
DESKTOP_UI.md §4.6 (Density) disagree, this one is newer.

Mockup: [mockups/desktop-compact.html](mockups/desktop-compact.html) shows
Home, an album and the Equalizer at 1280 × 760.

## Status

The flag is `preview` on Windows: on in debug and profile builds, off in a
release build unless it is asked for with
`--dart-define=STILLWAVE_FEATURES=+desktopCompact`. To ship it, move the
`desktopCompact` row in `lib/core/platform/features.dart` to `stable` and add
it to Windows' shipped set in `test/platform_features_test.dart`. Phone and
Android output is unchanged: every compact path sits behind
`DesktopTokens.enabled` / `_compact`.

| Phase | State |
| --- | --- |
| C0 Tokens and theme | Done (`DesktopTokens`, `stillwaveTheme(compact:, touch:)`, `PhosphorAssetIcon` scaling). |
| C1 Shell | Done: icon-only 64 px rail with tooltips and pinned collections, 48 px top bar with back/forward and the global search field (Ctrl F), 72 px now playing bar, 320 px side panel. |
| C2 Rows, cards, sections | Done: 52 px rows with hover play, numbered track tables, `ArtworkCard`, shelves, quick picks, `SelectButton` and `SegmentedTabs`, menu rows 32 px. "Pin to sidebar" is in a collection card's right-click menu. |
| C3 Equalizer | Done: toolbar, draggable graph, fader bank (wheel, keys, double-click reset), parametric table with typed values, 288 px inspector. Presets stay a page ("Manage presets…" opens it), not a dialog. |
| C4 Home, Search, Library | Done: Home order and quick picks, Search page without its own field (top bar drives it, arrows pick suggestions), Library toolbar on one line. Not done: splitting the top result and songs side by side, two-column recents. |
| C5 Collections and artist | Done: collection hero with 48 px play, shuffle, follow, download; numbered table; artist hero. Not done: "Popular" limited to five rows with "Show more". |
| C6 Player and Explore | Partly done (rest planned in §11–§12): Explore actions are icon-only. The full-screen player keeps its current layout. |
| C7 Settings and dialogs | Partly done (rest planned in §11–§12): settings sub-pages are a 760 px column, shell chrome stays around Settings and the Equalizer. Sub-pages still push a page; they do not open in the right pane. Dialog density is the theme's compact dialog, not redesigned per dialog. |

Deviations from the plan: the Material switch could not be shrunk through the
theme, so `CompactSwitch` (80 % scale) is used where rows are dense (the
Equalizer); the side panel is still the single "Now playing" column without
Queue, Lyrics and Related tabs.

## 1. Audit of the current desktop shell

Captured at 1440 × 900 with every desktop flag on (demo session).

| Area | Today | Problem |
| --- | --- | --- |
| Rail | 80 wide, 24 px icons with 12 px labels, Equalizer and Settings labelled too | Labels double the rail's visual weight. The phone bar has none. |
| Page header | `headlineLarge` 28/700 plus the wordmark on the right | Too large for a window; the wordmark repeats on every page. |
| Content width | Centred, max 1120 | 160 px of empty space on each side at 1440. Fewer cards fit. |
| Search and library fields | 48 high, 32 px search glyph, 16 px text | The glyph is larger than the nav icons. |
| Chips | 36 high, 14 px text, check mark | Phone size. |
| Song rows | 82 high: 64 art, 15/12 text, 48 round tonal play button | About 6 songs per screen. Spotify shows about 12. |
| Collection detail | 176 px silhouette, 28 px title, a lone download icon floating on the right, table with 64 px art and 48 px play buttons | The header has no action row. The table looks like phone rows stretched into columns. |
| Home "Curated & trending" | 196 px tall tonal tiles, all-caps "PERSONALIZED" eyebrow | A boxed card group, against the design system's flat rule. Three per row. |
| Quick picks | 64 px tiles with a full artwork-coloured fill | Heavy. |
| Now-playing bar | 88 high, 56 art, 44 play button, 40 transport | Taller than both reference apps (72). |
| Explore | 432 px card, a vertical column of labelled action buttons, up-next list floating top right | Labels under icons; the actions are far from the card's title. |
| Full player | 340 art, 22 title, wide empty middle, "Up next" squeezed under lyrics | Unbalanced two columns. |
| Settings | Two panes, 14 px rows with 24 px icons | Close. Category list could be denser, and sub-pages push a route instead of opening in the right pane. |
| Equalizer | One 688 px phone column: curve, preset chips (two rows), mode chips, horizontal sliders with − and + buttons, then tone, correction, preamp, outputs and buttons stacked below | A long scroll. Horizontal sliders read as volume controls, not an EQ. The curve can't be edited directly. |

## 2. Principles

1. **Same app, smaller unit.** Flat, artwork-led, no cards, no elevation,
   theme colours only. Everything in DESIGN_SYSTEM.md §1 still holds. Only
   the scale changes.
2. **Icons carry navigation, words carry content.** No labels under icons in
   the rail, the bar or icon-button rows. Every icon-only control has a
   tooltip that names it and shows its shortcut.
3. **One bold move per page.** Density everywhere else earns one large thing:
   the display title on a collection, the artwork in the player, the response
   graph in the Equalizer. Nothing else is large.
4. **Fill the window.** Content is fluid with fixed gutters. Grids and shelves
   add columns as the window grows instead of growing their cards.
5. **Lists are tables.** Wherever songs are listed at ≥ 1000 px, they use the
   track table (§4.4). Hover reveals actions; nothing per row is always shown
   except what is playing, liked or downloaded.
6. **Touch still works.** When `InputModality` reports touch (a Windows
   touchscreen), rows and buttons step back up to comfortable size (§3.7).
7. **Android does not change.** Every token here applies only under the
   `desktopCompact` flag. Phone captures are the regression check.

## 3. Tokens

All values live in one `ThemeExtension`, `DesktopTokens`, installed by
`stillwaveTheme(..., compact: true)`. Widgets read
`DesktopTokens.of(context)`, which returns the phone values when the
extension is absent, so shared widgets have one code path.

### 3.1 Type

Manrope throughout; Space Grotesk stays wordmark only (and the wordmark leaves
page headers on desktop, §4.1).

| Role | Phone today | Desktop | Theme slot |
| --- | --- | --- | --- |
| Display (collection, artist and playlist titles) | 28/700 | fluid 40–64/800, −2 % tracking, 1.0 line height | `displaySmall` |
| Page title (Home, Library, Settings, Equalizer) | 28/700 | 24/700, −0.4 tracking | `headlineLarge` |
| Dialog and pane title | 20/700 | 20/700 | `titleLarge` |
| Section heading | 18/700 | 16/700 | `titleMedium` |
| Row title, nav item, setting title | 15/600 | 14/600 (500 when not emphasised) | `titleSmall` |
| Body, table cells, chips, buttons | 14–16 | 13 | `bodyMedium` / `labelLarge` |
| Secondary (subtitles, artist under title) | 12–13 | 12 | `bodySmall` |
| Meta (times, axis labels, table headers, counts) | 12 | 11–12, tabular figures | `labelSmall` |

Allowed desktop sizes: 11, 12, 13, 14, 16, 20, 24 and the display range.
Sentence case everywhere: no all-caps eyebrows ("PERSONALIZED", "ALBUM") and
no letter-spaced labels. The kind above a display title is 12/600 in
`onSurfaceVariant`.

### 3.2 Spacing and layout

4 px grid.

| Token | Value |
| --- | --- |
| Page gutter | 24 (32 at ≥ 1600) |
| Section gap | 24 |
| Heading to content | 10 |
| Grid and shelf gap | 16 (8 for quick-pick tiles) |
| Row inner gap | 12 |
| Button gap | 8 |
| Top bar | 48 high |
| Now-playing bar | 72 high |
| Rail | 64 wide |
| Side panel (queue, lyrics) | 320 wide, resizable 280–420 |
| Reading width (settings content, dialogs with forms) | max 720 |
| Grid content | fluid, max 1800, left-aligned under the page title |

Width classes for the desktop shell: **narrow** < 760 (rail stays, side panel
overlays), **medium** 760–1199, **wide** ≥ 1200 (side panel docks, EQ
inspector column, two-column player), **huge** ≥ 1600 (gutter 32).

Card grids use auto-fill columns: column count =
`max(2, ((width + 16) / (176 + 16)).floor())`, cards stretch to fill. At 1440
with the rail that is 7 columns of about 172 px. Shelves show exactly one row
of the same card width and scroll with `ShelfScroller`.

### 3.3 Shape

Radius scales with control height (about a quarter of it), so small controls
don't look like pills.

| Use | Phone | Desktop |
| --- | --- | --- |
| Buttons, chips, inputs, segmented controls, select | 12–16 | 8 |
| Row hover and selection fill | 16 | 6 |
| Song art ≤ 48 | 14 | 4 |
| Card art (grids, shelves) | 14 | 6 |
| Hero art (collection header, player) | 14 | 8 |
| Menus, dialogs, tooltips | 24 / default | 12 / 12 / 6 |
| Collection silhouettes | always | cards ≥ 120 and hero only; rows use the rounded square, because a silhouette at 40 px reads as noise |
| Artists, hero play, bar play | circle | circle |

### 3.4 Icons and targets

| Use | Phone | Desktop |
| --- | --- | --- |
| Rail destinations, transport (prev/next) | 24 | 20 |
| Buttons, rows, top bar, bar secondary icons | 20 | 16 |
| Hero play glyph | 24 | 22 in a 48 circle |
| Bar play glyph | 24 | 16 in a 36 circle |
| Empty states | 36 | 32 |
| Icon-button target | 48 | 32 (rail 40) |
| Button height | 44 | primary 36, secondary and text 32 |
| Chip height | 36 | 28 |
| Input height | 48 | 36 |
| Switch | 52 × 32 | 36 × 20 |
| Slider track / thumb | 3 / 20 | 4 / 12 |

32 px targets meet WCAG 2.2 target size (24 px minimum) for a mouse. Touch
modality restores the phone targets (§3.7).

### 3.5 Colour

Roles are unchanged (DESIGN_SYSTEM.md §2). New uses:

| State | Desktop |
| --- | --- |
| Row and card hover | `onSurface` at 6 % |
| Selected row (multi-select) | `onSurface` at 10 % |
| Keyboard focus | 2 px `primary` ring, 2 px offset |
| Playing row | title in `primary` plus the animated bars glyph in the number column |
| Selected chip and segment | filled `onSurface` with `surface` text (no check mark; the fill change is a contrast change, not colour alone) |
| Hero play and hover play | `primary` circle, `onPrimary` glyph |
| Bar play | `onSurface` circle, `surface` glyph (quieter than the page's hero play) |
| Rail and bar background | `surfaceContainerLowest`, so the blurred backdrop reads as the "page" between them |

### 3.6 Motion

Same durations and curves (DESIGN_SYSTEM.md §4). Desktop adds: hover fills
fade in 100 ms, hover play buttons rise 4 px in 140 ms, no press scale on
mouse clicks (it reads as lag at small sizes), side panel slides 220 ms.

### 3.7 Touch on a desktop

When `InputModality` is `touch`, `DesktopTokens.of` returns the
`comfortable` set: rows 64 with 48 art, icon targets 44, chips 36, buttons 44.
Type stays compact. This is a token switch, not a second layout.

## 4. Components

### 4.1 Shell

```
┌────┬──────────────────────────────────────────────┬────────────┐
│ ◉  │ ‹ ›  [⌕ Search songs, albums, artists  Ctrl F]   ⟳        │
│ ⌂  │                                              │  Queue /   │
│ ⌕  │  page content (fluid, gutter 24)             │  Lyrics    │
│ ♫  │                                              │  320       │
│ ✦  │                                              │  (docks at │
│ ── │                                              │   ≥1200)   │
│ ▣  │                                              │            │
│ ▣  │                                              │            │
│ ⫶  │                                              │            │
│ ⚙  │                                              │            │
├────┴──────────────────────────────────────────────┴────────────┤
│ ▣ Title / Artist ♡ │  ⤨  ⏮  ●  ⏭  ⟲   0:42 ━━━━━── 3:44 │ ≡ 🔊 ━━ │
└────────────────────────────────────────────────────────────────┘
```

- **Rail (64):** `labelType: none`, 40 × 40 indicator with radius 8 and a
  3 × 16 `primary` bar on the left edge. Spinning record (32) on top opens the
  player. Then Home, Search, Library, Explore, a divider, and up to five
  **pinned collections** as 40 px rounded-square art (Liked songs first, then
  pins from the Library context menu; hidden at heights < 640). Equalizer and
  Settings at the bottom. Tooltips: "Home  Ctrl+1" and so on.
- **Top bar (48):** back and forward (32 circles on a 28 % black scrim), the
  global search field (§4.6) and page-level actions on the right (Home's
  refresh, Library's sort and view). Pushed pages keep the same bar; their
  title moves into the page content. The wordmark is removed from desktop
  page headers (it remains on the splash and in About).
- **Now-playing bar (72):** three columns `1fr | minmax(420, 560) | 1fr`.
  Left: 48 art, 14/600 title and 12 artist (both links), like. Centre: shuffle,
  previous, play (36), next, repeat on one row; 11 px times and a 4 px
  progress bar that thickens to 6 with a thumb on hover. Right: queue, lyrics,
  output, volume icon and a 96 px slider. All secondary icons 16 in 32
  targets. Compact window (< 760): progress moves to a 2 px line on the top
  edge and the right column keeps only queue and volume.
- **Side panel (320):** tabs Queue, Lyrics, Related as a segmented control;
  rows use the 48 compact row (§4.3).

### 4.2 Page frame

`Page` and `DetailFrame` read `DesktopTokens`: no wordmark, title in the
content at 24/700 (pages) or as the display title (collections), gutter 24,
fluid width. Section rhythm per §3.2.

### 4.3 Rows

| Row | Desktop |
| --- | --- |
| `TrackRow` (lists outside tables: search, panel, home) | 52 high, 40 art (radius 4), 14/600 title, 12 artist, no round play button. Hover: play glyph over the art, like and "…" at the end, duration always shown in 12 tabular. |
| Panel row (queue, lyrics side, up next) | 48 high, 36 art, drag handle on hover |
| Collection row (`ListTile`) | 52, 40 art |
| Settings row | 48, 18 icon, 14 title, 12 subtitle, trailing chevron 16 or a compact switch |
| Menu item | 32, 16 icon, 13 text, shortcut right-aligned in 12 `onSurfaceVariant` |

### 4.4 Track table

Used by album, playlist, Liked songs, Downloads, artist "Popular", search
"Songs" filter and Library song lists at ≥ 1000 px.

| Column | Width | Content |
| --- | --- | --- |
| # | 32, right-aligned | Index; play glyph on hover; bars glyph when playing |
| Title | flex 4 | 40 art, title 14/600, artist 12 (links) |
| Album | flex 3, hidden < 1000 | link, 13 |
| Added | 120, playlists only, hidden < 1200 | relative date, 13 |
| Duration | 56, right | 13 tabular; header shows a clock icon |
| Actions | 72 | like and "…" on hover; download state icon always if downloaded |

Rows 52, hover fill radius 6, header 12/500 in `onSurfaceVariant` with a 1 px
`outlineVariant` rule, sticky under the top bar when scrolled. Column headers
sort playlists (built in DESKTOP_UI U6). Multi-select, drag and context menu
already exist and keep working.

### 4.5 Cards and shelves

- `ArtworkCard`: width from the grid (§3.2), art radius 6, 8 gap, title
  13/600 one line, subtitle 12 one line. Hover: `onSurface` 6 % fill behind
  the whole card with 8 padding, and a 40 `primary` play circle rising at the
  art's bottom right.
- Artists: circle art, same card width.
- Quick picks: 4-column grid (3 below 1000) of 48 px tiles: art flush left,
  13/600 title, a 6 % `onSurface` fill, hover play at the right. Two rows.
- Section heading row: 16/700 title, "Show all" as 12/600 text button on the
  right.

### 4.6 Inputs, chips, buttons, controls

- **Global search field:** 36 high, max 400 wide, 16 glyph, 13 text, a
  "Ctrl F" hint inside on the right. Typing switches to the Search tab and
  drives the same `SearchViewModel`; the Search page hides its own field
  under the flag. Suggestions open as a 12-radius menu under the field.
- **Chips:** 28, 13/500, radius 8, selected inverted (§3.5). Filter rows sit
  on one line and wrap.
- **Buttons:** primary `FilledButton.icon` 36 / 13/600; tonal and text 32.
  Icon-only 32. Hero actions: 48 play circle, then 32 icon buttons (shuffle,
  save, download, "…") with tooltips and no labels.
- **Segmented control** (new, desktop only): 32 high, 2 px inset, radius 8,
  inverted selection. Replaces mode chips in the EQ and tab chips in the side
  panel and player.
- **Select** (new): 32 high button showing the current value and a chevron,
  opening a `MenuAnchor`. Used for EQ presets, sort order and output.
- **Sliders:** 4 px track, 12 px thumb; the wheel adjusts while hovered.
- **Dialogs:** 12 radius, 24 padding, 20/700 title, buttons right-aligned,
  widths 400 (confirm), 480 (picker), 560 (search picker).

## 5. Pages

### 5.1 Home

Order is unchanged (HOME_RECOMMENDATIONS.md owns ranking). Layout:
1. Mood chips row (28) if present.
2. **Quick picks** as the 4 × 2 tile grid (§4.5).
3. Curated and trending mixes become a normal card shelf ("Made for you"):
   square art with the mix title and reason under it. The tonal boxes and
   the all-caps eyebrow go. "Show 2 more" goes; the shelf scrolls.
4. Jump back in, artists and other shelves as card shelves.
Refresh lives in the top bar.

### 5.2 Search

- Input in the top bar (§4.6). The page starts with filter chips.
- Empty query: "Your artists" circle shelf, "Recently played" as 4 compact
  rows in two columns, recent searches as removable chips, browse moods as a
  card grid.
- Results, All filter, at ≥ 1000: Spotify's split. Left (40 %) the top
  result block (art 96, display 28/800 title, kind, play circle on hover);
  right (60 %) the top 4 songs as table rows. Then Artists, Albums, Playlists
  shelves. Songs filter: the full track table.

### 5.3 Library

- Header: title 24 and, on the same line, the filter chips (All, Playlists,
  Albums, Artists, Downloads). Right side of the top bar: a search icon that
  expands into a 240 px field (type-to-filter stays), a sort select (Recent,
  Recently added, Alphabetical, Creator) and a grid/list toggle.
- "Create playlist" and "Shuffle likes" become a "+" icon (tooltip "Create
  playlist") in the header and a shuffle item in the Liked songs context
  menu; the subtitle line goes.
- Grid view: the auto-fill card grid. List view: 52 rows with columns Title,
  Kind, Added, Last played.
- "Made from your listening" is a shelf under the grid in All only.

### 5.4 Collection pages (album, playlist, Liked songs, Downloads, mixes)

```
 ┌─────────┐  Album
 │  192    │  Glass Tides                  ← display 40–64/800
 │  art    │  Nora Vale, 2024, 4 songs, 15 min
 └─────────┘
 (▶48)  ⤨  ＋  ⤓  ⋯                         ← 32 icon buttons, tooltips
 #  Title                     Album          ⏱
 1  ▣ Glass Tides             Glass Tides  3:44
```

- Hero: 192 art (232 at ≥ 1600), gradient from the artwork colour behind the
  top 320 px, kind, display title, meta line with the artist as a link.
- Action row replaces the floating download icon.
- Track table (§4.4). Playlists add Added and the sort headers; owned
  playlists add an "Add songs" text button after the last row.

### 5.5 Artist

- Hero: full-width artwork band 280 high with the name as the display title
  at its bottom left (circle avatar 160 when there is no wide art), followers
  or listener line, then the action row (play, shuffle, follow as a tonal 32
  button, "…").
- "Popular": 5 table rows (10 with "Show more"), two columns at ≥ 1600.
- Albums, Singles, Appears on, Fans also like as shelves.

### 5.6 Explore

- Mode chips (28) in the top bar area, left-aligned under the back/forward.
- Card: art 360 (400 at ≥ 1600), radius 8, centred in the left column.
- Under the art, one row: reason chip, title 20/700, artist 13 link, then an
  action row of 32 icon buttons with tooltips and no labels (Like L, Not for
  me D, Follow, Add to playlist, "…") and a primary "Play full song" 36
  button. The vertical labelled column goes.
- Right column 320 at ≥ 1200: "Up next" as 48 rows, matching the side panel.
- Chevrons up and down at the right edge stay (DESKTOP_UI §3.1).

### 5.7 Full player

- Two columns at ≥ 1000. Left: art up to 480 (scales with height:
  `min(480, height − 320)`), title 24/700, artist 14 link, waveform scrubber
  (40 high), transport (prev/next 20 in 40, play 56 circle), like and "…".
- Right: segmented control Lyrics | Up next | Related, filling the column.
  Lyrics at 20/700 for the current line and 20/600 at 50 % for others. Up
  next uses 48 rows.
- Top: collapse chevron (Esc) left, "Playing from <source>" 12 centred,
  "…" right. The "Now Playing" title goes.

### 5.8 Settings and sub-pages

- Two panes at ≥ 1000 (built). Left category list 220: 36 rows, 16 icons,
  13 text, selected as a 6 % fill plus `primary` icon. Right pane: reading
  width 720, pane title 20/700, settings rows 48 (§4.3).
- Sub-pages (Appearance, Playback, Equalizer, Audio output, Downloads,
  Backup, Hidden music, Desktop) open **in the right pane** with a breadcrumb
  "Settings / Backup" as the pane title. Back returns to the category.
  Equalizer opened from the rail or a shortcut is a full page (§5.9).
- Appearance: theme as a segmented control, colour seed as 32 swatches.
- Backup: one row per action (Export, Import, Reset) with a description and
  a right-aligned 32 button.
- Hidden music: a compact table (Title, Artist, Hidden on, Unhide button on
  hover) with a search field.
- Audio output: device list as 48 radio rows; latency and exclusive mode as
  switches.
- Downloads: location row with "Change" button, quality as a select, storage
  used as one line of text with a 4 px meter.

### 5.9 Equalizer (desktop)

The phone page is a scrolled list of controls. On desktop it becomes a tool
that fits one screen at 1280 × 760 without scrolling.

```
 Equalizer  (on)  [Warm ▾]  [Simple|10 bands|15|31|Parametric]   ⫶Hold to compare  [Save preset] ⋯
 ┌──────────────────────── response graph 200 ───────────────────┐ ┌ Output level ─────┐
 │  +6 ·  ●──●                                                  │ │ Preamp   −3.5 dB  │
 │   0 ─────────●───●───●───●───●──◉──●───●                     │ │ Auto headroom (on)│
 │  −6                                                          │ │ Mono audio   (off)│
 └──125─────────────1k──────────────8k──────────────────────────┘ ├ Tone ──────────────┤
  +3.5 +3.0 +1.5  0.0 0.0 0.0 −1.0 −2.5 −1.5 +0.5                 │ Bass / Treble …   │
   ┃    ┃    ┃    ┃    ┃   ┃    ┃    ┃    ┃    ┃   fader bank 168 ├ Headphones ────────┤
   31   62  125  250  500  1k   2k   4k   8k  16k                  │ HD 600    Change  │
                                                                  ├ Outputs ───────────┤
                                                                  │ Per output   (on) │
                                                                  └────────────────────┘
```

**Toolbar (one row):** page title 24, enable switch, preset select (lists
built-in and saved presets; footer items "Save as…", "Manage presets…",
"Reset to flat"), mode segmented control (Simple, 10 bands, 15, 31,
Parametric), then on the right "Hold to compare" (also hold C), "Save preset"
(tonal 32, shown only when the curve differs from the saved preset) and "…"
(import/export, reset).

**Response graph (200 high, full main width):** dB grid at ±6/±12, frequency
labels 11 px at 125, 1k, 8k (31, 250, 2k, 16k at ≥ 1400). The live spectrum
(`EqSpectrumFeed`) draws behind the curve at 20 % when available.
- Graphic modes: one node per band. Drag vertically; hovering a node shows a
  tooltip "4 kHz  −2.5 dB"; the matching fader highlights.
- Parametric: one node per filter, numbered. Drag x for frequency, y for
  gain, wheel for Q; double-click empty graph adds a peak filter there;
  Delete removes the selected filter.

**Fader bank (graphic modes):** vertical faders, 168 high, 4 px track,
24 × 12 knob with radius 4, a 0 dB tick across each slot, value 12/600 above
and frequency 11 below in tabular figures. Wheel ±0.5 dB while hovered,
↑/↓ ±0.5 and PageUp/PageDown ±3 when focused, ←/→ moves focus to the
next band, double-click or Backspace resets to 0. Simple mode shows 5 wider
faders labelled by range ("Bass 31–62 Hz"). 15 and 31 bands keep one fader
per band; at 31 the knob is 16 wide and labels show every other band
(all on hover). No −/+ buttons.

**Parametric table (replaces the fader bank in Parametric):** 40 px rows,
columns: number, on/off switch, type select (Peak, Low shelf, High shelf,
Low pass, High pass), frequency, gain, Q, delete on hover. Number fields
accept typing and drag-to-scrub horizontally, wheel nudges. Selecting a row
selects its graph node and vice versa. "Add filter" text button and the
AutoEQ import sit under the table.

**Inspector (288, at ≥ 1200; below 1200 it becomes a two-column section
under the main area):** sections Output level (preamp slider with value,
Automatic headroom, Mono audio), Tone (bass, treble and the other tone
sliders, horizontal, value right), Headphone correction (current profile and
"Change", opening the existing AutoEQ search dialog at 560), Outputs
(remember per output, current output name). Section titles 13/700,
rows 32, divided by 1 px `outlineVariant` rules (the one place rules are
used: they separate independent tools in a dense column).

**Status:** "Now streaming: …" and the engine status move into a 12 px line
under the graph on the left, with the hint "Scroll to adjust, double-click to
reset" on the right.

The Presets page becomes the "Manage presets…" dialog (480): a list with
rename, duplicate and delete on hover, and per-output assignment.

## 6. Building blocks

- `DesktopTokens` (`lib/core/theme/desktop_tokens.dart`, new `part`):
  `ThemeExtension` with the tables in §3 and a `comfortable` variant.
  `DesktopTokens.of(context)` returns phone values when absent.
- `stillwaveTheme(brightness, pointer:, compact:)`: when `compact`, installs
  the extension and overrides `textTheme`, `filledButtonTheme`,
  `textButtonTheme`, `iconButtonTheme`, `chipTheme`, `inputDecorationTheme`,
  `listTileTheme`, `sliderTheme`, `switchTheme`, `navigationRailTheme`,
  `tooltipTheme`, `menuTheme`, `dialogTheme` and
  `visualDensity: VisualDensity.compact`. Most widgets then shrink with no
  code change.
- New shared widgets in `lib/presentation/desktop/`: `SegmentedTabs`,
  `SelectButton`, `TrackTable` (extracted from today's collection table),
  `DesktopTopBar`, `GlobalSearchField`, `EqFaderBank`, `EqGraphEditor`,
  `EqParametricTable`. Phone widgets are not forked: `TrackRow`,
  `ArtworkCard`, `SectionTitle`, `Page` and `DetailFrame` read the tokens.
- `DESIGN_SYSTEM.md` gains a §9 "Desktop scale" that points here and lists
  the token deltas, so the phone rules stay the default.

## 7. Flag

`desktopCompact`: Windows only, starts at `preview`, joins the Windows-only
list in `test/platform_features_test.dart`. It depends on `desktopShell`.
`MaterialApp` passes `compact: Features.current.has(Feature.desktopCompact)`.

## 8. Phases

Each phase ends with `flutter analyze`, the full suite, desktop captures at
1440 × 900, 1280 × 760, 1000 × 800 and 520 × 800, and unchanged phone
captures at 390 × 844 with the flag off.

### C0. Tokens and theme (1–2 days)
- `DesktopTokens`, `compact` theme, the flag, DESIGN_SYSTEM.md §9.
- Tests: token lookup falls back to phone values without the extension;
  `comfortable` is returned under touch modality; the phone theme is
  unchanged (compare `ThemeData` fields).

### C1. Shell (2–3 days)
- Icon-only 64 rail with tooltips and shortcut hints; Equalizer and Settings
  icon-only. Pinned collections (pin/unpin from context menus, persisted in
  the snapshot as `pinned`, backward compatible).
- `DesktopTopBar` with back/forward and the global search field; wordmark
  removed from desktop headers.
- Now-playing bar at 72; side panel 320 with `SegmentedTabs`.
- Tests: no `Text` labels in the rail; rail width 64; every rail and bar
  icon button has a tooltip; typing in the top bar field switches to Search
  and updates the query; bar height 72.

### C2. Rows, cards, sections (2–3 days)
- `TrackRow`, collection rows, `ArtworkCard`, quick-pick tiles,
  `SectionTitle`, chips, auto-fill grid helper, `ShelfScroller` card widths.
- Tests: row heights 52 under the flag and 64/82 without; grid column count
  at 1440 and 1000; hover play appears on a card with a mouse.

### C3. Equalizer (4–5 days)
- Toolbar, `SelectButton` presets, `SegmentedTabs` modes, `EqGraphEditor`,
  `EqFaderBank`, `EqParametricTable`, inspector, Manage presets dialog.
- Tests: wheel over a fader changes it by 0.5 dB; ↑/PageUp/Backspace on a
  focused fader; dragging a graph node changes the same band; in Parametric,
  selecting a table row selects its node; the page fits 1280 × 760 without
  a vertical scroll (no `Scrollable` with extent beyond the viewport); the
  phone EQ is unchanged.

### C4. Home, Search, Library (3–4 days)
- §5.1–5.3: quick-pick grid, mixes as a shelf, Search split results and top
  bar input, Library toolbar with sort and grid/list toggle.
- Tests: no all-caps eyebrow text on Home; Search top result and song rows
  sit side by side at 1440; Library sort select changes the order.

### C5. Collection and artist pages (2–3 days)
- Hero with display title and action row, `TrackTable` everywhere songs are
  listed at ≥ 1000, artist hero and Popular table.
- Tests: album hero shows play, shuffle, save, download and more with
  tooltips; table columns hide at 1000 and 1200 as specified.

### C6. Player and Explore (2–3 days)
- §5.6–5.7: compact Explore with the horizontal action row and 320 up-next;
  player two columns with the segmented right column.
- Tests: Explore action buttons have tooltips and no labels; player right
  column switches between Lyrics, Up next and Related.

### C7. Settings, sub-pages and dialogs (2–3 days)
- Compact two-pane list, sub-pages in the right pane with breadcrumb,
  Appearance, Backup, Hidden music, Audio output and Downloads layouts,
  dialog and menu density.
- Tests: opening Backup from Settings keeps the category list visible;
  breadcrumb back returns to the category.

Then move `desktopCompact` to `stable` on Windows after a manual pass on a
1366 × 768 laptop, a 1920 × 1080 monitor at 125 % scaling and a 2560 × 1440
monitor.

Total: about 18–26 working days.

## 9. Decisions to confirm

1. The wordmark leaves desktop page headers (kept on splash and About).
2. Pinned collections in the rail (C1). Drop them if the rail should stay
   navigation only.
3. Search input lives in the top bar on every page; the Search tab becomes
   the results page.
4. Collection silhouettes only at card and hero size; rows use the rounded
   square.
5. Selected chips and segments use an inverted fill without a check mark on
   desktop.

## 10. Risks

- **Shared widget drift.** `TrackRow` and `ArtworkCard` serve both layouts.
  Reading tokens keeps one code path; phone captures catch regressions.
- **Small text on high-DPI.** 11 and 12 px are fine at 100–150 % Windows
  scaling, which Flutter applies. Large text settings still scale them; rows
  use `Expanded` and ellipsis.
- **EQ fit.** At 1000 × 700 the inspector moves below and the page scrolls;
  that is accepted. The fit test runs at 1280 × 760.
- **Touchscreens.** The comfortable token set is the only touch fallback; a
  touch session on a Surface is part of the manual pass.

## 11. Audit of the remaining pages (December 2026)

After C0–C7 landed, every page, panel, menu and dialog that the first pass
did not cover was captured with the flag on at 1440 × 900 (dark, plus a light
spot check) and compared with §2–§4. Findings are grouped by area; each has a
plan and lands in one of the phases in §12.

### 11.1 Shell consistency

| Finding | Plan |
| --- | --- |
| "Section" pages (`PlaylistList`, Liked Songs, Recently played and other grouped collections: `DetailFrame(section: true)`) skip the top bar. They have no back, forward or search, and the title sits 20 px from the window top. | `DetailFrame` gives section pages the same `DesktopTopBar` and 24/700 title as other pages in compact. `section` then only changes the content, not the chrome. |
| The rail keeps Home selected under every pushed page. The Equalizer and Settings rail buttons never show as selected. | `_DetailRoute` carries an optional `RailDestination` tag. `CompactRail` reads the top route and highlights Equalizer or Settings. The tab stays selected for collection pages (Spotify behaviour). |
| Muted 12 px text sits on the artwork backdrop. Where the artwork is light (Backup, Playback, Queue, Presets), subtitles and notes fall well under 4.5 : 1. | Tool pages (Settings and sub-pages, Equalizer, Presets, Queue, Hidden music, Devices) draw on `surface`, without the artwork backdrop. Hero pages keep the backdrop behind a `surface` scrim at 72 %. |
| Empty states are centred in the full content width, so they float far from the header on wide windows (Downloads, Hidden music). | Compact `EmptyView` is left-aligned under the page header, 560 max width, 32 px icon, 16/700 title. |

### 11.2 Side panel (now playing, queue, lyrics)

- **Seen:** one scrolling column of filled 16 px-radius cards (About the
  artist, Credits, Queue, Lyrics), against the flat rule. The queue button
  opens the same "Now playing" panel scrolled down, and the title still says
  "Now playing". Lyrics are a 420 px tall coloured card. Queue rows have no
  drag handle or hover actions.
- **Plan:** a 320 px panel whose header is `SegmentedTabs` (Now playing,
  Queue, Lyrics) bound to `DesktopPanel`, so each bar button opens its own
  tab.
  - **Now playing:** 288 px art, title 16/700, artist link, like, then flat
    sections (About the artist, Credits) with 1 px dividers.
  - **Queue:** the current row, then "Next from {source}" as 52 px compact
    rows with a hover drag handle on the left and a … menu, and the autoplay
    switch at the end. Shuffle, Save as playlist and Clear are 32 px icon
    buttons in the tab header.
  - **Lyrics:** plain synced text at 16/600. The current line is
    `onSurface`, the others are at 50 %, and the view auto-scrolls unless the
    user scrolls. No card. The empty state is one muted line.

### 11.3 Full player (`NowPlaying`)

- **Seen:** phone scale throughout.
  - **Chrome:** a centred "Now Playing" title, a 68 px pink play button and a
    56 px waveform seek bar.
  - **Layout:** 340 px art with large dead gaps, "Lyrics aren't available"
    alone in the middle of the right column, and "Up next" with
    "View queue (14)" 400 px away from its list.
- **Plan (§5.7 made concrete):** two columns, 1280 max, 48 px top row.
  - **Header:** collapse chevron, "Playing from {source}" at 12 px, and a …
    menu on the right.
  - **Left column:** art `min(480, height − 320)`, title 24/700, artist
    13/600 link, then like and … on one line. A slim 4 px seek bar with 11 px
    times. Transport at 32 px icons around a 48 px `onSurface` play circle.
  - **Right column:** `SegmentedTabs` (Lyrics, Up next, Related) filling the
    height, with the same row and lyrics components as the side panel.
  - **Keys:** Esc closes, L shows lyrics, Q shows the queue.

### 11.4 Queue page (`QueuePage`)

- **Seen:** 44 px phone rows. The drag handles and … sit about 1,200 px
  from the titles. "Save as playlist" and "Shuffle" are tonal pills.
- **Plan:** at ≥ 1000 px the bar's queue button and "View queue" open the
  side panel's Queue tab instead of pushing this page. Below that the page
  stays, rendered as a numbered track table (#, Title, Album, time) with a
  hover drag handle in the # column. Its actions are icon buttons in the top
  bar.

### 11.5 Collections

| Page | Seen | Plan |
| --- | --- | --- |
| Downloads, Offline library | Heading twice ("Downloads" then "Your downloads"), a bare path line, empty state centred in 1,350 px. | Light hero: 24/700 title, meta "N tracks · 1.2 GB · Music/Stillwave", Open folder and Play buttons. Numbered table with a status column (progress ring, size). Left-aligned empty state. |
| Playlists (`PlaylistList`) | 82 px rows with silhouette art, play buttons at the far right edge, a pink "Create playlist" pill under the list. | Card grid (`gridColumns`, hover play) like Library, or a table (Title, Songs, Length, Updated) behind the grid/list toggle. Create playlist is a "+" top bar action. |
| Liked Songs | Good numbered table, but no hero; the title is small and under the window edge (section page). | Collection hero (192 px heart artwork, "Playlist · N songs · length") and the shared action row. |
| Grouped collections (Recently played) | Day groups as section titles on a section page. | Top bar (11.1); day headers 13/700 muted, sticky. |

### 11.6 Search

- **Results:**
  - **Seen:** the top result and its songs are stacked vertically. "In your
    library" uses 44 px `ListTile`s without art. "See all" sits far right on
    every section.
  - **Plan:** at ≥ 1000 px the top result card takes 40 % on the left, with
    the top 4 songs as compact rows on the right. Artists, albums and
    playlists become `AdaptiveShelf` rows of `ArtworkCard`s, with circles
    for artists. Library matches use `TrackRow` and the compact collection
    row. "Show all" goes next to the section title.
- **Empty query:** recents as a 2-column grid of 56 px tiles, then
  "Browse all" mood tiles as a colour card grid (`gridColumns`,
  `minCard` 200, 96 px high).
- **Mood page:**
  - **Seen:** the error is a full-width filled banner.
  - **Plan:** an inline compact `EmptyView` with Retry. When loaded, playlist
    shelves and a card grid.

### 11.7 Settings and sub-pages

- **Seen:**
  - **Controls:** phone `ListTile`s in a 760 px column. Selection check
    marks sit 650 px from their labels, and switches are 52 × 32.
  - **Spacing:** groups have no dividers, and the gap between "Streaming
    quality" and "Playback" is too tight.
  - **Copy and pages:** Backup shows an Android-only sentence on Windows and
    an expansion row whose trailing icon renders as an empty box. Status is a
    list of links to recovery pages. Presets is a plain list of names.
- **Plan:**
  - **`SettingsRow` component:** label 13/500 and an optional description
    12 muted on the left, the control on the right (`CompactSwitch`,
    `SelectButton` or `SegmentedTabs`), min height 48. Groups get a 16/700
    title, 24 above and a 1 px divider between groups.
  - **Choices become controls:** theme becomes `SegmentedTabs`
    (System, Light, Dark); streaming quality becomes a `SelectButton` with
    descriptions in the menu; downloads quality and folder become a
    `SelectButton` and a path field with a Change… button.
  - **Sub-pages open in the right pane** of the existing two-pane Settings,
    with a breadcrumb ("Settings › Appearance"). Alt+← goes back to the list
    (the C7 leftover).
  - **Backup:** Android copy behind `Features`, stats as four inline
    figures, "Copy and paste instead" as a text button that opens a dialog.
  - **Presets:** becomes the "Manage presets…" dialog (480 px), one row per
    preset with a 64 × 24 response sparkline, rename and delete. Built-ins
    are listed but locked.
  - **Hidden music:** two tables (Songs, Artists) with a Restore button per
    row, and a left-aligned empty state.
  - **Audio output:** one list shared with the bar's output dialog. Rows are
    40 px with the device icon, name and a check on the right, next to the
    label (not at the far edge).
  - **System status:** stays, as `SettingsRow`s with status dots.

### 11.8 Menus and dialogs

- **Track menu:**
  - **Seen:** 11 flat items, no icons, groups or shortcut hints, and a heavy
    light outline.
  - **Plan:** a `DesktopMenu` on `MenuAnchor`, 240 px wide with 32 px rows,
    16 px icons, a 1 px `outlineVariant` border and radius 8. It has groups
    split by dividers:
    1. Play now, Play next, Add to queue.
    2. Add to playlist ▸ (a submenu with "New playlist…" and the playlists),
       Like.
    3. Go to artist, Go to album, Start radio.
    4. Not interested, Don't recommend this artist.
    5. Download.

    Shortcut hints are right-aligned where a key exists (Enter, Ctrl+L).
    Collection menus get the same treatment (Play, Shuffle, Pin to sidebar,
    Download, Remove).
- **Add to playlist dialog:**
  - **Seen:** a 480 px dialog of text rows.
  - **Plan:** the submenu is the default. The dialog stays for keyboard and
    long lists: a search field, rows with 32 px art and a count, Enter to
    add.
- **Other dialogs:**
  - **Seen:** the name, save preset, import/export, AutoEQ search and
    What's new dialogs are default M3 dialogs at the compact theme's type.
  - **Plan:** a `DesktopDialog` scaffold with widths of 400 (confirm and
    name) or 560 (lists, import), an 18/700 title, 24 px padding, actions
    right-aligned with a 32 px primary `FilledButton`, Enter to accept and
    Esc to cancel.
- **Snackbars:** floating, 360 px, bottom-left above the bar, with
  Undo where an action is reversible.

### 11.9 Intro, onboarding and splash

- **Seen:** a 760 × 800 centred card with large empty space. The compact
  theme shrinks the CTA to a 28 px full-width pill, which reads as broken.
- **Plan:** onboarding renders with the comfortable token set (40 px CTA,
  fixed 280 px width) inside a two-column card at ≥ 1000 px:
  - **Left:** wordmark, headline and the three value lines.
  - **Right:** the artwork collage.
  - **Taste picker:** artist circles in a `gridColumns(minCard: 120)` grid
    with a 36 px search field. Setup progress stays one column.

### 11.10 Explore and artist leftovers

- **Explore (§5.6):**
  - **Actions:** 32 px icon buttons in a row under the art, with tooltips
    and key hints (L like, F follow, S save, M more).
  - **Layout:** filter chips at the gutter under the top bar, art 360–400,
    progress bar under the art, and the 320 px Up next list top-aligned with
    the card.
- **Artist:** Popular is 5 rows with "Show more" (up to 10). Then shelves
  for Albums, Singles and Fans also like (circle cards), and Follow in the
  hero action row.

## 12. Phases for the remaining pages

Same exit checks as §8, plus light-theme captures of every page touched.

| Phase | Scope | Size |
| --- | --- | --- |
| C8 Shell consistency | 11.1: top bar on section pages, rail selection for pushed tool pages, plain surface on tool pages and scrim on hero pages, compact `EmptyView`. | 1–2 days |
| C9 Side panel | 11.2 and 11.4: tabbed panel, Queue tab with drag and actions, Lyrics tab; queue button and "View queue" open the panel on wide windows. | 2–3 days |
| C10 Full player | 11.3. | 2–3 days |
| C11 Settings | 11.7: `SettingsRow`, sub-pages in the right pane with breadcrumb, Presets dialog, Backup, Hidden music, Audio output, Status. | 3 days |
| C12 Menus and dialogs | 11.8: `DesktopMenu` with groups, icons, submenu and hints; `DesktopDialog`; playlist picker; snackbars. | 2 days |
| C13 Collections and search | 11.5, 11.6 and the artist part of 11.10. | 3 days |
| C14 Onboarding and Explore | 11.9 and the Explore part of 11.10. | 1–2 days |

Total: about 14–18 working days. Tests per phase:

- **C8:** a section page has a top bar; the rail highlights Settings on
  the Settings page.
- **C9:** each bar button selects its panel tab; a drag reorders the queue.
- **C10:** the player fits 1280 × 760 with no overflow; Esc closes it.
- **C11:** a sub-page opens in the right pane and the breadcrumb returns.
- **C12:** the track menu has dividers and the playlist submenu adds a
  song.
- **C13:** search shows the top result beside the songs at 1440 px.
- **C14:** the intro CTA is 40 px high.

### 12.1 Decisions to confirm

1. On windows ≥ 1000 px the queue lives only in the side panel; `QueuePage`
   remains for narrow windows.
2. Equalizer presets move from a page to a "Manage presets…" dialog.
3. Tool pages (Settings, Equalizer, Queue and similar) drop the artwork
   backdrop for plain `surface`.
4. Onboarding uses the comfortable scale rather than compact.
5. The full player keeps its own transport and hides the bottom bar while
   open (today's behaviour), instead of sharing the bar.

## 13. Status of C8–C14

All of C8–C14 is built behind `desktopCompact` (tests in
`test/desktop_compact_test.dart`), with these notes:

- **Menus:** grouped with icons and the playlist submenu. The only shortcut
  hint is Enter on "Play now"; Ctrl+L likes the current song, not the row, so
  it is not shown on rows.
- **Dialogs:** `AppDialog` renders a `DesktopDialog` on the compact desktop
  and an `AlertDialog` elsewhere; every dialog in the app uses it.
- **Equalizer presets:** the dialog draws each preset's band curve as a
  64 × 24 outline.
- **Player:** the wide player's right column has Lyrics, Up next and Related.
  Related lists the songs the session already learned for the current song
  and says so while it has none. The L and Q keys are not added; the bar's
  Ctrl+Y and Ctrl+Q already open those panel tabs.
- **Side panel:** queue rows have a grab handle on the left.
- **Collections:** Liked Songs has the collection hero. Downloads and Offline
  library have a Size column. Playlists, Hidden music and Audio output stay
  dense lists (52 px rows), not tables or grids.
- **Search:** recent searches use two columns and the mood tiles fill the
  width in 200 px columns. The Mood page error is an inline message with Retry.
- **Onboarding:** a two-column card at ≥ 1000 px (artwork wall and steps)
  with 44 px buttons.
