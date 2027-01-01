# ZORA Studio — design system

ARIA's visual language is **ZORA Studio**: the [ZORA](#zora-baseline)
signature system adapted for a music product. It is the default for every
current and future screen. If a rule here conflicts with a screen, fix the
screen. If a screen needs something new, add it here and to the tokens first,
then use it.

**Read this before any UI change.** The companion files in this folder:

| File | What it holds |
| --- | --- |
| [DESIGN_TOKENS.json](DESIGN_TOKENS.json) | Canonical Studio tokens plus ARIA's documented overrides |
| [COMPONENT_CATALOG.md](COMPONENT_CATALOG.md) | Every shared widget, its contract and states. Reuse before creating |
| [SCREEN_INVENTORY.md](SCREEN_INVENTORY.md) | Every screen, sheet and overlay with source location and migration status |
| [SCREEN_SPECIFICATIONS.md](SCREEN_SPECIFICATIONS.md) | Per-screen layout, states, responsiveness and acceptance checks |
| [MOTION_SYSTEM.md](MOTION_SYSTEM.md) | Durations, curves, primitives and reduced motion |
| [PLATFORM_ADAPTATIONS.md](PLATFORM_ADAPTATIONS.md) | Phone, desktop compact, wide/TV, macOS specifics |
| [ACCESSIBILITY.md](ACCESSIBILITY.md) | Contrast table, targets, semantics, text scaling |
| [DESIGN_DECISIONS.md](DESIGN_DECISIONS.md) | Dated decisions and every override of the Studio baseline |
| [MIGRATION_STATUS.md](MIGRATION_STATUS.md) | What was migrated, how it was verified, what is deferred |

Code: `lib/core/theme/studio_tokens.dart` (raw values, `StudioColors`,
`Space`, `Radii`, `StudioMotion`, `StudioFonts`), `lib/core/theme/app_theme.dart`
(the `ThemeData` adapter), `lib/core/theme/desktop_tokens.dart` (compact
desktop scale), `lib/core/motion/app_motion.dart` (motion primitives),
`lib/presentation/widgets/common_widgets.dart` (shared widgets).

## 1. Principles

1. **Monochrome shell, artwork-led colour.** Black dominates Obsidian,
   near-white dominates Ivory. Album artwork supplies nearly all of the
   colour. The tab shell (Home, Search, Library, Settings, lists, tools) sits
   on the plain canvas; only the player, album and playlist headers and the
   Explore feed carry artwork ambience.
2. **Fill is for actions.** Filled shapes are buttons, chips, inputs and a
   few quiet surfaces (Quick picks tiles, status strips, the mini player).
   No card around every block, no nested containers, no card per track row.
3. **One geometry.** 8 compact, 12 controls, 16 cards and artwork, 24 sheets
   and dialogs, circles for artists and round transport buttons. Not every
   control is a pill.
4. **Tokens, never literals.** Colours come from `ColorScheme` and
   `context.studio`, type from `TextTheme`, sizes from `Space`, `Radii`,
   `DesktopTokens`. The only raw values live in `studio_tokens.dart` and
   `app_theme.dart` (see §8 for documented content exceptions).
5. **Purposeful motion.** 100/180/250/350 ms, eased, skippable under reduced
   motion. Nothing waits on an animation.
6. **Handle incomplete data.** Missing artwork, subtitle, duration or id
   renders a tidy row (`ArtworkPlaceholder`, kind as subtitle), never a gap.
7. **Accessible by default.** WCAG 2.2 AA contrast, 48 dp targets (44 minimum
   inside dense rows), tooltips on icon-only buttons, state never carried by
   colour alone.

## 2. Foundations

### Colour

Two independently designed themes. Use roles, not shades.

| Role | Obsidian (dark) | Ivory (light) | Access |
| --- | --- | --- | --- |
| Canvas | `#080808` | `#F3F4F2` | `scheme.surface`, `studio.canvas` |
| Surface | `#121212` | `#FFFFFF` | `scheme.surfaceContainerLow`, `studio.surface` |
| Surface elevated | `#181818` | `#FAFAFA` | `scheme.surfaceContainer`, `studio.surfaceElevated` |
| Surface interactive | `#242424` | `#E9EBE8` | `scheme.surfaceContainerHigh`, `secondaryContainer`, `studio.surfaceInteractive` |
| Foreground | `#F5F5F5` | `#161616` | `scheme.onSurface`, `studio.foreground` |
| Secondary foreground | `#A3A3A3` | `#545B55` | `scheme.onSurfaceVariant`, `studio.foregroundSecondary` |
| Muted foreground | `#8A8A8A` | `#616760` | `studio.foregroundMuted` |
| Subtle border | `#292929` | `#D8DBD6` | `scheme.outlineVariant`, `studio.border` |
| Strong border | `#737373` | `#828981` | `scheme.outline`, `studio.borderStrong` |
| Primary action | `#F5F5F5` | `#161616` | `scheme.primary`, `studio.action` |
| On primary action | `#080808` | `#FFFFFF` | `scheme.onPrimary`, `studio.onAction` |
| Negative (text-safe) | `#F08A82` | `#B8352E` | `scheme.error`, `studio.negative` |
| Positive (foreground, D6) / warning / info | `#F5F5F5` / `#E8B04F` / `#8FB3D9` | `#161616` / `#8A5B00` / `#3B5B7E` | `studio.positive` … |

- `scheme.primary` is ink/paper, never a hue. Selected, playing and liked
  states use the foreground plus a shape change (filled glyph, dot, weight,
  surface fill).
- `scheme.secondary` is the secondary foreground (grey). Never use it as a
  "selected" accent.
- **Artwork ambience** (`studio.artworkAmbience`, the *Artwork ambience*
  preference, persisted as `dynamicTheme`): when on, `TrackBackdrop` washes a
  blurred cover behind the player and album/playlist headers under a heavy
  canvas gradient. Off, every surface is canvas. Artwork never reseeds
  `ColorScheme`. `studio.ambient` carries the extracted colour for subtle
  washes such as the curated card (mixed 80 % toward the surface).
- ARIA has no brand hue (D6). `StudioPalette.brand` is the ink `#080808`,
  used only as the Android widget's fallback seed.
- Text over artwork always sits on a scrim or the backdrop gradient.

### Typography

Manrope for editorial headings, Inter for everything else, Space Grotesk for
the wordmark only (`Brand`). All three are bundled in `assets/fonts/` under
the SIL OFL (`THIRD_PARTY_NOTICES.md`); no runtime downloads. Fallbacks
(`StudioFonts.fallback`): Noto Sans, Noto Sans Bengali, Roboto, SF Pro Text,
Segoe UI, so non-Latin scripts render with platform faces.

| Role | Size / line | Family | Theme slot | Typical use |
| --- | --- | --- | --- | --- |
| Display | 48/56 | Manrope 700 | `displayLarge` | Reserved for hero moments |
| H1 | 36/44 | Manrope 700 | `displayMedium` | Wide collection titles |
| H2 | 28/36 | Manrope 700 | `displaySmall`, `headlineLarge` | Page titles, Now Playing title |
| H3 | 22/30 | Manrope 700 | `headlineMedium`, `headlineSmall` | Dialog titles, lyrics |
| Title | 18/26 | Manrope 700 | `titleLarge` | Section headings (`SectionTitle`), card titles |
| Body | 16/24 | Inter 400 | `bodyLarge` | Body copy, artist line on the player |
| Row | 15/22 | Inter 500 (600 current) | `bodyLarge` at 15 | Song row titles |
| Secondary | 14/20 | Inter 400 | `bodyMedium` | Supporting text |
| Row subtitle | 13/18 | Inter 400 | `listTileTheme.subtitleTextStyle` | Row subtitles |
| Label | 12/16 | Inter 500–600 | `labelMedium`, `labelSmall`, `bodySmall` | Metadata, nav labels |
| Strong UI | 14–16 | Inter 600 | `titleSmall`, `titleMedium`, `labelLarge` | Buttons, row titles in tiles |

- `labelSmall` uses tabular figures: timestamps, durations, counts.
- Do not shrink text to fit; use `maxLines` + ellipsis and let rows grow.
- Compact desktop sizes come from `DesktopTokens` (§9); families are the same.

### Spacing and layout

- Four-unit rhythm: `Space.s4 … s96` (4, 8, 12, 16, 20, 24, 32, 40, 48, 64,
  80, 96).
- Page gutter 16 on phones (`PageGutter.phone`), 24 on the compact desktop.
- **Edge-to-edge rows.** A row that scrolls sideways (shelf, carousel,
  chip row) runs the full width of the page, and the gutter is padding
  *inside* it: at rest the first item lines up with the titles, and when
  it scrolls the gutter goes with it, so cards leave at the real screen
  edge and are never cut at the gutter line. A page with such rows asks
  its frame for this (`Page(edgeToEdge: true)`, `DetailFrame(edgeToEdge:
  true)`): the frame then adds no side padding and hands the page its
  gutter (`FrameGutter`: 16 on phones, 24 on the compact desktop). The
  page pads only top and bottom (`pageListInsets`/`pageListPadding`),
  wraps its scroll view in `GutterScope`, and passes its children through
  `guttered(...)`: ordinary blocks get the gutter as padding (`Gutter`),
  `EdgeToEdge` widgets (`AdaptiveShelf`, `ChipWrap`, `HomeTrackStrip`,
  `QuickPickGrid`, `EqModePicker`, …) take it inside their scroll view with
  `PageGutter.scrollPadding`. A one-off row uses `Bleed`. Never wrap a
  sideways row in padding (D14). Edge to edge today: Home, Search and its
  mood pages, Library, the Equalizer, onboarding's genre row and Explore's
  mode row. `test/edge_to_edge_test.dart` checks Home, Search and Library
  as Android, iOS, Windows and macOS (phone, foldable and desktop window
  sizes) and the Equalizer.
- Vertical rhythm: 4–8 heading → content, 32 between Home sections, 16–24
  between settings groups, 24 after the last block.
- Content max width 1120 (`contentWidth`); wide layout (rail, two columns)
  from 760.
- Horizontal strips have a fixed height; never nest unbounded scrollables.

### Shape

| Use | Radius |
| --- | --- |
| Compact: small row art (≤ 56), tooltips, tags | `Radii.compact` 8 |
| Controls: buttons, inputs, chips, menus, row press areas, mid art (≤ 120) | `Radii.control` 12 |
| Cards and artwork (> 120), curated card, mini player | `Radii.card` 16 |
| Bottom sheets, phone dialogs | `Radii.sheet` 24 |
| Artists, round transport buttons, row play button | circle |

Artwork radius follows size through `artworkRadius(size)`. Collection art is
clipped by `collectionArtworkFrame`: artists are circles, everything else a
rounded square.

### Iconography

- Phosphor **light** SVGs in `assets/icons/phosphor/light/`, drawn by
  `PhosphorAssetIcon` (or `.fromMaterialIcon`, which maps a Material icon to
  a Phosphor file). Never `Icon(Icons.x)` directly.
- Filled glyphs mark selection and the primary playback actions:
  `house-fill`, `magnifying-glass-bold`, `music-notes-fill`, `sparkle-fill`
  for the selected tab, `heart-fill`, `bookmark-simple-fill`, `play-fill`,
  `pause-fill`.
- Sizes: 24 default, 20 inside buttons, 16–18 inline, 36 empty states.
- Icon-only buttons always set `tooltip`.

### Elevation

Flat. No `elevation`, no `BoxShadow`. Depth comes from the surface ladder
(canvas → surface → elevated → interactive) and the 1 px subtle border on
floating surfaces (mini player, menus, status strips). No backdrop blur on
chrome, with one exception: the phone mini player floats over the page as
frosted glass with a soft shadow (DESIGN_DECISIONS D8).

## 3. Components

The full contracts are in [COMPONENT_CATALOG.md](COMPONENT_CATALOG.md).

### Buttons
| Role | Widget | Look |
| --- | --- | --- |
| Primary action of a group | `FilledButton.icon` / `IconButton.filled` | Ink (Ivory) or paper (Obsidian), on-action glyph |
| Secondary beside it | `FilledButton.tonalIcon` / `IconButton.filledTonal` | Interactive surface, foreground text |
| Tertiary / inline | `TextButton(.icon)` | Foreground text, no fill |
| Icon only | `IconButton` | 48 dp, secondary glyph, tooltip |
| Destructive confirm | `showConfirmDialog(destructive: true)`: ink `FilledButton` beside a tonal Cancel, `negative` glyph in the badge | Label names the action ("Delete playlist", not "OK") |

- One primary per group. No `OutlinedButton` in new code (the theme keeps a
  quiet bordered fallback).
- Do not pass a `shape` or colours to theme buttons; use the theme.
- State toggles keep the same button and swap icon and label (Follow →
  Following with `bookmark-simple-fill`).
- Inside a compact block use `_cardButton` (40 high, 14 padding).

### Lists and rows
- **Song row:** `TrackRow` — 56 art (`Radii.compact`), title 15/22, "By
  artist" 13/18, optional download, `_RowPlayButton`. The current song gets a
  surface fill, a waveform glyph and a 600 title; the playing song's button
  becomes an ink pause. Long-press opens track actions.
- **Collection row:** `ListTile` with 48 art in `collectionArtworkFrame`,
  `Kind · detail` subtitle.
- **Artwork card:** `ArtworkCard` (grids and shelves); title `titleSmall`
  500, subtitle 13 secondary.
- **Quick pick tile:** neutral `studio.surface`, 12 radius, 44 art.

### Sections
`SectionTitle` (or `SectionHeading` with a View all action) + content + 32.
Previews cap their length and link to the full list.

### Chips and filters
`ChoiceChip` for single selection, `ActionChip` for one-shot actions. A
selected chip inverts to the action colour and shows a check.

### Inputs
Theme `TextField`: interactive fill, 12 radius, 1.5 px foreground border on
focus, negative border on error, leading Phosphor icon, clear button when
non-empty.

### Page frame
- Tab pages: `Page(title:, child:)`. Pushed pages: `DetailFrame` (pass
  `backdropSong` only for album/playlist headers). Settings-style pages use
  `section`/`narrow`.
- `SessionView(aspects: ...)` with only the aspects shown.
- States: `EmptyView`, centred `CircularProgressIndicator`, error `EmptyView`
  or `StatePanel` with a recovery action. Inline notices use `Surface`.
- Feedback: floating `SnackBar` (ink on canvas). Dialogs: always `AppDialog`
  through `showAppDialog` / `showConfirmDialog` (never `AlertDialog` or a raw
  `showDialog`); see the catalog for anatomy and action layout. Pickers: modal bottom sheet (24 radius, drag handle).

### Featured block ("Top result")
Flat artwork-led row: 96 art, `titleLarge` title, `Kind · detail`, compact
primary + at most one tonal button. No fill, no border.

## 4. Motion
See [MOTION_SYSTEM.md](MOTION_SYSTEM.md). Durations come from
`motionDuration(context, StudioMotion.x)`: `press` 100, `state` 180,
`navigation` 250, `player` 350. Curves: `StudioMotion.enter`, `.exit`,
`.standard`. Primitives: `Entrance`, `MotionSwitcher`, `TransportIcon`,
`AnimatedTabStack`, `_PressMotion`, `PressScale`, `ToggleGlyph`, and for
lists `RevealScope` + `Reveal`/`revealed` (opening cascade) and
`ScrollParallax` (collection headers).

## 5. Interaction and accessibility
See [ACCESSIBILITY.md](ACCESSIBILITY.md). Targets 48 dp (44 minimum in dense
rows); selected, liked, playing and toggled states change shape as well as
colour; long-press is never the only path; swipe removals offer Undo; large
text reflows (`Wrap`, `Expanded`, ellipsis); offline is a first-class state.

## 6. Voice
Short, plain, sentence case. Name the object ("Remove from recently
opened"). Counts read `51 songs`. No exclamation marks. No uppercase badges.

## 7. Checklist before you finish a UI change
- [ ] Reused `TrackRow`, `ArtworkCard`, `SectionTitle`, `EmptyView`, `Page`,
      `DetailFrame`, `ArtworkPlaceholder`, `ToggleGlyph`.
- [ ] Sideways rows run edge to edge: the page uses `PageGutter` and
      `guttered`, and the row is `EdgeToEdge` with the gutter inside it.
- [ ] Only theme roles, `Space`, `Radii`, `StudioMotion`; no raw colours or
      font sizes in feature code.
- [ ] One primary button per group; tonal for the rest.
- [ ] Both themes checked (`build/ui-review/{dark,light}`), phone and desktop.
- [ ] State not carried by colour alone; tooltips on icon buttons.
- [ ] Missing data, loading, empty, error and offline states render.
- [ ] Reduced motion and large text still work; tests updated.
- [ ] New decision or override logged in DESIGN_DECISIONS.md.

### Brand
`tool/brand_icons.py` draws the monogram and writes every launcher icon
(Android, iOS, macOS, Windows, web) plus `assets/brand/aria-icon.png` and
`aria-icon-light.png`. In the UI use `BrandIcon` (22.5 % radius; picks the
light tile in the light theme) for splash, onboarding and branding, and
`Brand` for the wordmark: "ARIA" in Space Grotesk 600, tracked out. `WaveMark` is the artwork placeholder glyph.

## 8. Documented exceptions
- Raw colours in `studio_tokens.dart` / `app_theme.dart` only.
- Content-driven colour: artwork, provider mood colours (shown only as a
  4 px marker on Search genre tiles), the extracted artwork colour on the
  curated card wash, the white-on-scrim glyph over artwork in compact rows.
- Domain `Song.color` defaults (`0xFF24373B`) live in the data layer as data,
  not UI.
- Equalizer import/export fields use the platform monospace face.

## 9. Desktop scale
The Windows/macOS shell uses a compact scale (smaller type, 8 radius
controls, 16 px icons, 32 px targets, icon-only rail, track tables) defined in
[DESKTOP_COMPACT.md](../DESKTOP_COMPACT.md) and applied through
`DesktopTokens` only under `Feature.desktopCompact`. Colours, families and
motion are the same Studio tokens.

## ZORA baseline
The upstream system is the ZORA Design Skill (skill `zora-studio`, v2.1.0,
installed at `.agents/skills/zora-studio`, source `WorkWithAfridi/ZORA-Studio`). ARIA keeps
the Manrope/Inter pairing, type scale, spacing, radii and motion unchanged and
overrides only the palette values (Obsidian/Ivory); every override
is logged in [DESIGN_DECISIONS.md](DESIGN_DECISIONS.md).
