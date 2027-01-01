# Component catalog

Every shared component, what it is for, the states it must support and its
Studio migration status. **Reuse before creating**; prefer a parameter on an
existing component over a sibling. Check the live list with
`grep -n "^class [A-Z]" lib/presentation/widgets lib/core/motion lib/presentation/desktop`.

Status: **Migrated** = restyled on Studio tokens and verified in both themes
(screen audit captures); **Inherits** = no own styling, follows the theme
adapter and was visually checked; **Compact** = desktop scale, inherits Studio
colour/type, layout governed by DESKTOP_COMPACT.md.

## Foundations (`lib/core/theme/`)

| Component | Contract | Status |
| --- | --- | --- |
| `ariaTheme(brightness, {seedColor, ambience, pointer, compact, touch})` | The only `ThemeData` factory. Monochrome `ColorScheme`, Studio `TextTheme`, component themes, `StudioColors` and (compact) `DesktopTokens` extensions | Migrated |
| `studioColorScheme(brightness)` | Studio roles → Material slots (primary = ink/paper, secondary = grey, containers = surface ladder) | Migrated |
| `StudioColors` / `context.studio` | Canvas, surface ladder, foreground ladder, borders, action, semantic hues, scrim, placeholder, `ambient`, `artworkAmbience` | Migrated |
| `Space`, `Radii`, `StudioMotion`, `StudioFonts`, `studioMinTarget` | Token constants | Migrated |
| `studioOverlayStyle(context)` | Transparent system bars with icons matching the theme | Migrated |
| `DesktopTokens` | Compact desktop sizes; `phone` set on phones | Compact |

## Buttons and controls

| Component | Use | States | Status |
| --- | --- | --- | --- |
| `FilledButton(.icon)` | Primary action, one per group | default, hover/focus (pointer), pressed veil (touch), disabled | Migrated (theme) |
| `FilledButton.tonal(Icon)` | Secondary action | same | Migrated (theme) |
| `TextButton(.icon)` | Tertiary, "View all", Retry | same, focus ring on pointer | Migrated (theme) |
| `IconButton` / `.filled` / `.filledTonal` | Icon actions; `.filled` = ink transport | selected via `isSelected` + glyph swap | Migrated (theme) |
| `_RowPlayButton` | End of a song row | idle glyph; ink pause while playing | Migrated |
| `ToggleGlyph(name, selected)` | Shuffle, repeat, any on/off icon | off = secondary glyph; on = foreground + dot | Migrated |
| `TransportIcon(playing)` | Morphing play/pause glyph | animated 250 ms, reduced motion snaps | Migrated |
| `SegmentedTabs<T>` | Desktop segmented choice | selected inverted | Compact |
| `SelectButton`, `selectItem` | Desktop select menus | open/closed, selected check | Compact |
| `CompactSwitch`, `Switch`, `SwitchListTile` | Toggles | selected = action track | Migrated (theme) |
| `Slider` | Seek (desktop), EQ bands | foreground active track, 18 % inactive | Migrated (theme) |
| `ChoiceChip`, `ActionChip`, `ChipWrap` | Filters, suggestions | selected inverts + check | Migrated (theme) |
| `SettingsButton` | Header gear | tooltip | Inherits |

## Inputs

| Component | Use | Status |
| --- | --- | --- |
| Theme `TextField` | Search, filters, dialogs: interactive fill, 12 radius, focus border, error border | Migrated (theme) |
| `GlobalSearchField` | Desktop top bar search | Compact |
| `_EqNumberField` | Parametric EQ numbers | Compact |

## Media

| Component | Contract | Status |
| --- | --- | --- |
| `Art(song, size)` | Song artwork with `artworkRadius(size)`, decode-sized, `ArtworkPlaceholder` fallback | Migrated |
| `ArtworkPlaceholder({size, person, mark})` | Neutral tile + wave mark or person glyph | Migrated (new) |
| `collectionArtworkFrame(kind, child)` / `artworkRadius(size)` | Artists circle, others rounded square 8/12/16 | Migrated |
| `CollectionArtwork` | Collection cover / mosaic / chosen cover | Migrated (via frame) |
| `ArtworkCard` | Grid/shelf card: art, title, subtitle, hover play (desktop) | Migrated |
| `_QuickPickTile`, `_CompactQuickPick` | Quick picks | Migrated / Compact |
| `_CuratedPlaylistCard` | Home hero card: artwork + 20 % ambient wash, ink play | Migrated |
| `CollectionPreviewGrid` | Artists / albums & playlists grid | Inherits |
| `ArtistProfileStrip` | Avatar strip | Migrated (placeholder) |
| `TrackBackdrop(song)` | Ambient blurred cover under a canvas gradient; canvas when ambience off | Migrated |
| `ExploreBackdrop` | Full-bleed Explore artwork | Inherits |
| `BrandIcon`, `Brand`, `WaveMark` | Logo, wordmark, placeholder glyph (`color` param) | Migrated |
| `SpinningRecordIcon` | Mini player cover, rail player button | Inherits |

## Lists and rows

| Component | Contract | Status |
| --- | --- | --- |
| `TrackRow` | Phone: 56 art, title 15/22, subtitle 13/18, download, play; current = surface fill + waveform + 600. Compact: table row (number, art, title, album, like, time, more) | Migrated / Compact |
| `TrackTableHeader` | Column titles, sortable | Compact |
| `QueueSongRow`, `_QueueStatusRow` | Queue rows with drag handle and more | Inherits |
| `PlaylistRow`, `_CollectionRows` | Library list rows | Inherits |
| `SettingsRow`, `_SettingSwitch`, `_FlatSettingsSection` | Settings rows and groups | Inherits |
| `SectionTitle`, `SectionHeading` | Manrope 18/26 heading; heading + secondary "View all" | Migrated |

## Navigation and frames

| Component | Contract | Status |
| --- | --- | --- |
| `AppNavigation` | Phone bar (4 tabs, filled selected glyph, ink indicator); rail on wide with the record button | Migrated |
| `CompactRail`, `_NavRailButton`, `_PinnedRail` | Desktop icon rail | Compact |
| `Page` | Tab page header (H2 title, action, gear/wordmark) | Migrated (theme) |
| `DetailFrame` | Pushed page frame; canvas unless `backdropSong` (album/playlist) | Migrated |
| `DesktopTopBar`, `_TopBarCircle` | Desktop top bar; Install app and page actions stay at its right edge and slide with the docked side panel | Compact |
| `AnimatedTabStack` | Tab transitions (250 ms) | Migrated |
| `PageGutter`, `FrameGutter`, `GutterScope`, `Gutter`, `guttered`, `EdgeToEdge`, `Bleed` | Page gutter that ordinary blocks take as padding and sideways rows take inside their scroll view (D14); frames opt in with `edgeToEdge` and hand over 16 (phone) or 24 (compact desktop); `pageListInsets` / `pageListPadding` pad only top and bottom | New |
| `EmbedMiniPlayer` | Strip that fills another page's frame (web only, D17): square cover, title, artist, previous, ink play, next, close, open, 2 px orange progress; 72 px, no corners or shadow, labels instead of tooltips | New |
| `MiniPlayer` / `MiniPlayerDock` | Floats 8 dp above the phone bar over the page; frosted glass (elevated 72 % + blur), 16 radius, soft shadow, spinning record cover, ink play, inset 2 px progress, swipe gestures, 64 px; pages pad by `DockClearance` (`pageInsets`) | Migrated |
| `ArtistPickerDialog` | "Choose an artist" `AppDialog` for songs with several artists: `ListTile` rows with a 48 dp circular photo (person placeholder until loaded), `titleSmall` name, Artist / Featured artist in secondary `bodySmall`, caret; Cancel. See ARTIST_CREDITS.md | New |
| `MiniPlaybackDock` | Lyrics mode dock | Migrated |
| `NowPlayingBar`, `_CompactTransport`, `_BarSeek` | Desktop playback bar | Compact (toggles migrated) |
| `NowPlayingPanel`, `PlayerSidePanel`, `_PanelCard` | Desktop side panel | Compact |

## TV (`lib/presentation/tv/`, docs/TV.md)

Only under `TvLayout` (the TV shell). Every control is a `TvFocusable`, so
it can be reached and activated with a remote; touch still works.

| Component | Contract | Status |
| --- | --- | --- |
| `TvFocusable` | Focus, select on key up, long select / Menu for actions, scale + 2 dp foreground outline when focused, tap for touch | New |
| `TvRegion`, `TvTraversalPolicy`, `TvShelf`, `TvGrid` | Region focus memory; edges move only to a region that overlaps on the cross axis; index-based shelves and grids that reach unbuilt items | New |
| `TvShell`, `_TvRail`, `TvNowPlayingChip`, `TvPage` | Rail + content with the overscan-safe area; the rail widens while focused | New |
| `TvCard`, `TvRow`, `TvButton`, `TvSectionTitle`, `TvSongShelf`, `TvCollectionShelf` | 168 cards, 64 rows, 48 pill buttons (icon-only round); selected buttons are ink | New |
| `showTvPanel`, `TvActionList`, `showTvTrackActions` | Right-side panel, 420 wide, elevated surface over the scrim; replaces sheets, menus and track actions on TV | New |
| `TvSettingRow`, `TvSettingsPane`, `TvEqualizer` | 72 rows with a value or switch; two-pane settings; EQ bands step ±0.5 dB | New |
| `TvAmbient` | Idle view after 5 minutes of playing: large art and lyrics, keeps the screen on | New |
| `TvSendFromPhone`, `TvQrCode` | QR code (black on a white plate, which scanners need) and the address of the local "Send from phone" page | New |

## Playback

`SessionView` scopes playback rebuilds by aspect. Track subscribers observe
transport flags, current track, recent track IDs and queue order. Controls that
display elapsed time subscribe to `SessionAspect.progress`.

| Component | Contract | Status |
| --- | --- | --- |
| `PlaybackControls` | Waveform seek (foreground played / 24 % unplayed), tabular times, shuffle/repeat `ToggleGlyph`, 72 ink play | Migrated |
| `_TrackWaveformPainter` | Deterministic per-track bars | Migrated (colours) |
| `LyricsPanel`, `_SyncedLyricsList`, `_PlayerLyricsPreview` | Manrope 24/32 lines, focused 700 foreground, others 600 secondary | Migrated |
| `_UpNextPreview` | Next tracks under the player | Inherits |
| `showSleepTimerSheet` | Sleep timer sheet | Inherits (sheet theme) |
| Notch player (`macos/Runner/Notch/NotchView.swift`, native SwiftUI) | Black notch shape (D16) morphing compact → peek → expanded; compact: 24 pt artwork + three level bars; expanded: shortcut band, 88 pt artwork, Manrope 17 title, Inter 13 subtitle, tabular times, 4 pt sliders, 40 pt ink play, 32 pt icon targets; tokens from `StudioStyle.swift` | New (docs/MACOS_NOTCH.md) |

## Feedback and overlays

| Component | Contract | Status |
| --- | --- | --- |
| `EmptyView` | Icon, Title (Manrope), message, action | Inherits |
| `StatePanel`, `SystemStatePage` | Error/offline/unsupported panels | Inherits |
| `Surface` | Inline status strip: surface + subtle border, 12 radius | Migrated |
| `UpdateNotice`, `UpdateSheet` | Update availability | Inherits |
| `ExploreHint` | One-time hint | Inherits |
| `SnackBar` | Floating ink-on-canvas, 12 radius | Migrated (theme) |
| `AppDialog`, `DialogAction`, `showAppDialog`, `showConfirmDialog` (`widgets/app_dialog.dart`) | The one dialog for every platform. Elevated surface, subtle border, 24 (phone) / 12 (compact) radius, scrim; enters at navigation speed with a .96→1 scale (none under reduced motion). Anatomy: optional 48 dp badge (interactive circle, glyph `negative` when destructive), Manrope H3 title (`titleLarge` compact) as a header, secondary `bodyMedium` message, content, actions. Padding 24 (phone) / 20 (compact); width 400 by default, 480 forms, 560 search lists; max 85 % of the screen. Forms and text scroll with their header, lists (`scrollable: false`) keep it fixed; `bleed` runs list rows edge to edge with text on the title's line. Actions: primary is ink `FilledButton`, secondary tonal; phone puts one action full width, two side by side at equal width, and stacks them (primary on top) when the labels don't fit; compact desktop aligns them right. `showConfirmDialog` returns a bool and names the action on the button | New |
| Bottom sheets (`showModalBottomSheet`, `showAdaptiveSheet`) | Elevated surface, 24 top radius, drag handle | Migrated (theme) |
| `showActionMenu`, `ActionMenuArea`, `_TrackMenuAnchor`, `PopupMenuButton`, `MenuAnchor` | Elevated surface, subtle border, 12 radius | Migrated (theme) |
| `Tooltip` | Ink with canvas text, 8 radius | Migrated (theme) |
| `LinearProgressIndicator`, `CircularProgressIndicator` | Foreground on 14 % track | Migrated (theme) |
| `playlistNameDialog`, `playlistImportDialog`, `showPlaylistPicker`, `confirmBackupRestore` | Dialog/sheet flows on `AppDialog`; backup restore shows a `_BackupSummary` block (date, tabular counts) | Migrated |

## Motion primitives (`lib/core/motion/app_motion.dart`)

`motionDuration`, `Entrance`, `MotionSwitcher`, `TransportIcon`,
`_artworkHero`, `_PressMotion`, `AnimatedTabStack` — see MOTION_SYSTEM.md.

## Adding a component

1. Confirm nothing above fits.
2. Stateless where possible, tokens only, `modifier`-style optional params.
3. Support both themes, 48 dp targets, semantics/tooltips, reduced motion,
   large text.
4. Add it to this catalog and, if it is a screen-level pattern, to
   DESIGN_SYSTEM.md §3.

## Queue mix picker
`QueueMixPicker(s:)`: Familiar, Balanced, Discover as single-selection
`ChoiceChip`s in a `Wrap`, each with a tooltip. Used under the Autoplay heading
(queue page and desktop panel) and on Your taste. TV uses a `TvSettingRow`
choice instead.
