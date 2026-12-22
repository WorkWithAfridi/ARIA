# Stillwave design system

The rules every screen follows. This documents what the app already does
(audited from `lib/core/theme/app_theme.dart`, `lib/core/motion/app_motion.dart`
and `lib/presentation/widgets/common_widgets.dart`) and fixes the decisions an
agent must not re-open. If a rule here conflicts with a screen, fix the screen.
If a screen needs something new, add it here and to the theme first, then use it.

**Read this before any UI change.** `.github/agents/flutter-ui.agent.md` links here.

## 1. Principles

1. **Flat and artwork-led.** The blurred current-track artwork is the
   background. Content sits directly on it: no filled cards, no card groups,
   no borders around lists or sections. Structure comes from spacing, type
   weight and artwork, not from boxes. (Settings, Library, track rows and
   collection headers all follow this.)
2. **Fill is for actions.** The only filled shapes are buttons, the play
   button on a row, chips, and inputs. If a block of content wants a container,
   it probably wants a heading instead.
3. **One shape language.** Rounded rectangles for controls, expressive
   silhouettes for collection art, circles only for artists and play buttons.
   No stadium/pill outlined buttons.
4. **Use the theme, never a literal.** Colors come from `ColorScheme`, text from
   `TextTheme`, shapes and sizes from the tokens below. Palette adapts to the
   current track, so hard-coded colors break theming.
5. **Calm motion, always skippable.** Short eased transitions that vanish under
   reduced motion.
6. **Handle incomplete data.** Missing artwork, subtitle, duration or id must
   still render a tidy row (placeholder art, kind as subtitle), never a blank
   gap or a dangling separator like `Artist ·`.
7. **Accessible by default.** 44 to 48 dp touch targets, tooltips on icon-only
   buttons, readable at large text, no meaning carried by color alone.

## 2. Foundations

### Color
- Seed: `defaultThemeSeedColor` (`0xFFC4F000`) through
  `ColorScheme.fromSeed(..., DynamicSchemeVariant.expressive)`. With Dynamic
  theme on (default) the seed follows the current artwork; dark is the default.
- Use roles, not shades: `onSurface` (text), `onSurfaceVariant` (secondary text,
  icons), `primary` (accent, selected state), `secondaryContainer` (tonal
  fills), `surfaceContainerHigh` (inputs, chips), `outline` (dividers).
- The only allowed literal color is the artwork placeholder `0xFF24373B`
  with a `WaveMark` on it. Mood tiles may use the provider's own tile color.
- Text over artwork relies on the backdrop gradient (`TrackBackdrop`), so never
  place text on raw artwork without a scrim.

### Typography
- Body and UI: **Manrope**. Wordmark only (`Brand`): **Space Grotesk**.
- Theme styles: `headlineLarge` 28/700 (page titles via `Page`), `titleLarge`
  20/700, `bodyLarge` 16, `bodyMedium` 14 (line height 1.35), `bodySmall` 12
  (secondary color).
- Section headings use `SectionTitle` (`titleLarge` at 18). Row title 15 (600
  when active), row subtitle 12 or 13 in `onSurfaceVariant`.
- Do not introduce other sizes. Allowed: 12, 13, 14, 15, 16, 18, 20, 28.

### Spacing and layout
- Page gutter 16 (`pagePadding` = 16, 8, 16, 16). Page header padding 16/12.
- Vertical rhythm: 8 between a heading and its content, 16 between sections,
  24 after a page's last block. Gaps inside a row 12, between buttons 8.
- Content is centered with a 1120 max width (`contentWidth`). Wide layout
  (navigation rail, two-column settings) starts at 760.
- Never nest scrollables without a bounded height. Horizontal strips use a
  fixed height (112 for avatar strips).

### Shape
| Use | Radius |
| --- | --- |
| Buttons, chips | 12 (theme default, do not override) |
| Collection action buttons | `artworkCornerRadius` 14 |
| Track and list row press area | 16 |
| Text inputs | 16 |
| Bottom sheets | 24 (top corners) |
| Song artwork | `artworkCornerRadius` 14 |
| Collection artwork | `collectionArtworkFrame` silhouette (below) |
| Artist avatar | circle (`ClipOval`) |

Collection art (albums, playlists, mixes, artists) is clipped by
`collectionArtworkFrame(kind:, variant:)`. The variant is derived from the id
with `collectionArtworkVariant`, so the same item always has the same shape.
Songs always use the rounded square.

### Iconography
- Phosphor **light** SVGs in `assets/icons/phosphor/light/`, drawn through
  `PhosphorAssetIcon` (or `PhosphorAssetIcon.fromMaterialIcon` which maps a
  Material `Icons.*` to its Phosphor file; add the mapping when you add an icon).
- Never use `Icon(Icons.x)` directly. Sizes: 24 default, 20 inside buttons,
  18 for inline remove/close, 36 for empty states.
- Icon-only buttons always set `tooltip`.

### Elevation
None. `shadowColor` is transparent and surface tint is off everywhere. Depth is
the blurred backdrop plus opacity. Never add `elevation` or `BoxShadow`.

## 3. Components

Use these; do not build parallel versions.

### Buttons
| Role | Widget | Notes |
| --- | --- | --- |
| Primary action on a screen or block | `FilledButton.icon` | Play, Open, Create. One per group. |
| Secondary action beside it | `FilledButton.tonalIcon` | Shuffle, Queue, Follow, Following, Save. |
| Tertiary or inline | `TextButton.icon` / `TextButton` | See all, Add tracks, Clear history, Retry. |
| Icon only | `IconButton` | 48 dp; `IconButton.filledTonal` with `CircleBorder` for a row's play button. |
| Destructive confirm | `FilledButton` inside the dialog | Label names the action ("Delete", "Remove all"). |

Rules:
- **No `OutlinedButton`.** Outlined stadium buttons do not exist in this app.
- Buttons are the theme's rounded rectangle. Do not pass a `shape` unless it is
  `artworkCornerRadius` in a collection header.
- Every button that has an icon uses the `.icon` constructor with a Phosphor
  icon at size 20. Labels are sentence case, one or two words.
- State toggles keep the same button and swap icon and label: Follow (bookmark)
  becomes Following (check), both `tonalIcon`. Never swap to a different style.
- Inside a compact block (for example the Search top result) use the shared
  compact variant: minimum height 40, horizontal padding 14, 14/600 text
  (`_cardButton` in `search_view.dart`). Everywhere else keep the theme size
  (min 48 x 44).

### Lists and rows
- **Song row:** `TrackRow` (64 artwork, title, "By artist", optional download,
  round tonal play button). Long-press opens track actions. Use it for every
  list of songs, including search, queue, library and playlists.
- **Collection row** (album, artist, playlist, mix): `ListTile` with
  `contentPadding: EdgeInsets.zero`, 48 artwork in `collectionArtworkFrame`,
  one-line title, one-line subtitle `Kind · detail` (just `Kind` when there is
  no detail), optional trailing `IconButton`.
- **Artwork card** (grids and shelves): `ArtworkCard`; avatars in strips are
  72 circles with a one-line 12px label, 80 wide.
- Dividers are the theme divider, used sparingly. Prefer spacing.

### Sections
- A section is `SectionTitle` plus its content plus 16 of space. A section that
  can show more has a trailing `TextButton('See all')` on the title row.
- Previews cap their length (songs 5, rows 4, avatars 8) and link to the full
  list instead of growing the page.
- Order a page by relevance to the user, not by data source: the thing they
  asked for first, supporting material after, owned or recent items last unless
  that is the page's purpose.

### Chips and filters
`ChoiceChip` for a single selected filter, `ActionChip` for one-shot actions
(More, suggestions). Theme gives them a 12 radius, no border, and a tinted fill
when selected. Selected chips show a check; keep that.

### Inputs
`TextField` with the theme decoration (filled, 16 radius, accent border on
focus). Leading Phosphor icon, trailing clear button when non-empty.

### Page frame
- Tab pages use `Page(title:, child:)`. Pushed pages use `DetailFrame`
  (transparent app bar, backdrop, mini-player and navigation kept). Both give
  the standard header with the wordmark; do not build your own.
- Wrap tab content in `SessionView(aspects: ...)` with only the aspects the
  screen displays.
- Empty, loading and error states: `EmptyView(title:, message:, icon:, action:)`,
  a centered `CircularProgressIndicator`, and an error `EmptyView` with a Retry
  `TextButton`. Never leave a blank screen.
- Transient feedback: `SnackBar`. Confirmations of destructive actions:
  `AlertDialog`. Choices and pickers: modal bottom sheet (24 top radius, drag
  handle).

### Featured block ("Top result")
A flat, artwork-led row: 96 artwork (rounded square for songs, collection
silhouette for albums and playlists, circle for artists), `titleLarge` title,
`Kind · detail` subtitle, then compact buttons: primary `FilledButton.icon`
(Play for a song, Open otherwise) plus at most one `FilledButton.tonalIcon`
(Queue, Follow or Following). No surface fill and no border; the whole row is
tappable with a 16 radius press area. Use this shape for any single hero
result, never a boxed card.

## 4. Motion
- Durations come from `motionDuration(context, ms)`, which returns zero under
  reduced motion. Entrances 220 to 340, press 100, switchers 180 to 240, tab
  stack 320.
- Curves: `easeOutCubic` in, `easeInCubic` out, `easeInOutCubicEmphasized` for
  tab and route moves.
- Primitives: `Entrance` (fade and 8 dp rise), `MotionSwitcher`, press scale
  .965 on artwork cards, `TransportIcon`, `WaveMark`.
- Do not animate per playback tick or per list row beyond `Entrance`.

## 5. Interaction and accessibility
- Minimum target 44 dp (theme buttons 48 x 44, icon buttons 48).
- Selected, followed, liked and playing states are conveyed by icon or label
  change as well as color.
- Long-press is a shortcut, never the only path to an action.
- Swipe actions (remove) always offer Undo.
- Respect large text: rows use `Expanded` and one-line ellipsis, buttons wrap
  with `Wrap`, never fixed-width labels.
- Offline mode is a first-class state: say so, and still show what is owned.

## 6. Voice
Short, plain, sentence case. Name the object ("Remove from recently opened"),
not "Are you sure". Counts read `51 songs`, `3 tracks`. No exclamation marks.

## 7. Checklist before you finish a UI change
- [ ] Reused `TrackRow`, `ArtworkCard`, `SectionTitle`, `EmptyView`, `Page` or
      `DetailFrame` instead of rebuilding them.
- [ ] Buttons follow section 3 (no `OutlinedButton`, tonal for secondary).
- [ ] Only theme colors, text styles and the radius table; icons through
      `PhosphorAssetIcon` with tooltips.
- [ ] No filled card behind content; no elevation.
- [ ] Missing artwork, subtitle and id render cleanly.
- [ ] Loading, empty, error and offline states exist.
- [ ] Reduced motion and large text still work; widget test added or updated.

### Brand icon
The app icon is `assets/brand/stillwave-icon.png` (source of every launcher icon).
In the UI always use `BrandIcon` (rounded corners, 22.5% radius) for the splash,
onboarding and branding; `WaveMark` (bars only) is just the artwork placeholder.

## 8. Known deviations (clean up when touching these files)
- Literal `Color(0xFF24373B)` is repeated in several files; it should become one
  shared constant next to `WaveMark`.
- Raw `fontSize`/`TextStyle` in `TrackRow` and `ArtworkCard` instead of theme
  styles.
- `HomeView` and others call `Icons.*` through `fromMaterialIcon`; direct
  Phosphor names are preferred for new icons.

## 9. Desktop scale
The Windows shell uses a compact scale (smaller type, 8 radius controls, 16 px
icons, 32 px targets, icon-only rail, track tables). It is defined in
[DESKTOP_COMPACT.md](DESKTOP_COMPACT.md) and applied through `DesktopTokens`
only under `Feature.desktopCompact`. Everything above stays the default and is
what Android ships.
