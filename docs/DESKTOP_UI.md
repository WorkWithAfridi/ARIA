# Desktop UI: adapting touch and gesture UI for mouse and keyboard

ARIA's screens were built for a phone. The Windows build already has a
desktop frame (rail, now-playing bar, queue/lyrics panel, shortcuts, a
right-click menu on track rows). Inside that frame, though, many pages still
expect a finger: swipes, long-presses, bottom sheets, pull-to-refresh and
sideways shelves that a mouse wheel cannot move. This document lists each of
those places, says what the mouse and keyboard version should be, and plans
the work in phases (U0–U7).

Read with [WINDOWS.md](WINDOWS.md) §4 (shell, size classes, shortcuts),
[DESIGN_SYSTEM.md](design/DESIGN_SYSTEM.md) (tokens and component rules) and
[PLATFORM_FEATURES.md](PLATFORM_FEATURES.md) (flags). Where this document
and WINDOWS.md §4.3 disagree, this one is newer.

## 1. Principles

1. **Add, don't remove.** Every gesture keeps working for touch, including
   touch-screen Windows laptops. Desktop adds a pointer and a keyboard way to
   do the same thing. A gesture is turned off only when a mouse triggers it by
   accident (swipe-to-dismiss rows, §3.4).
2. **One action list per object.** Sheets, context menus, hover buttons and
   shortcuts all read the same list. `trackActions()` already does this for
   songs; albums, playlists, artists, queue rows and Explore cards get the
   same treatment.
3. **Same pages, same view models.** Desktop changes how a page lays out and
   takes input. It never forks a page or duplicates a view model.
4. **Everything behind flags.** New desktop behaviour starts at `preview` on
   Windows only. Android, including tablets, keeps its layout and its screen
   captures do not change (`test/platform_features_test.dart` pins this).
5. **Visible affordances.** A mouse user can't discover a swipe. Anything
   reachable by gesture gets a visible control: on hover, in a menu, or always
   shown.
6. **Scoped rebuilds.** Hover and focus state stays local to the row or card
   (AGENTS.md). Nothing hover-related rebuilds a page.

## 2. What already works on desktop

| Area | Status |
| --- | --- |
| Shell: rail, now-playing bar, docked or overlay queue/lyrics panel | Built (`lib/presentation/desktop/`) |
| Global shortcuts (space, seek, volume, Ctrl+1–4, Ctrl+F, Ctrl+P, Ctrl+Q/Y, Alt+←, ?) | Built (`desktop_shortcuts.dart`) |
| Right-click on `TrackRow` → `showTrackMenu` | Built |
| Mouse reordering in the side-panel queue (drag handles) | Built |
| Output picker, settings section, tray, jump list | Built |
| Vertical scrollbars | Flutter's default desktop `ScrollBehavior` shows them |
| Ink hover highlight on `InkWell`/`ListTile` | Material default, but faint |

## 3. Audit: touch-first patterns and their desktop version

Found by searching `lib/` for gesture, sheet and scroll APIs. Line numbers are
as of this writing.

### 3.1 Explore: a vertical swipe feed

`explore_view.dart:129`, a vertical `PageView` with one card per screen. Tap
the art to pause, double-tap to like, long-press for actions
(`_showExploreActions`, a bottom sheet).

Problems with a mouse:
- Flutter's default scroll behaviour does not let a mouse drag scroll, so the
  pager can't be dragged.
- A wheel sends pixel deltas. Depending on the wheel and the Flutter version
  this stops between cards or jumps several at once. Trackpads drag and snap
  correctly.
- Double-tap to like and long-press for actions can't be discovered.
- Space already means "play/pause the main player". On Explore it should
  control the preview.
- On a 1440 px window the card is a 480 px column with large empty sides.

Desktop version:
- **Paging:** one card per wheel notch or trackpad flick, with a 350 ms lock
  so momentum can't skip cards. Keys: ↓/J/PageDown for next, ↑/K/PageUp for
  previous. Up and down chevron buttons sit at the right edge of the card,
  shown on hover and always when focused.
- **Visible actions:** a row under the card with Like (L), Not for me (D),
  Play full song (Enter), Add to playlist, Open artist and More. More and a
  right-click open the same actions as the long-press sheet, as a context
  menu.
- **Preview control:** while Explore is the current tab and no text field has
  focus, Space toggles the preview, not the main player. This is done with a
  `Shortcuts` scope on the Explore page, which wins over the global binding.
- **Wide layout (≥1280):** art on the left, and on the right the title,
  artist, the "why this song" reason, the action buttons and a short list of
  the next three cards, which can be clicked. The blurred backdrop stays.
- Double-click on the art still likes the song, as double-tap does.

### 3.2 Full player: swipe down to close, drag to scrub

- `player_view.dart` `_PlayerDragDismiss`: drag down anywhere (from the top
  of the page) to close; the player follows the finger. Off for a mouse,
  which can't discover it. The close chevron exists. Add **Esc** and make the route
  a fade on desktop, as WINDOWS.md §4.2 already plans.
- `player_view.dart:839`: scrubbing the waveform with a drag. This works with
  a mouse. Add a hover time label above the pointer, a resize cursor, a
  focusable control (←/→ ±5 s, Home/End) and ±5 s on the wheel while hovered.
- The phone layout is a single tall column. On desktop at ≥1000 px it becomes
  two columns: art and transport on the left, lyrics/queue/related tabs on the
  right. F11 switches to full screen (also on the shortcut list).
- The player options bottom sheet (`player_view.dart:47`) becomes a menu
  anchored to the "…" button (§3.6).

### 3.3 Mini player swipes

`common_widgets.dart:1160`: swipe left/right to skip, swipe up to open. On
desktop the now-playing bar replaces the mini player at every width (compact
included), so there is nothing to adapt. Add a test that the mini player is
never built when `desktopShell` is on.

### 3.4 Swipe-to-dismiss rows

- Queue rows, `player_view.dart:1250`: swipe right to play next, swipe left
  to remove.
- Playlist rows, `library_view.dart:690`: swipe to remove.

`Dismissible` reacts to mouse drags, so dragging a row by mistake, for
example when aiming at the reorder handle, removes or requeues a song.

Desktop version:
- No `Dismissible` when the row was built for a mouse or keyboard user (see
  `InputModality`, §4.1). A touch-screen laptop still gets swipes once a touch
  is seen.
- Hover reveals small trailing buttons, Play next and Remove. The context menu
  has the same entries.
- The **Delete** key removes the focused row. **Alt+↑/↓** moves it, as the
  drag handle does for the mouse.
- Removing shows the existing undo snackbar. Ctrl+Z also undoes while it is
  on screen.

### 3.5 Long-press menus

| Where | Long-press opens | Desktop |
| --- | --- | --- |
| `TrackRow` (`common_widgets.dart:767`) | track actions sheet | Right-click is built. Add a hover "…" button, the Menu key and Shift+F10 |
| Queue rows (`player_view.dart:1093`) | track actions sheet | Right-click → `showTrackMenu`, hover "…" |
| Explore art (`explore_view.dart:284`) | Explore actions sheet | Right-click → Explore menu (§3.1) |
| `ArtworkCard` (albums, playlists, artists, mixes) | nothing today | Right-click menu: play, shuffle, play next, add to queue, open, save/remove from library, download (with a new `collectionActions()` list) |
| Library tiles and playlist rows | varies | Same as above |

Everything that opens on long-press also opens on right-click, on the Menu
key and on Shift+F10. A context menu opens at the pointer, or for the keyboard
at the focused widget.

### 3.6 Bottom sheets

There are nine `showModalBottomSheet` calls. A sheet that slides up from the
bottom of a 1440×900 window, with a drag handle, reads as a phone UI.

| Sheet | File | Desktop form |
| --- | --- | --- |
| Track actions | `common_widgets.dart:962` | Context menu at the trigger (exists as `showTrackMenu`) |
| Playlist picker | `common_widgets.dart:1049` | Submenu "Add to playlist ▸" in the context menu, and a dialog with search for many playlists |
| Explore actions | `explore_view.dart:585` | Context menu |
| Player options | `player_view.dart:47` | Menu anchored to "…" |
| Sleep timer | `player_view.dart:1128` | Submenu or small dialog |
| Library: pick playlist for songs | `library_view.dart:521` | Dialog (480 px) |
| Library: add tracks | `library_view.dart:633` | Dialog with search, 560 px |
| Library sheet | `library_view.dart:1059` | Menu or dialog depending on content |
| Intro "try Explore" | `intro_view.dart:1096` | Dialog |

Approach: one helper, `showAdaptiveModal`, with three shapes:
- `menu`: a list of actions, opened at an anchor or the pointer.
- `dialog`: a form, a picker or a long list.
- `sheet`: the phone, unchanged.

Callers say what they show (actions, or a picker). The helper picks the shape
from the flags and the trigger. Drag handles are hidden on desktop.

### 3.7 Pull to refresh

`home_view.dart:214`, a `RefreshIndicator`. A mouse can't pull. Add a refresh
icon button in the Home header (desktop only) and **F5**. Ctrl+R stays
"repeat", as it is today. The indicator remains for touch.

### 3.8 Sideways shelves

Fourteen horizontal `ListView`s: Home ×5 (`home_view.dart:72, 319, 424, 627,
723`), Search ×3, Library chips, Explore mode chips, Intro, Audio presets. A
vertical wheel does not move them and a mouse can't drag them, so on desktop
everything past the first screen of a shelf can't be reached.

Desktop version, one `ShelfScroller` widget used by every shelf:
- Left and right arrow buttons, shown on hover at the shelf edges and hidden
  at either end. Each click pages by the visible width.
- Shift+wheel and a trackpad's horizontal swipe scroll the shelf. A plain
  vertical wheel keeps scrolling the page.
- Keyboard focus moving into an off-screen card scrolls it into view.
- At ≥1280, shelves with "View all" may also show two rows. That is decided in
  U6, after seeing it.

Chip rows (filters, modes) wrap onto a second line on desktop instead of
scrolling, since they are short.

### 3.9 Hover

There is no `MouseRegion` or `onHover` anywhere in `lib/` today.

- `TrackRow`: hovering shows a play button over the artwork (or an equalizer
  icon when it is the current song), the trailing "…" button and the
  duration. Hidden until hover on desktop, always shown on touch.
- `ArtworkCard`: a play button rises on the artwork, and the card lifts with
  the design system's hover tint (no shadows; see DESIGN_SYSTEM.md).
- Icon buttons: tooltips on every one. Only 2 `Tooltip`s exist today, so
  audit `IconButton.tooltip`. Tooltips show the shortcut when there is one.
- Links (artist and album names in rows and in the player) underline on hover
  and use the click cursor.
- Ink splash: a mouse click shouldn't spread a phone-sized ripple. Use the
  theme's `hoverColor`/`focusColor` and a short highlight (`InkRipple`, or no
  splash) on desktop only.

### 3.10 Keyboard navigation

Global shortcuts exist. Inside a page, keyboard support is missing.

- **Lists:** ↑/↓ move focus between rows. Enter plays. Menu or Shift+F10
  opens the context menu. Delete removes when the list allows it.
  Ctrl+Enter or "+" adds to the queue.
- **Grids and shelves:** arrow keys move between cards; the arrow buttons
  scroll as needed.
- **Type-ahead:** typing in a focused list jumps to the first title with that
  prefix (Library and playlists).
- **Focus rings:** visible, in the design system's focus colour, on every
  focusable element. Tab order follows the visual order: rail, page header,
  content, side panel, bar.
- **Search:** suggestions can be stepped through with ↑/↓, Enter picks one,
  Esc clears and then leaves the field.
- **Dialogs:** Enter is the primary action, Esc cancels. This is mostly built
  in; audit the custom dialogs.

### 3.11 Desktop layouts for phone-shaped pages

- **Settings:** at ≥1000 px, two panes: categories on the left, the page on
  the right. Sub-pages (Equalizer, Backup, Hidden music, Appearance) open in
  the right pane instead of pushing a new route.
- **Equalizer:** the vertical band sliders take the wheel while hovered (±0.5
  dB), arrow keys when focused, and double-click resets a band. Presets become
  a wrapping chip row (§3.8).
- **Library:** at ≥1280 an optional two pane (the collection list beside the
  open playlist or album). Decided in U6.
- **Detail pages (album, artist, playlist):** a header with the art left and
  the details right, and the track list as a table with title, artist, album,
  duration and a hover "…". Column headers sort playlists.
- **Intro/onboarding:** the steps are centred in a 560 px card on a backdrop,
  not stretched across the window. The artist taste picker uses a grid.
- **Wording:** user-facing text that says "swipe" (`intro_view.dart:522,
  1114, 1181`) gets wording that fits the input ("Scroll or use ↑ ↓" on
  desktop).

### 3.12 Desktop-only conveniences (later)

- **Multi-select:** Ctrl/Shift-click rows in playlists, Library and the
  queue, then act on all of them: add to playlist or queue, download, remove.
- **Drag and drop:** drag songs onto a playlist in the Library pane, onto the
  queue panel or onto the now-playing bar (play next). Drag to reorder already
  exists in the queue.
- **Mouse back and forward buttons** navigate (WINDOWS.md §4.3, not built).
- **Copy:** Ctrl+C on a focused song copies "Title – Artist" and its link.
  Lyrics become selectable.

## 4. Building blocks

All new widgets live in `lib/presentation/desktop/` (or
`widgets/adaptive/` when touch uses them too), are added as `part`s in
`app.dart`, and are flag-gated.

### 4.1 `InputModality`

A small `ChangeNotifier` at the root with the last input kind: `touch`,
`mouse`, `trackpad`, `stylus` or `keyboard`. A root `Listener`
(`PointerDownEvent.kind`) and `HardwareKeyboard` handler update it. Widgets
read it with a selector to choose between affordances: hover buttons or
always-visible buttons, `Dismissible` or not, ripple style. On Android it is
always `touch` and the listener isn't installed (`Feature.desktopInput` off).

This keeps touch-screen Windows laptops right: touch the screen and rows grow
swipe gestures; move the mouse and hover controls come back.

### 4.2 `showAdaptiveModal`

The helper from §3.6 has the shapes `menu`, `dialog` and `sheet`. It takes the
anchor (a `BuildContext` or a global position) and either an action list or a
builder. It uses `MenuAnchor`/`showMenu` for menus and a sized `Dialog` for the
rest. Esc closes, focus returns to the trigger.

### 4.3 Action lists

`trackActions()` exists. Add `collectionActions()` (album, playlist, artist,
mix), `queueRowActions()` and `exploreCardActions()`. Each list feeds:
- the phone sheet;
- the desktop context menu;
- the hover buttons, from a `primary` subset;
- the keyboard shortcuts, through optional `SingleActivator`s on each action.

### 4.4 `HoverReveal`, `ShelfScroller`, `DesktopPager`

- `HoverReveal(child, overlay)`: a `MouseRegion` plus local state that fades
  the overlay in on hover or focus, and shows it always for touch.
- `ShelfScroller`: wraps a horizontal list with edge arrows, Shift+wheel and
  focus scroll-into-view (§3.8).
- `DesktopPager`: wraps Explore's `PageView` with wheel/trackpad paging, the
  momentum lock and key bindings (§3.1).

### 4.5 Desktop scroll behaviour

One `ScrollBehavior` at `MaterialApp` behind the flag:
- scrollbars on, interactive;
- trackpad in `dragDevices`;
- a mouse may drag horizontal shelves only (vertical lists keep text
  selection and the reorder handles);
- no overscroll glow.

### 4.6 Density

At desktop widths, `VisualDensity.compact` for list tiles and buttons, 56 px
track rows (64 on touch), and hover and focus colours from the design tokens.
One theme extension, applied only under `desktopShell`, so the phone theme
never changes.

## 5. Flags

| Flag | Covers | Windows |
| --- | --- | --- |
| `desktopInput` | `InputModality`, scroll behaviour, hover/focus styling, density, tooltips audit, wording | preview → stable after U1 |
| `desktopMenus` | `showAdaptiveModal`, context menus everywhere, sheets → menus/dialogs | preview → stable after U3 |
| `desktopExplore` | `DesktopPager`, Explore buttons and keys, wide layout | preview → stable after U2 |
| `desktopPlayer` | two-column full player, Esc/F11, scrub hover | preview → stable after U4 |
| `desktopLayouts` | settings two pane, detail tables, intro card, Library two pane | preview → stable after U6 |
| `desktopCompact` | compact scale, icon-only rail, top bar search, desktop Equalizer ([DESKTOP_COMPACT.md](DESKTOP_COMPACT.md)) | stable |

All Windows-only. They join the Windows-only list in
`test/platform_features_test.dart`, which proves they are off everywhere else.

## 6. Phases

Each phase ends with `flutter analyze`, the full test suite, captures at
1440×900, 1000×800 and 520×800 (desktop) and at phone size (which must not
change), and a Windows run of the affected flows.

### U0. Foundations (2–3 days)

- `InputModality`, desktop `ScrollBehavior` and density theme extension.
- `HoverReveal` and `ShelfScroller`, used on every horizontal list (§3.8).
- Home refresh button and F5 (§3.7). Wording changes (§3.11).
- Tooltip audit for `IconButton`s, with shortcuts shown in tooltips.
- Tests:
  - wheel and Shift+wheel on a shelf, using `tester.sendEventToBinding`
    with `PointerScrollEvent`;
  - hover with `TestGesture(kind: PointerDeviceKind.mouse)` shows and hides
    the overlay;
  - the modality switches on a touch down.

### U1. Pointer parity for rows and cards (3–4 days)

- `TrackRow` hover (play over the art, "…", duration).
- `ArtworkCard` hover play and right-click (`collectionActions`).
- Queue and playlist rows: no `Dismissible` for mouse, hover Play next and
  Remove, Delete key, Alt+↑/↓.
- Every long-press also on right-click, the Menu key and Shift+F10 (§3.5).
- Decision 8.1 (click or double-click to play) is applied here.
- Tests:
  - a mouse drag on a queue row does not remove it;
  - a touch swipe still does;
  - right-click opens the same items as long-press (compared by action id).

### U2. Explore on desktop (3–4 days)

- `DesktopPager`: wheel, trackpad, keys, chevrons and the momentum lock.
- The visible action row, a Space scope for the preview, right-click menu.
- Wide two-column layout with the "up next" list.
- Tests:
  - one wheel notch moves exactly one card;
  - a burst of notches within 350 ms moves one card;
  - ↓/↑ page;
  - Space toggles the preview, not the main player, while on Explore.
- On Windows: one session of real previews, with clips changing as fast as
  the pool allows.

### U3. Sheets to menus and dialogs (3 days)

- `showAdaptiveModal`, with the nine sheets moved over (§3.6).
- "Add to playlist ▸" submenu with a "New playlist…" entry.
- Tests: on desktop every former sheet opens as a menu or dialog, Esc closes
  it and focus returns to the trigger. On Android they stay sheets.

### U4. Desktop full player (3–4 days)

- Fade route, Esc, F11 full screen (native: `SetWindowLong` plus monitor
  rect, through `aria/desktop`).
- Two-column layout at ≥1000.
- Scrub hover label, keyboard and wheel; player options as a menu.
- Tests: Esc closes the player, and the scrubber responds to the arrow keys
  and the wheel. Captures at 1440 and 1000.

### U5. Keyboard navigation (3–4 days)

- Focus traversal order for the shell and pages. Arrow navigation in lists,
  grids and shelves. Enter, Menu and Delete on rows. Type-ahead in Library and
  playlists. Search suggestions by keyboard.
- Visible focus rings from the tokens.
- Tests: the existing keyboard tests, extended to cover tabbing through the
  shell and playing the third row of a playlist with only the keyboard.
- Manual check with Narrator.

### U6. Desktop page layouts (4–6 days)

- Settings two pane and Equalizer mouse and keys.
- Detail pages as tables with sortable playlist columns.
- Intro as a centred card, with a grid taste picker.
- Optional Library two pane and two-row shelves, decided from captures.

### U7. Desktop conveniences (4–6 days)

- Multi-select with bulk actions.
- Drag and drop onto playlists, the queue and the bar.
- Mouse back and forward buttons.
- Ctrl+C copy and selectable lyrics.

Total: about 21–28 working days for U0–U6, plus U7.

## 7. Testing approach

- **Widget tests:**
  - drive a mouse with `tester.createGesture(kind: PointerDeviceKind.mouse)`
    (hover through `addPointer` and `moveTo`);
  - use `PointerScrollEvent` for the wheel;
  - send keys with `tester.sendKeyEvent`;
  - turn flags on with `Features.debugUse(Features.only({...}))`.
- **Phone unchanged:** each phase runs the existing phone tests and captures
  with the flags off. Diffs there are failures.
- **Desktop captures:** extend `screen_audit_test.dart` with a
  desktop-shell pass. Today its "desktop" size is the phone layout stretched.
- **Windows runs:** the integration tests already cover playback, and a short
  manual checklist per phase covers the parts that need a real window
  (hover feel, wheel feel, F11, Narrator).

## 8. Implementation decisions and verification

1. A single click plays a track. Ctrl-click toggles selection and Shift-click
   selects a range in collections and upcoming queue sections.
2. Windows touchscreens keep touch gestures. Mouse affordances follow the
   current input, and track drag and drop only accepts the primary mouse button.
3. Explore uses an up-next list beside the preview at wide sizes.
4. Settings uses two panes at wide sizes. Library keeps the existing
   responsive collection grid and list, with type-to-filter in both.
5. The desktop rollout includes bulk track actions, drop targets in playlists
   and the queue, and play-next drops on the playback bar. Mouse forward
   reopens detail pages visited through the app's detail navigation.

Use F11 to toggle the runner's full-screen mode. In a track menu, hover
**Add to playlist** or use Right Arrow to open the playlist submenu. Ctrl+C
on a focused track copies its title, artist and provider link when available.
Lyrics panels support text selection. The five desktop UI flags ship on Windows.

The Windows shell capture pass runs with:

```sh
flutter test test/desktop_visual_audit_test.dart --dart-define=CAPTURE_UI=true
```

It captures Home, Search and Library at 1440×900, 1000×800 and 520×800 on
Windows and at 390×844 with the desktop flags off under
`build/ui-review/dark`. The native full-screen check runs with
`flutter test integration_test/windows_fullscreen_test.dart -d windows`.
Let the test window float freely if a tiling window manager controls it.

## 9. Risks

- **Space conflicts.** Explore's preview and the main player both want Space.
  A page-level `Shortcuts` scope handles it. It is tested in U2.
- **Wheel behaviour varies** by mouse and driver (notched, free-spin,
  high-resolution). `DesktopPager` must page by gesture, not by distance.
  It is tested with a free-spin burst.
- **Android drift.** Every change is flag-gated and Android's shipped set is
  pinned. Shared widgets (`TrackRow`, `ArtworkCard`) get desktop affordances
  through `HoverReveal` and `InputModality`. Their phone build output must
  not change, and the phone captures check it.
- **Hover cost.** Hover state is local to each row or card and never reaches
  a view model.
