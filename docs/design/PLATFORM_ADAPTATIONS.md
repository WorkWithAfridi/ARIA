# Platform adaptations

Studio is one visual language rendered through Flutter on every platform.
Platform differences go through `Features.current.has(Feature.x)` only
([PLATFORM_FEATURES.md](../PLATFORM_FEATURES.md)). This migration changes
visuals only; it adds no platform and claims no new platform support.

| Surface | Scale | Navigation | Input | Notes |
| --- | --- | --- | --- | --- |
| Android phone (primary) | Studio phone type, 48 dp targets | Bottom bar (4 tabs) + floating mini player | Touch: pressed veil, press scale, swipes on mini player | Transparent system bars via `studioOverlayStyle`; edge-to-edge |
| Android tablet / foldable | Phone type, wider grids | Rail when wide | Touch | Audited at foldable and tablet sizes |
| Android TV / Google TV (`tvInterface` + `tvInput`, [TV.md](../TV.md)) | `TvType` 10-foot scale (40/28/22/18/15), `TvTokens` drawn at 0.5 zoom (`TvZoom`, a 1920 × 1080 canvas, 96 × 54 overscan-safe area, 168 cards, 64 rows, 48 buttons) | Left rail (Search, Home, Explore, Library, Settings, Now playing) that widens while focused; D6 Back chain | D-pad only: the focused element grows (1.06, cards 1.08, rows 1.02) with a 2 dp foreground outline; select on release, long select or Menu opens a right-side panel | No live blur (pixelated backdrop), no mini player; widget tests at 1920 × 1080 only, no device run yet |
| TV-sized layouts on a phone or tablet (Interface: Phone) | Phone type, larger grids | Rail | Touch | Audited at 1920×1080 in tests only |
| Windows / macOS (`desktopCompact`) | `DesktopTokens` compact scale (13–14 body, 4/6/8 radii, 32 dp rows) with Studio colours and fonts | Icon rail + top bar + `NowPlayingBar` | Pointer: hover 8 %, focus 16 % + ring; no pressed veil; keyboard shortcuts | See [DESKTOP_COMPACT.md](../DESKTOP_COMPACT.md), [DESKTOP_UI.md](../DESKTOP_UI.md); macOS title band unchanged |
| Linux / web | Not product targets | — | — | Demo builds only; no claims |

## Theme adapter inputs

`ariaTheme(brightness, seedColor, ambience, pointer, compact, touch)`:

- `pointer` — hover/focus overlays and focus rings instead of pressed veils.
- `compact` — desktop text theme, `DesktopTokens` extension, compact icon
  theme.
- `touch` — touch target sizing.
- `seedColor`/`ambience` — only feed `StudioColors.ambient` for artwork
  surfaces; the scheme stays monochrome.

## Android specifics

- Home screen widgets render native layouts; their previews in Settings are
  monochrome. The widget seed colour is the brand ink (`defaultThemeSeedColor`).
- Notification and Media3 controls are system UI and are not restyled.
- The launcher icon is the black-and-white ARIA monogram (D6).

## Not verified here

Real Android device, Windows and macOS runtime were not exercised during
the migration; their layouts were checked through widget tests at desktop
sizes. See [MIGRATION_STATUS.md](MIGRATION_STATUS.md).
