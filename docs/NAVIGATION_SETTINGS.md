# Navigation redesign and settings page fixes: research and plan

This plan covers:
1. The new bottom navigation: Home, Search, Player, Library, Explore. Settings
   moves to a gear icon in the page header, where the "Stillwave" wordmark is
   today.
2. Fixes for three settings pages that feel unfinished: **Library backup**,
   **Hidden from Home** and **Home screen widgets**.

Explore itself (the swipe feed and its engine) is planned in
[EXPLORE.md](EXPLORE.md). Read [DESIGN_SYSTEM.md](design/DESIGN_SYSTEM.md) before any
of this; every screen below follows it.

## Status (as built)

N1 and N2 are built. Where the build differs from the plan below, this section
wins.

- **Navigation.**
  - Tabs are `home=0`, `search=1`, `library=2`, `explore=3`. The tab is not
    persisted, so no old value needs mapping.
  - Player is the middle slot. It opens the player route and is disabled
    until a song is loaded.
  - `Page` shows a back button whenever its route can pop.
  - The Settings gear (`SettingsButton`, key `open-settings`) is only in the
    Library header, at every width. Every other page, Explore and detail
    headers included, keeps the "Stillwave" wordmark in the top-right corner.
  - Explore's blurred artwork is drawn by the shell behind the safe area, so
    it runs under the status bar.
  - No "Coming soon" placeholder: Explore shipped with N1.
- **Library backup.**
  - A summary card with counts and "Last backed up".
  - "Save backup file" and "Restore from file" use the system file picker
    through `stillwave/backup` (`StillwaveBackupFiles.kt`), which has no
    storage permission and can target Drive.
  - A restore preview dialog comes first.
  - Copy/paste lives in an expander.
  - `lastBackupAt` is persisted.
  - Auto Backup rules (`backup_rules.xml` and `data_extraction_rules.xml`)
    include only `FlutterSharedPreferences.xml`.
  - **Share was dropped:** the file picker already reaches Drive and other
    document providers, and sharing a large text through an intent can hit
    the binder limit.
  - The "Automatic backup" row is a plain note: apps cannot read the system
    backup switch.
- **Hidden music.**
  - Renamed, with Artists and Songs sections, catalog artwork for known
    songs, per-row Restore with Undo, and "Restore all" with a confirmation.
  - `hiddenAt` was **not** added: songs list newest first by insertion order,
    and artists list by name.
- **Widgets.**
  - Flutter-drawn previews, using the current song in Now playing.
  - Add passes a `successCallback`. The resulting broadcast reaches Dart as a
    `pinned` event (filtered out of widget commands) and shows a snackbar.
  - `placed()` refreshes on open and on resume, and also counts as
    confirmation on launchers that never fire the callback.
  - After 8 s with no answer, a help card appears. On Xiaomi, Redmi and
    POCO it explains the "Home screen shortcuts" permission and has an "Open
    permissions" button (the MIUI permission editor, falling back to app
    details).
  - A placed widget gets a "Widget settings" button
    (`WidgetConfigActivity`).
  - New bridge methods: `placed`, `info`, `openPermissions`, `configure`,
    behind the `WidgetPinning` interface.

## 1. What is there today

### Navigation
- `AppNavigation` (`lib/presentation/widgets/common_widgets.dart`) draws a
  64 dp `NavigationBar` with labels hidden: Home, Search, Library, Settings,
  then a spinning record that opens the player route.
- Wide layouts (≥760 dp) use a `NavigationRail` with the same four tabs.
- `NavigationViewModel.select` accepts tabs 0–3. `Shell` maps them onto an
  `AnimatedTabStack` of `HomePage`, `SearchPage`, `LibraryPage` and
  `SettingsPage`.
- Every top-level `Page` and every `DetailFrame` header ends with
  `Brand(showMark: false)`, the "Stillwave" wordmark. On a phone it is
  clipped ("Stillwa…") whenever the HyperOS edge panel is showing.
- Tab numbers are also used by the widget open handler (`selectTab(1)` for
  Search), Home's "search" shortcuts, Library's "Find music" button and the
  screen-audit test.

### Settings pages (captured in demo mode, phone size, dark)

**Library backup** (`LibraryBackupPage`)
- Copy only puts a text blob on the clipboard. There is no file to save, no
  share sheet, and no restore from a file.
- The "Copy backup" button shows a **music-note icon**:
  `Icons.copy_all_outlined` is missing from the Phosphor map, so it falls back.
- It never says what the backup contains (how many likes, playlists and so on)
  or when you last made one.
- Restore merges silently, with no preview of what will be added.
- It is built with `DetailFrame(section: true)`, which has **no app bar, so
  there is no back button** on a pushed page.
- Android Auto Backup is already on by default (no `allowBackup` in the
  manifest). That copies the whole `stillwave` preferences blob to Google
  Drive, including download URIs that are invalid on a new phone. Nothing in
  the app mentions or controls this.

**Hidden from Home** (`HiddenRecommendationsPage`)
- It uses `Page`, the top-level tab frame, so it **has no back button** either.
- Rows are bare text ("Glass Tides · Nora Vale" / "Song"). There is no artwork,
  no sections and no date.
- There is no "Restore all" and no undo after restoring.
- It does not say what hiding affects. Hiding should cover Home, autoplay and
  Explore.

**Home screen widgets** (`WidgetsPage`)
- **Tapping Add appears to do nothing.** `requestPinAppWidget` returns `true`
  as soon as the launcher *accepts the request*. Then:
  - HyperOS shows its own sheet, or places the widget silently;
  - the app gets no callback, so it never says "Added";
  - the user has to leave the app to find out.
- When the MIUI "Add shortcuts to Home screen" permission is off, the request
  fails silently or after a 3 s auto-deny. The page cannot tell which happened.
- There is no preview of either widget. Each row is a title, a sentence and an
  "Add" button.
- It does not show which widgets are already on the home screen, and offers no
  way to change their settings.
- The title style is smaller than the other pages.

## 2. Research notes

- **Pin feedback:** `AppWidgetManager.requestPinAppWidget(provider, extras,
  successCallback)` takes a `PendingIntent` that the launcher fires **after**
  the widget is placed. That is the only reliable "it worked" signal.
  `getAppWidgetIds(provider)` gives the count of placed widgets, so the page
  can show "On your home screen" after a resume.
- **HyperOS:** pin requests need the "Add shortcuts to Home screen" permission
  (app op 10017), which is not a runtime permission. We cannot read it
  reliably, but on Xiaomi devices (`Build.MANUFACTURER == "Xiaomi"`) we can
  give a hint and a button to the app's permission screen
  (`miui.intent.action.APP_PERM_EDITOR`, falling back to
  `Settings.ACTION_APPLICATION_DETAILS_SETTINGS`).
- **Files without plugins:** the Storage Access Framework (`ACTION_CREATE_DOCUMENT`
  / `ACTION_OPEN_DOCUMENT`) needs no permission and no new Flutter plugin.
  It goes through `MainActivity` with an activity-result callback on the
  existing `stillwave/downloads` channel, or a small new `stillwave/files`
  channel. Sharing uses `ACTION_SEND` with a `FileProvider` URI. The downloads
  code already shares audio this way.
- **Auto Backup:** `android:dataExtractionRules` (API 31+) and
  `android:fullBackupContent` (older) can include the library preferences and
  exclude `stillwave_widgets`, caches, and the download-file map. Then a new
  phone restored from Google backup gets likes and playlists back for free.
- **Navigation:** Material 3 recommends a navigation bar of 3–5 destinations,
  each one top-level and peer. Settings is not a peer destination, so it goes
  in the top app bar. The player is an action that opens a full-screen route,
  not a tab, so it keeps its own behaviour even when it sits in the middle of
  the bar.

## 3. Navigation design

### Phone (bottom bar, 5 slots, labels hidden as today)

| Slot | Destination | Icon (Phosphor light) | Behaviour |
| --- | --- | --- | --- |
| 1 | Home | `house` | Tab 0 |
| 2 | Search | `magnifying-glass` | Tab 1 |
| 3 | Player | spinning record (current art) | Opens the player route. Dimmed and disabled when nothing is loaded. Not a tab. |
| 4 | Library | `music-notes` | Tab 2 |
| 5 | Explore | `sparkle` (new SVG), filled variant when selected | Tab 3 |

- The selection hairline skips the Player slot. Today's `AnimatedAlign` maths
  assumes the record is last, so it needs a small mapping from tab to slot.
- Entering Explore makes the bar float over the feed: transparent, with a
  scrim from the feed's bottom gradient. Explore stays full-bleed, like
  TikTok, while keeping the app's bar. The mini player is hidden on Explore;
  see EXPLORE.md.
- Tooltips and semantics labels stay on every slot (labels are hidden
  visually).

### Wide (rail)
- Same order. Player becomes the rail's leading record button; Settings is the
  rail's trailing gear.
- Explore renders as a centred phone-width column (max 480 dp) with the
  backdrop blurred around it.

### Settings entry point
- A new `PageHeaderActions` widget replaces `Brand(showMark: false)` in `Page`.
  It shows a 48 dp `IconButton` with the `gear-six` icon, tooltip "Settings",
  which opens `SettingsPage` as a pushed route through `DetailFrame`, with a
  back button.
- Pushed pages (`DetailFrame`) drop the wordmark completely. Their right side
  is free for page actions.
- The wordmark stays only on the splash and intro screens.
- `SettingsPage` itself changes from a tab (`Page`) to a pushed `DetailFrame`.

### State and compatibility
- `NavigationViewModel.select` accepts 0–3, now meaning Home, Search,
  Library, Explore. Settings is no longer a tab index. Any old persisted or
  remembered tab 3 meant Settings, so it maps to Home once.
- Add named helpers so callers stop using numbers: `showHome()`,
  `showSearch()`, `showLibrary()`, `showExplore()`, `openSettings(context)`.
  Update the widget open handler, Home, Library and the tests.
- The widget and shortcut open target `settings` (new) pushes Settings.

## 4. Settings page fixes

All three move to `DetailFrame` (with the back button) and the design system's
row and button roles.

### Library backup
- **Summary card at the top:** "Your library: 128 likes · 6 playlists ·
  14 saved albums · 9 artists followed · 3 hidden", plus "Last backup: 3 days
  ago (file)" or "Never backed up".
- **Primary actions:**
  - `FilledButton.icon` "Save backup file" opens the SAF create dialog and
    writes `stillwave-backup-YYYY-MM-DD.json`;
  - `FilledButton.tonalIcon` "Share", for the share sheet (Drive, email, chat).
- **Restore:**
  - `FilledButton.tonalIcon` "Restore from file" opens the SAF picker;
  - a **preview sheet** follows: "This adds 40 likes, 2 playlists (Evening,
    Gym), 5 albums. Nothing is removed." with Cancel / Restore;
  - the result appears as a snackbar with counts.
- **Text fallback:** "Copy as text" and "Paste text" go in an expander called
  "Other ways", for platforms without SAF and for the existing format. The
  format is unchanged, so old text backups still restore.
- **Automatic backup row:** "Android backs up your library to your Google
  account" (on/off reflects the system setting; tap opens backup settings).
  Backed by new `dataExtractionRules` / `fullBackupContent` XML that include
  the `stillwave` preferences and exclude download URIs, widget state and caches.
- Fix the icon: map `copy_all_outlined` and add `file-arrow-down`,
  `file-arrow-up` and `share-network` SVGs.
- Persist `lastBackupAt` (new optional snapshot field; old snapshots load
  without it).

### Hidden from Home
- Rename it **"Hidden music"**, with the subtitle "Not shown on Home, in Explore
  or in autoplay". The behaviour is unchanged; Explore reads the same lists.
- **Two sections, Artists and Songs**, each with a count. Rows use the shared
  `TrackRow` styling: 48 dp artwork (catalog art if the track is known,
  otherwise the placeholder); artist rows use the round avatar.
- A trailing `TextButton` "Restore" on each row. Each restore shows a snackbar
  with **Undo**.
- An app bar action "Restore all" with a confirm dialog.
- Store `hiddenAt` per entry as a new optional map, so rows can sort newest
  first. Old snapshots without it sort by name.
- The empty state stays, with clearer copy.

### Home screen widgets
- **Live previews:** each widget gets a card with a Flutter-drawn preview that
  matches the real layout. It uses the current song's artwork and seed colour,
  so you see your widget, not a stock image. Under it are the name, the sizes
  it supports ("Resizes from 2×1 to 4×4"), and the button.
- **Pin feedback:**
  1. Tap "Add to home screen".
  2. The button shows "Check your home screen…" with a small progress ring.
  3. The native `successCallback` broadcast reaches Dart through the widgets
     channel as `pinned(widget)`.
  4. The card shows "Added ✓", a snackbar confirms, and the placed count
     updates.
  5. If nothing arrives in about 8 s, show an inline hint: "Didn't appear?
     Long-press your home screen → Widgets → Stillwave". On Xiaomi devices
     also show "Allow Stillwave to add to the home screen" with a button to
     the app's permission editor.
- **Placed state:** a new bridge method `placed()` returns the count for each
  widget, checked on page open and on app resume. "On your home screen (2)"
  shows with a tonal "Settings" button that opens `WidgetConfigActivity` for
  the most recently placed id.
- A collapsible "Add it yourself" section with three short steps, for
  launchers that do not support pinning (`isRequestPinAppWidgetSupported` is
  false: the Add button is replaced by these steps).
- The header uses the standard `DetailFrame` title style.

## 5. Phased plan

### N1. Navigation (medium)
1. Add the `sparkle` and `sparkle-fill` SVGs; tab helpers on
   `NavigationViewModel` / `MusicSession`; map the old tab 3 to Home.
2. `AppNavigation`: the new slot order, the Player slot in the middle (disabled
   with no song), the hairline mapping, and rail leading/trailing items.
3. `PageHeaderActions` (gear) replaces `Brand` in `Page`. `DetailFrame` drops
   the wordmark. `SettingsPage` becomes a pushed `DetailFrame`.
4. Explore tab placeholder (until E1 lands): an empty state with "Coming
   soon"; behind a flag so it never ships empty.
5. Update the callers that pass tab numbers, the widget open handler (add
   `settings`, `explore`), and the tests (`screen_audit_test`,
   `widget_test`, `accessibility_test`).
6. Verify: phone, tablet and desktop captures; TalkBack labels; the device.

### N2. Settings pages (medium)
1. Backup: summary, SAF save/restore with a preview, share, the text
   fallback, `lastBackupAt`, and backup-rules XML. Tests for the preview
   counts and old-format restore.
2. Hidden music: sections, artwork, undo, restore all, `hiddenAt`. Tests for
   undo and restore-all.
3. Widgets: previews, `successCallback` → `pinned` event, `placed()`, the
   timeout hint, the Xiaomi permission hint, and the manual steps. Device test
   on HyperOS: tap Add and confirm "Added ✓" appears.

### Order
N1 before E1 (Explore needs its slot). N2 is independent and can go first if
you want quick wins.

## 6. Guardrails

- No new Flutter plugins for files or sharing; use platform intents behind the
  existing bridge pattern.
- Snapshot changes stay backward compatible (`lastBackupAt` and `hiddenAt` are
  optional).
- Never auto-restore or overwrite: restore only adds, after a preview.
- Keep tooltips and semantics on icon-only navigation.
- Run `dart analyze`, the suite (compare with the baseline), and
  `assembleDebug`. Use phone and desktop captures for UI review.
