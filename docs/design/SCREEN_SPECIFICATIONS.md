# Screen specifications

Specs for the primary screens, in the Afridi Studio template. Behaviour and
data contracts belong to the feature docs (linked); these specs govern layout,
states, accessibility and motion. Secondary screens follow the rules in
[DESIGN_SYSTEM.md](DESIGN_SYSTEM.md) and the inventory in
[SCREEN_INVENTORY.md](SCREEN_INVENTORY.md).

Shared rules for every screen: canvas background (no artwork tint outside
Now Playing, album/playlist/mix headers and Explore); one ink primary action
per group; 48 dp targets; tooltips on icon buttons; both themes; text scale to
200 % without clipping essential content; reduced motion replaces movement with
instant state changes.

---

## Home

- **Goal and primary action:** start listening in one tap: quick picks, the
  "Made for you" card, shelves.
- **Routes:** tab 0 (`HomePage`). Signed-out/offline users see the same layout
  with cached or demo data.
- **Existing behaviour and data contract:** `MusicSession.homeFeed` (pure
  ranking in `home_feed.dart`); see [HOME_RECOMMENDATIONS.md](../HOME_RECOMMENDATIONS.md).
  Not changed by the migration.
- **Layout and components:** `Page` header (wordmark, gear) → chip row →
  quick picks (`_QuickPickTile`, 2-column grid on phone, surface tiles) →
  `_CuratedPlaylistCard` → shelves (`SectionHeading` + `ArtworkCard` rows) →
  artist strip. 32 dp between sections, 4 dp heading→content.
- **Adaptations:** phone 1–2 columns; tablet/desktop wider grids and
  `CollectionPreviewGrid`; compact desktop uses `_CompactQuickPick` and the
  desktop scale; TV keeps phone type with larger grids.
- **States:** loading (skeleton surfaces, no spinners over content), populated,
  empty (first run: taste prompt + Explore suggestion), offline (cached shelves
  + inline `Surface` notice), error per shelf (shelf hidden, others stay).
- **Feedback:** play starts immediately; mini player appears; row/card shows
  current state.
- **Accessibility:** cards announce title and subtitle; play buttons announce
  "Play <title>"; shelves are scrollable with keyboard on desktop.
- **Motion:** `Entrance` stagger (180 ms + 20 ms × index, capped) on first
  build only; press 100 ms.
- **Overrides:** curated card blends 20 % artwork colour into the surface —
  ambience, not accent (D5).
- **Acceptance:** screen audit `home` both themes, all sizes; `home_browse_test`,
  `quick_picks_test`.

## Search

- **Goal:** find a song, artist, album or playlist and play it.
- **Routes:** tab 1 (`SearchPage`), `MoodPage`.
- **Contract:** `SearchViewModel`; see [SEARCH_LIBRARY.md](../SEARCH_LIBRARY.md).
- **Layout:** filled search field (interactive surface, 12 radius) → recent
  searches / genre tiles (surface tile + 4 dp marker in provider colour) →
  results: top result (flat, 12 radius) then filter chips and `TrackRow`s.
- **Adaptations:** desktop search lives in the top bar (`GlobalSearchField`);
  results use track tables on compact desktop.
- **States:** empty query, typing (debounced suggestions), loading, results,
  no results ("No matches for …" + suggestion), offline, error with Retry.
- **Accessibility:** field labelled "Search songs, artists, albums"; clear
  button tooltip; results list order matches reading order.
- **Motion:** results cross-fade (`MotionSwitcher`, 180 ms).
- **Acceptance:** audit `search`, `search-results`, `search-empty`;
  `search_test`.

## Library and collections

- **Goal:** return to saved music; open a collection and play it.
- **Routes:** tab 3 (`LibraryPage`) → `CollectionPage` (album, playlist, mix,
  artist, favorites, recents, downloads, grids).
- **Contract:** `LibraryViewModel`, `library_feed.dart`.
- **Layout (collection):** `DetailFrame` with ambience from the collection's
  own cover (album/playlist/mix) or canvas (others) → `CollectionHeader`:
  cover (16 radius, artist circle), sentence-case kind label, H1/Display title,
  meta line, actions `Wrap`: ink **Play**, tonal **Shuffle**, tonal
  Save/Follow, download → rows.
- **Adaptations:** wide layouts put the cover beside the title (Display
  48/56); compact desktop uses track tables and the compact header.
- **States:** loading header skeleton, populated, empty ("Nothing here yet" +
  action), offline (downloaded only), error with Retry, download progress per
  row.
- **Accessibility:** header actions are buttons with text; follow state uses
  text + glyph, not colour.
- **Motion:** cover `Hero` from the card (250 ms); action state 180 ms.
- **Acceptance:** audit `library`, `album`, `artist`, `favorites`,
  `downloads`; `library_browse_test`, `collection_design_test`.

## Now Playing

- **Goal:** see and control what is playing.
- **Routes:** expand from the mini player (tap or swipe up) (`NowPlaying`),
  lyrics mode, queue.
- **Close:** the caret, back, or swipe down. While the page is scrolled to
  the top, a downward drag anywhere moves the whole player with the finger
  (top corners round, the page underneath shows through); release past
  120 dp or a downward fling over 700 dp/s closes it, otherwise it springs
  back. Content scrolled down scrolls back up first. A mouse never drags the
  player away (`_PlayerDragDismiss`, `_DismissScrollPhysics`).
- **Contract:** `PlaybackViewModel`; see [PLAYER_QUEUE.md](../PLAYER_QUEUE.md).
- **Layout:** header (collapse, like, more) → artwork up to 280 dp (68 % of
  width, at most 30 % of the screen height, at least 160 dp) so the seek
  and transport stay on the first screen → title H2 (2 lines) + artist
  Body → three-line lyrics preview (tap opens full-screen lyrics) →
  waveform seek with tabular times → transport: shuffle, previous, 72 dp
  ink play, next, repeat → secondary row of quiet icon buttons (Start
  radio, Lyrics, Sleep timer with the toggle dot, Queue) → up next
  preview.
- **Adaptations:** landscape/tablet side-by-side; desktop uses
  `NowPlayingBar` + `NowPlayingPanel`; compact play button 48 dp.
- **States:** loading (spinner inside the play button), playing, paused,
  buffering, failed (negative subtitle + retry), no track (empty).
- **Accessibility:** play button announces Play/Pause; seek is a slider with
  value text; shuffle/repeat announce state, and the dot is not the only cue
  (glyph weight + semantics).
- **Motion:** player open 350 ms; title `MotionSwitcher`; transport glyph
  morph; reduced motion snaps.
- **Overrides:** artwork ambience backdrop (D4); waveform is foreground, not
  accent.
- **Acceptance:** audit `now-playing`, `playback-failed`; `playback_dock_test`,
  `lyrics_position_test`.

## Settings and Appearance

- **Goal:** change preferences.
- **Routes:** gear → `SettingsPage` → Appearance, Playback, Equalizer,
  Widgets, Hidden music, Backup, About.
- **Layout:** grouped `SettingsRow`s with section labels; Appearance: Theme
  (System / Light "Studio Ivory" / Dark "Studio Obsidian", check-circle on the
  selected row) then Artwork (Artwork ambience switch).
- **States:** default, saving (instant, persisted debounced), unsupported
  feature rows hidden by `Features`.
- **Accessibility:** theme rows are selectable list tiles (`selected`);
  switches have labels.
- **Acceptance:** audit `settings`, `appearance`, `widgets`, `hidden-music`,
  `backup`; `library_browse_test` (ambience switch).

## Onboarding

- **Goal:** first launch to first song.
- **Routes:** `IntroFlow` (welcome, taste, building).
- **Contract:** `IntroViewModel`; see [ONBOARDING.md](../ONBOARDING.md).
- **Layout:** centred column, H1 title, Body copy, one ink primary action
  per step (Get started; Build my home), two-segment step bar on the
  taste step. The
  monochrome cover wall sits behind the welcome only; the taste and
  building steps are on the canvas (D13).
- **States:** taste picker chips (Trending worldwide, Top in ‹country›,
  genres), artist grid with portraits or initials (never song covers),
  selected/searching/offline; building progress.
- **Acceptance:** audit `intro`; `onboarding_test`.
