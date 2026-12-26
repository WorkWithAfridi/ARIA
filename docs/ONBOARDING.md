# Intro and onboarding: research and plan

This plan covers the first-run flow: what a new listener sees before Home, how
it explains ARIA, how it learns their taste, and the setup it offers. It
also covers what people who already use the app see after an update.

Read [DESIGN_SYSTEM.md](design/DESIGN_SYSTEM.md) first; every screen here follows it.
Taste seeding feeds [HOME_RECOMMENDATIONS.md](HOME_RECOMMENDATIONS.md) and
[EXPLORE.md](EXPLORE.md).

## Revision 2 (O5–O8): shorter, current, worldwide

Planned 2026-12-26 from a review of the Android build (Pixel 10 Pro
emulator). When this revision and the older sections below disagree, this
revision wins.

### Status (built 2026-12-26)

O5–O8 are built. The plan below stands except where this list says
otherwise.

- **Flow.**
  - `IntroStep` is `welcome, taste`; `IntroViewModel.pages` is 2.
  - The taste step's primary action is "Build my home" (key
    `intro-taste-continue`) and calls `finish`.
  - `continueWithoutPicks` now finishes straight away.
  - The tour and setup widgets are deleted.
  - `finish` waits at most 10 s for seeding.
  - **Deviation (2026-12-26, by request):** the welcome has only "Get
    started". "Import a playlist" and "Restore a backup" were removed
    from the intro; both remain in Library and Settings → Backup.
- **Chart.**
  - The core method is `chartArtists` (`ChartArtists.kt` parses the
    response; `AriaCore.loadChartArtists` posts the requests).
  - The Dart side has `ChartArtistsRepository` / `ChartArtists`, and
    `CatalogPlatform.chartArtists`.
  - The market order is Global, then the device's country, then US, GB,
    BR, KR, NG without repeats. So the listener's own market is always
    second in the blend.
  - `IntroViewModel.blendChartArtists` keeps 36 artists, and `countryChip`
    hides the country chip for an unlisted country or one that returned
    Global.
- **Cache.**
  - **Deviation:** the cache is its own preferences key,
    `aria.chartArtists`, not a field in the `aria` snapshot. Like
    `intro_version`, it is onboarding state that the session never needs.
  - Entries are reused for 24 h. A cache that lacks the current country's
    market is refetched.
- **Prefetch.** `IntroFlow.initState` calls `loadGenres()`, so the chart
  loads while the welcome is on screen.
- **Genres.**
  - Genre chips load on tap, through an Artists search for
    "‹genre› artists". The genre page's own artist links fill in when
    fewer than 6 come back.
  - `_artistsFromSongs` is used only in demo mode and offline.
- **Covers.**
  - `tool/demo_covers.py` draws the new `assets/artwork` set (needs
    Pillow).
  - `_IntroBackdrop` has a fixed blur of 3 and is shown only on the
    welcome. An `AnimatedSwitcher` fades it out on the other steps.
  - Recorded as D13 in `design/DESIGN_DECISIONS.md`.
- **Notifications.**
  - `MusicSession.download` asks once, when the first download starts
    (snapshot flag `notificationsAsked`), and only if the status is
    `denied`.
  - **Deviation:** there is no extra priming line. Tapping Download is the
    context, and the system dialog is the whole ask.
- **What's new v2.**
  - `whatsNewVersion = 2`; `whatsNewRows()` builds the rows per flag. It
    keeps a closing Explore row, because the sheet's action is "Try
    Explore".
  - `intro_version = 5`.
- **Verified.**
  - `onboarding_test` passes: 26 tests, including the blend, the country
    chip, the cache and the two-step widget flow.
  - `ChartArtistsTest` passes in the sidecar build.
  - A live sidecar call returned 40 artists for each of ZZ, US, GB, BR, KR
    and NG, plus 69 countries.
  - Screenshots of the welcome and taste steps were reviewed in both
    themes.
  - **Not run:** an Android device or emulator, and iOS.

### What is wrong today

1. **It is too long.**
   - The flow is welcome → tour → taste → setup → building: four screens and
     a wait before Home.
   - The tour is eight rows that nobody needs before their first song.
   - Setup asks about defaults that are already right: theme follows the
     system, quality is automatic, Wi-Fi-only is on.
   - The notification prompt fires before there is any download to show
     progress for.
2. **The picker always opens on "African".**
   - `IntroViewModel.loadGenres` takes the provider's "Genres" group, which
     is sorted A–Z (African, Arabic, Bengali, Bhojpuri…).
   - It then calls `selectGenre(tiles.first)`, so every listener everywhere
     starts on African music.
3. **The artist circles show song covers, not artists.**
   - Genre pages are mostly songs and playlists.
   - `selectGenre` turns songs into artists with `_artistsFromSongs`, which
     keeps the song as `SearchHit.song`.
   - `_ArtistTile` falls back to `Art(song: …)`, so the circles are cropped
     album and video thumbnails.
4. **The covers belong to an older theme.**
   - The wall behind every step uses the 12 bundled `assets/artwork` covers.
     These are from the first Stillwave commit (2026-12-16): flat
     brown/blue/orange shapes with their titles baked into the image.
   - Blurred behind the taste grid, they tint a monochrome app in colour,
     which breaks D5/D6 in `design/DESIGN_DECISIONS.md` (the shell is black
     and white; artwork colour only on Now Playing, headers and Explore).
     They also lower the contrast of the artist names.
5. **The copy is out of date.** The welcome, tour and What's new (v1) copy
   predate these features:
   - playlist import from Spotify, YouTube and YouTube Music (stable on
     every platform);
   - the parametric equalizer and headphone correction (it still says
     "10-band");
   - music files on the device (preview);
   - backup sources and "Try another source" (preview);
   - Discord on desktop.

   What's new v1 still announces the old navigation change.

### Research

- **YouTube Music charts have a worldwide artist list.** Probed live on
  2026-12-26 with an anonymous `browse` of `FEmusic_charts`:
  - The page has two shelves: "Video charts" and **"Top artists"**.
  - With no country selected it returns **Global**: 40 artists, each with a
    circle-cropped portrait (`MUSIC_THUMBNAIL_CROP_CIRCLE`, an `lh3` URL
    that resizes like other artwork) and a subscriber count.
  - The country menu lists Global plus 68 countries.
  - `formData: {selectedValues: ["GB"]}` returns that country's list (GB:
    Eminem, Mariah Carey, Ariana Grande, Drake, The Weeknd…).
  - A country that isn't listed (BD) silently returns Global.
- **"Global" alone still reads as regional.** The chart is ranked by
  YouTube views, so the global top 12 was mostly Indian and Latin artists
  (Alka Yagnik, Arijit Singh, Udit Narayan, Shreya Ghoshal, Fuerza Regida,
  Kumar Sanu, Anuel AA, Bad Bunny…). A "worldwide" row that feels
  worldwide needs a blend of several markets.
- **What we have today:**
  - InnerTubeX's `charts(params)` is
    `browsePage("FEmusic_charts", params)`. It has no `formData`, so it can
    only fetch Global.
  - The core's `loadHome` keeps only chart shelves that contain songs, so
    the artist shelf is dropped today.
  - The core already holds a ktor `httpClient`, so a direct charts POST
    with `formData` is a small addition that runs wherever the core does
    (Android, the desktop sidecar, iOS).
- **Shorter is better.** The research in §2 still holds: aim for under
  60 s, value first, ask only what changes the first screen.
  - Taste is the only question that changes Home; everything in setup can
    wait.
  - Spotify and Apple Music both open on popular artists in your market,
    not on a genre.
  - Ask for notifications in context: Android recommends prompting when the
    feature that needs them is used
    ([Android docs](https://developer.android.com/develop/ui/views/notifications/notification-permission#best-practices)).
- **Import beats questions** (Anghami, §2). Playlist import now exists and is
  stable, so a listener arriving from Spotify can skip the picker entirely.

### The new flow: two steps and a short wait

```
Splash → Welcome → Your artists → Building (≤ 10 s) → Home
```

Someone who taps Get started, picks three artists and taps Build my home
makes five taps and reaches Home in about 20 s.

**Step 1. Welcome**
- `BrandIcon` and the wordmark on the new monochrome wall (see O7).
- The title stays "All your music. Tuned to you."
- Three current lines, each behind its feature flag:
  - `music-notes`: "Millions of songs, no account needed"
  - `sparkle`: "Learns your taste on this device"
  - `queue`: "Bring your playlists from Spotify or
    YouTube". With `localLibrary`, it becomes "…and play your own music
    files".
- Actions:
  - `FilledButton.icon` "Get started";
  - `TextButton.icon` "Import a playlist" (new; opens the existing import
    sheet; when it finishes, its songs become the taste seeds and the flow
    goes straight to building);
  - `TextButton.icon` "Restore a backup" (as today; Android and desktop
    backup only).
- The chart request starts here in the background, so the grid is ready
  when they tap Get started.

**Step 2. Your artists** (needs at least one pick or "Continue without
picks", as today)
- Title "Pick a few artists you love". Subtitle "Three or more works best."
- Search field as today (artists first, then songs).
- **Chips, in this order:**
  1. **Trending worldwide** (selected by default). The blended chart list
     described below.
  2. **Top in ‹country›**. Only when the device locale's country is one of
     the chart countries and differs from Global. The country comes from
     `PlatformDispatcher.instance.locale.countryCode`; that is a locale,
     not a platform check, so the Features guard does not apply.
  3. The provider's genres, in the provider's order, after these two.
     Nothing loads until one is tapped.
- **Artist tiles always show the artist.**
  - Chart chips use the chart portraits.
  - Genre chips get their artists from an Artists search for
    "‹genre› artists" (`TypedMusicSearchRepository.searchItems(…,
    'Artists')`), which returns portraits, instead of `_artistsFromSongs`.
  - A hit with no portrait shows the initial, **never a song cover**. Drop
    the `Art(song:)` fallback from `_ArtistTile`.
- Related-artist expansion on pick stays as it is.
- The "Follow the artists I pick" switch stays.
- Footer: "3 picked" and `FilledButton.icon` "Build my home". This step now
  finishes the flow; there is no setup step after it.
- The grid sits on the plain canvas, with no wall behind it.

**Building**
- The same checklist, on canvas.
- The cap drops from 20 s to 10 s; Home fills in as shelves arrive.

**Moved out of the flow**
- **The tour.** Removed. The Explore hint on Home stays. The tour's rows
  become What's new v2 (O8) for existing users. A new listener finds each
  feature where it lives.
- **Setup.** Removed; the defaults stand:
  - Theme follows the system and artwork colours stay on, both as today.
  - The **notification** prompt moves to the first download, with the same
    one-line priming (`Feature.notificationPermission`).
  - The widgets row moves to What's new and Settings.
- The step bar becomes two segments ("Step 1 of 2").

### Trending worldwide: the data

- **Core** (`native/core`, shared by every platform that runs it):
  - New catalog method `chartArtists(countries: List<String>)`.
  - For each country it POSTs `browse` with `browseId: FEmusic_charts` and
    `formData.selectedValues = [country]` through the existing
    `httpClient`. The context matches InnerTubeX's WEB_REMIX client.
  - It parses the "Top artists" shelf: id, name, portrait through
    `officialArtworkUrl()`, and subscribers.
  - It returns `{country, artists}` per market, plus the chart's country
    list (code and name), parsed from the response rather than
    hard-coded.
  - The requests run in parallel with the usual `REQUEST_TIMEOUT_MS`. A
    failed market is skipped.
  - If InnerTubeX gains `formData` support later, switch to it. Offering
    it upstream is optional.
- **Blend** (pure Dart, testable):
  - Markets: Global (`ZZ`), US, GB, BR, KR, NG, plus the device country.
    That is 6–7 requests, about 40 KB each compressed.
  - Take the markets in turn, one artist from each, with Global first.
    Deduplicate by artist id, then by normalised name.
  - Keep 36.
  - A market that came back identical to Global (an unlisted country) adds
    nothing, and deduplication already handles it.
- **Cache:**
  - The blend and the device-country list go into the snapshot under
    `chartArtists` with a timestamp, and are reused for 24 h.
  - Replay introduction and a second install-day launch are instant.
  - Old snapshots without the key load unchanged.
- **Fallbacks:**
  - Without the core (just_audio-only builds) or after a failure, use the
    core's existing "popular artists worldwide" Artists search, which Home
    already runs for "Artists to discover".
  - Offline: the existing offline state, then "Continue without picks".
  - Demo mode: the local catalogue's artists, deterministic as today.
- **Contract:**
  - New optional repository interface `ChartArtistsRepository`
    (`chartArtists(countries)`), implemented by `YoutubeMusicRepository`
    through `CatalogPlatform`. `IntroViewModel` checks for it like it
    checks for `MoodsRepository`.
  - Home can later reuse it for a "Trending artists" shelf; that is out of
    scope here.

### O7. Covers that match ARIA

- **New monochrome set.**
  - Replace the 12 bundled covers with ink-on-paper designs: geometric
    rings, stems, waves and grids drawn from the logo's ring-and-stem
    language, in greys from `StudioPalette` only.
  - Square, with no baked-in titles (the UI already prints the song name)
    and no rounded corners in the bitmap (`Art` clips).
  - Generated by a checked-in `tool/demo_covers.py` next to
    `tool/brand_icons.py`, so they can be regenerated.
  - Two tones per cover so the light theme reads too.
- **Where they appear:**
  - the welcome wall;
  - demo mode across the app (the screen-audit screenshots);
  - placeholders where a provider has no artwork.

  Because demo mode is what the audit captures, the audit images update
  with this change.
- **The wall:**
  - Shown only on the welcome step (and the wide-window collage).
  - The taste and building steps sit on the canvas, which drops the blur-30
    pass. The `sharp` switch and the blur tween go.
  - This replaces the §5 rule "never a plain surface", which predates D5.
  - The drift stays, and stays static under reduced motion.
- **Option, not planned:** once a chart blend is cached, the wall could
  show those portraits in greyscale (`ColorFilter.matrix` with luminance
  weights). Real faces may feel warmer than shapes, but nothing would show
  on a first offline launch. Decide after O7.

### O8. Copy and What's new v2

- The welcome lines as above, each guarded by its feature flag.
- `IntroViewModel.whatsNewVersion` becomes 2, so existing users see the
  sheet once. It lists:
  - playlist import;
  - the new equalizer and headphone correction, behind `parametricEq`;
  - music files on the device, behind `localLibrary`;
  - backup sources and "Try another source", behind `providerChain`;
  - widgets, behind `homeWidgets`;
  - Discord, behind `discordPresence`.

  Each row shows only where its flag is on. The old navigation line is
  dropped.
- `intro_version` becomes 5. `wasCompleted` stays at ≥ 2, so nobody redoes
  onboarding.

### Phases

| Phase | Size | What | Tests |
| --- | --- | --- | --- |
| **O5** Shorter flow | medium | `IntroStep` becomes welcome, taste. Remove `_IntroTour` and `_IntroSetup` from the flow. Notification priming on first download. Import a playlist on welcome. Building cap 10 s. Step bar 1 of 2. | `onboarding_test`: two steps, back, Import path seeds and builds, restore path, permission asked on first download only, `wasCompleted` unchanged |
| **O6** Trending worldwide | medium | Core `chartArtists` with `formData`. `ChartArtistsRepository` and `CatalogPlatform` method. Blend and 24 h snapshot cache. Chip order: worldwide, your country, genres (lazy). Artist search for genres. No song covers on artist tiles. Prefetch from welcome. | Blend: round-robin, dedupe, unlisted country, missing portraits. View model: default chip, no genre loads before a tap, country chip only for listed countries, cache reuse, fallback search, offline. Core unit test against a saved chart response. Live probe on Android and the sidecar. |
| **O7** Monochrome covers | small–medium | `tool/demo_covers.py` and a new `assets/artwork` set. Wall on welcome only. Update `DESIGN_SYSTEM`/`SCREEN_SPECIFICATIONS`/`MIGRATION_STATUS`. | Screen audit `intro` in dark and light; reduced motion |
| **O8** Copy and What's new v2 | small | Welcome lines and the v2 sheet behind flags. | Gate: fresh install never, upgrade once, already seen never. Rows per platform. |

Order: O6 first, because it fixes the most visible problem and doesn't depend
on the others. Then O5, then O7 and O8 together.

### Guardrails for this revision

- The §7 rules stand: never redo onboarding, never block on the network or a
  permission, never start playback, and keep demo mode offline and
  deterministic.
- The chart requests carry no account or personal data. They are the same
  anonymous `browse` calls the catalog already makes.
- Never show an artist with a song or video thumbnail.
- No artwork colour behind the taste grid.

### Open questions

1. **Worldwide = blend or pure Global?** The plan blends six markets so the
   first row is not mostly one region. Pure Global is one request and is
   what YouTube calls worldwide.
2. **Drop setup entirely?** The plan moves notifications to the first
   download and trusts the defaults. The alternative is one optional
   "Theme" row on the taste step.
3. **Demo covers everywhere or intro only?** The plan replaces them
   everywhere, which is simpler and matches D6. The cost is an update to
   the audit images.

## Status (as built)

O1–O4 are built. Where the build differs from the plan below, this section
wins. Revision 2 above supersedes the step list, the background rule and the
genre default.

- **Flow.**
  - `IntroFlow` has four steps (`IntroStep`: welcome, tour, taste, setup) and
    then a building state while `IntroState.seeding`.
  - Steps change through an `AnimatedSwitcher` with a 24 dp slide. There is
    no `PageView` and no swiping, so the taste gate cannot be bypassed.
  - `PopScope` steps back through the flow.
  - Skip appears only on the tour.
- **Background.**
  - The album wall uses the **bundled demo covers** (`assets/artwork`), not
    provider tiles. Nothing is fetched before the listener has picked
    anything, and it works offline.
  - It is sharp (blur 3) on the welcome step and blurred (30) after, and it
    drifts over 90 s.
  - It is static under reduced motion. Widget tests must run with
    `disableAnimations`, or `pumpAndSettle` never settles.
- **Taste.**
  - The genre chips are the "Genres" group from `MoodsRepository`. The first
    genre loads on its own.
  - Picking an artist inserts up to 3 artists from a "Fans might also like" /
    "Similar" section of the artist page right after it.
  - Search shows artists (`TypedMusicSearchRepository`, category `Artists`)
    and then songs.
  - At least one pick is required, or "Continue without picks".
  - Demo mode builds the grid from the local catalogue's artists.
- **Seeding** (`MusicSession.seedTaste`).
  - The songs come first: picked songs, then the artists' top 3 songs taken
    in turn.
  - The first becomes `tasteSeed`. Up to 7 more go to `extraTasteSeeds`
    (snapshot `tasteSeeds`).
  - Home adds the extra seeds and their radios, interleaved, to its seed
    candidates. The first 3 are warmed.
  - Explore's `tasteSeeds()` includes all of them.
  - Picked artists are followed when the switch is on, which is the default.
  - **No separate "prior" for unfollowed artists**: their songs still seed
    Home and Explore. This is a deviation from §4.
- **Setup.**
  - Theme uses `ChoiceChip`s, not a segmented button (the design system
    has no outlined controls).
  - Artwork colours, high quality and Wi-Fi-only are switches.
  - On Android 13+ there is a notifications row backed by
    `aria/permissions` (`AriaPermissions.kt`), and the manifest
    now declares `POST_NOTIFICATIONS`.
  - The widgets row opens the Widgets page directly.
- **Building.** A three-line checklist driven by `seedTaste` progress (1
  after the artist songs load, 2 after Home is seeded). It has a 20 s cap.
- **After onboarding.**
  - `intro_version = 4`, and `whats_new_version` is set, so first installs
    never see What's new.
  - The session arms `exploreHint` (snapshot key): a one-time Surface notice
    on Home with Open and Dismiss.
- **What's new.**
  - `IntroState.whatsNew` is set when the intro was already completed and
    `whats_new_version < IntroViewModel.whatsNewVersion` (1).
  - `EntryPage` shows the sheet once; "Try Explore" switches tab.
- **Restore a backup** on the welcome step (Android) reuses
  `confirmBackupRestore` (now shared with the Backup page). It then takes up
  to 5 liked songs as picks and jumps to setup.
- **Replay introduction** (`MusicSession.replayIntro`) keeps the current
  seeds and followed artists pre-selected.
- **Also:**
  - The splash uses theme colours.
  - The Backup and Widgets settings pages no longer sit on filled cards.

## 1. What is there today

Files:
- `lib/presentation/views/intro/intro_view.dart`: `EntryPage`, `SplashPage`,
  `IntroFlow`, `_IntroSongPicker`, `IntroArtwork`.
- `lib/presentation/viewmodels/intro_view_model.dart`: `IntroViewModel` and
  `IntroState`.
- `MusicSession.seedHomeFromSong` and the `tasteSeed` field.
- Tests in `test/onboarding_test.dart`.

### Flow
1. **Splash.** At least 450 ms: a black screen with the wordmark, over the
   saved song's backdrop if there is one.
2. **Three swipe pages.**
   - "A home that gets you."
   - "Keep what moves you."
   - "Start with one song."

   Each page has a fanned stack of three demo covers, a coloured icon badge, a
   title and a paragraph. A "Skip intro" link jumps to the picker.
3. **Song picker (page 4).**
   - "What's your recent listening vibe?", with a search field and up to 12
     song results to pick from. Picking one is required.
   - "Build my home" calls `seedHomeFromSong(song)`, then writes
     `intro_version = 3` and `welcomed = true`.
4. **Home.** Seeded from that single song.

Settings → "Replay introduction" runs the flow again.

### Problems

**Content: it says little about the app.** The pages are generic. None of
these is mentioned:
- streaming the whole YouTube Music catalogue with no account;
- the Explore feed;
- endless radio after any song;
- downloads that play offline;
- synced lyrics;
- the 10-band equalizer;
- Android widgets;
- library backup;
- taste that stays on the phone.

Pages 1–3 delay value: three screens to swipe before the one that matters.

**Taste: one song is a weak start.**
- Home's first day and Explore both lean on that single `tasteSeed`. One
  pick can also be a one-off ("a song on repeat") rather than a taste.
- Research (below) points to **artists** as the stronger cold-start signal,
  and to a few picks rather than one.
- There is no way to pick without typing. You must already know what to
  search for.
- No path exists when search fails or the device is offline. The listener is
  stuck on page 4 with "Could not search for songs". Demo mode works only
  because the mock repository answers.

**Setup is missing.**
- Theme, streaming quality, Wi-Fi-only downloads and dynamic colour sit in
  Settings, and a new user never sees them.
- On Android 13+ the notification permission is never asked for.
  - Media-session notifications are exempt, so playback controls still show.
  - Download progress notifications are hidden without it, so downloads look
    silent.
- No mention that a backup can be restored. A returning user on a new phone
  has to finish onboarding first, then find Settings → Backup.

**Design-system deviations** (`DESIGN_SYSTEM.md` §1–§3, §8):
- `IntroArtwork` uses `Material(elevation: 6)` with a literal black shadow.
  The rule is no elevation.
- Titles use a raw `fontSize: 30`; the allowed sizes stop at 28.
- `FilledButton` without an icon is used for the primary action; Phosphor
  icons go through `fromMaterialIcon`.
- The page dots use `dividerColor`. The splash uses `Colors.black`.
- The demo `songs` covers stand in for artwork in live builds as well. On a
  real install they are placeholders, not the listener's music.
- The flat, artwork-led background used everywhere else is absent; the
  intro sits on a plain surface.

**Behaviour.**
- System back on pages 2–4 leaves the app instead of going to the previous
  page.
- After an update, existing users never hear about new features (Explore,
  the new navigation, backup files), because `wasCompleted` skips everything.

## 2. Research notes

- **Ask for taste early, but briefly.**
  - Apple Music asks for genres and artists before "For You" to avoid a cold
    start ([HAX toolkit example](https://www.microsoft.com/en-us/haxtoolkit/example/apple-music-g10-a-avoid-cold-starts-by-eliciting-user-preferences/)).
  - Spotify's onboarding is an artist picker that expands with related
    artists as you tap
    ([analysis](https://medium.com/@smarthvasdev/deep-dive-into-spotifys-user-onboarding-experience-f2eefb8619d6)).
  - YouTube Music has published work on choosing which preference questions
    to ask new users ([ICML 2023](https://icml.cc/virtual/2023/29091)).
- **Artists carry a strong signal.** Artist identity carries collaborative
  signal that content features miss ([arXiv 2604.07090](https://arxiv.org/html/2604.07090)).
  A few artists beat one song as a seed.
- **Import beats questions.** Anghami found that importing music was one of
  the most used onboarding features ([Anghami engineering](https://talks.anghami.com/?p=501)).
  Our equivalent is "Restore a backup", which already exists.
- **Value first, short, skippable.**
  - Onboarding exists to shorten time to the first real value
    ([Appcues](https://www.appcues.com/blog/mobile-onboarding-best-practices)).
  - Avoid welcome screens with no clear purpose
    ([Toptal](https://www.toptal.com/designers/ux/user-onboarding-best-practices)).
  - Most people expect onboarding to take 60 s or less
    ([Clutch survey](https://clutch.co/app-developers/resources/mobile-app-onboarding-survey-2017)).
  - Let people try the app before asking for anything
    ([UXCam](https://uxcam.com/blog/better-mobile-onboarding.md)).
- **Notifications on Android 13+.**
  - `POST_NOTIFICATIONS` is a runtime permission.
  - Media-session notifications are exempt.
  - Foreground-service notifications are not; without the permission they
    only show in the Task Manager
    ([Android docs](https://developer.android.com/develop/ui/views/notifications/notification-permission)).
  - So ask only for downloads, with a one-line reason first (priming). Never
    block on it.

## 3. The new flow

Five steps, about 45–60 s, each skippable except the taste pick. A thin step
bar at the top (four segments, `primary` for done, `surfaceContainerHigh` for
the rest) replaces the dots.

### Step 1. Welcome
- **Background:** a slow-drifting mosaic of real album art.
  - Online: covers from the provider's mood/genre tiles, fetched once and
    cached.
  - Offline and demo: the bundled demo covers.
  - Under the same blur and gradient as `TrackBackdrop(extendCover: true)`,
    so it matches the rest of the app. Static under reduced motion.
- **Content:**
  - `WaveMark` and the wordmark.
  - The promise: **"All your music. Tuned to you."**
  - Three short lines, each with a Phosphor icon:
    - `music-notes`: "The whole YouTube Music catalogue, no account needed"
    - `sparkle`: "A home and feed that learn what you love"
    - `download-simple`: "Downloads, lyrics and a 10-band equalizer"
- **Actions:**
  - `FilledButton.icon` "Get started" (arrow-right).
  - `TextButton.icon` "Restore a backup" (file-arrow-up). It opens the
    existing SAF restore with its preview. On success it jumps to step 4
    with taste already known.

### Step 2. What's inside (feature tour, one scrolling page)
One page, not three swipes. Flat rows: an icon, a 15/600 title and a
one-line subtitle. Grouped under two `SectionTitle`s:
- **Listen**
  - Home: "Mixes and shelves built from your listening, refreshed daily"
  - Explore: "Swipe through clips of songs picked for you. Like, follow or
    play the full song"
  - Endless radio: "Every song keeps going with similar music"
  - Lyrics: "Synced lyrics that follow along"
- **Keep**
  - Library: "Likes, playlists, albums and artists you follow"
  - Downloads: "Save songs as MP3 to play offline" (Android)
  - Widgets: "Control music from your home screen" (Android)
  - Backup: "Save your library to a file and restore it anywhere"
- A short privacy line in `bodySmall`: "Your listening history and taste stay
  on this phone. ARIA has no servers and no account."
- `FilledButton.icon` "Continue". "Skip" in the header from here on.

### Step 3. Your taste (required: at least one artist or song)
- **Title:** "Pick a few artists you love". Subtitle: "Three or more works
  best. You can change this any time by listening."
- **Genre chips** (horizontal, `ChoiceChip`):
  - The provider's "Genres" tiles (`MoodsRepository.moodGroups`), cached a
    day.
  - Selecting one loads its page and shows its artists. Before any chip is
    picked, "Popular" shows artists from the first few genres.
  - Offline: hidden.
- **Artist grid:**
  - Round avatars (circles are for artists, per the shape rules) with the
    name under them, 3–4 columns.
  - Tapping toggles a check overlay plus `primary` ring; state changes by
    icon, not colour alone.
  - Tapping an artist also inserts up to 3 of their related artists right
    after it (from the artist page's "Fans also like" section,
    `ProviderCollectionRepository`). This is the Spotify pattern: the grid
    adapts as you pick.
- **Search field** at the top ("Search artists or songs"):
  - Results show artists first (round), then songs (`TrackRow` style).
  - A song pick works like today's seed and shows as a chip under the field.
- **Footer:**
  - "3 picked" count.
  - `FilledButton.icon` "Continue", enabled at 1 pick.
  - A "Follow the artists I pick" `SwitchListTile`, on by default. Picked
    artists become followed artists (`SavedCollection kind: 'Artist'`), which
    Library, Explore's Following arm and `ListeningProfile.followedArtists`
    already use.
- **Offline or failed:**
  - An `EmptyView` with "You're offline". Actions: "Retry" (tonal) and
    "Continue without picks" (text).
  - The second goes on with no seed. Home shows its existing cold-start
    content and Explore its empty state.

### Step 4. Make it yours (setup, all optional, defaults pre-set)
Flat rows, the same widgets as Settings:
- **Theme:** Dark / Light / System (segmented), and "Colours from artwork"
  switch.
- **Streaming quality:** the existing choices.
- **Download over Wi-Fi only:** switch.
- **Notifications** (Android 13+ only, if not granted):
  - a row "Show download progress", with a tonal "Allow" button that triggers
    the system prompt;
  - the subtitle explains that playback controls work either way;
  - once granted the row shows a check.
- **Widgets** (Android): a row "Add a widget to your home screen" that opens
  the Widgets page after onboarding. It is not pinned from here: one thing
  at a time.

`FilledButton.icon` "Build my home".

### Step 5. Building
- A full-screen state on the blurred mosaic, with a live checklist (each line
  turns into a check):
  - "Finding artists like Arijit Singh"
  - "Building your mix"
  - "Getting Explore ready"
- It is driven by real progress from the seed calls, with a 20 s cap. On a
  timeout it goes to Home anyway: the shelves fill as they arrive.
- It ends on Home.
- Home shows one dismissible hint card above the first shelf: "Try Explore:
  swipe through songs picked for you" with a `TextButton` "Open Explore". It
  is shown once. There is no multi-step coach-mark tour.

### Returning users: "What's new"
- When `whats_new_version` is behind and the intro was already completed, show
  a bottom sheet once after launch. It lists:
  - the new navigation: Player in the middle, Settings in Library;
  - Explore;
  - backup files;
  - Hidden music;
  - widgets.
- Actions: `FilledButton.icon` "Try Explore", and `TextButton` "Close".
- It never shows on first install (onboarding covers it).

### Splash
- Uses `colorScheme.surface` instead of `Colors.black`.
- Same wordmark, plus `WaveMark` with a single calm pulse.
- The 450 ms minimum stays (it hides the restore).

## 4. State, data and engine changes

- **`IntroState`:**
  - `step` (0–4) replaces `page`;
  - `pickedArtists` (`SearchHit`) and `pickedSongs` (`Song`);
  - `genres` and the selected genre, the artist grid and the expanded
    related artists;
  - `followPicked` and `building` progress.
- **Seeding:**
  - `seedHomeFromSong` becomes `seedTaste(songs, artists)`.
  - Each picked artist adds its top 3 songs (artist page) as seed songs.
  - Home's starting shelves use all seeds round-robin.
  - Explore's `tasteSeeds()` already includes `tasteSeed`; it reads the
    list instead.
- **Persistence:**
  - New optional `tasteSeeds` (list of songs) and `tasteArtists`.
  - Old snapshots with a single `tasteSeed` restore as a one-item list, and
    it is still written for one release so a downgrade keeps working.
  - `intro_version = 4`. `whats_new_version` is a new int key.
  - `wasCompleted` is unchanged (≥ 2), so existing users never redo
    onboarding.
- **Profile prior:**
  - Picked artists feed `ListeningProfile.followedArtists`.
  - If the listener turns "Follow" off, they still go in as a decaying prior
    of about 0.5 of a completed play, with the same half-life. Real listening
    takes over within days.
- **Back button:** `PopScope` steps back through the flow and exits only on
  step 1.
- **Replay introduction:**
  - It keeps the current library.
  - The taste step shows existing picks pre-selected.
  - "Build my home" re-seeds without clearing history.

## 5. Design rules applied

- Background: blurred artwork plus gradient (as `TrackBackdrop`), never a
  plain surface. Content is flat on it, with no cards or elevation.
- Type: titles `headlineLarge` (28); subtitles `bodyLarge` in
  `onSurfaceVariant`; row titles 15/600.
- Buttons:
  - one `FilledButton.icon` per step;
  - `TextButton` for Skip, Restore and "Continue without picks";
  - `FilledButton.tonalIcon` for "Allow" and "Retry".
- Icons: Phosphor names directly, 20 in buttons, 24 in rows. New SVGs:
  `arrow-right`, `bell`, `globe`, `lock-simple`, `check`. Check which
  already exist before adding.
- Motion:
  - `Entrance` for step content;
  - a horizontal slide of 24 dp between steps, 280 ms, `easeOutCubic`;
  - the mosaic drift is under 1 px per frame;
  - everything static under reduced motion.
- Layout:
  - Phones use a single column; the step bar and actions sit fixed outside
    the scrolling area.
  - At ≥ 760 dp, step 1 is two-column (mosaic left, copy right). Steps 2–4
    are a 640 dp centred column; the artist grid has 5–6 columns.
- Accessibility:
  - The step bar is announced as "Step 2 of 4".
  - Artist tiles are `Semantics(button, selected)` with the name.
  - Large text wraps (no fixed heights).
  - Focus moves to the step title on each step.
- Voice: short, sentence case, no exclamation marks (DESIGN_SYSTEM §6).

## 6. Phased plan

### O1. Foundations and look (medium)
1. The new `IntroFlow` shell: step bar, blurred mosaic background, back
   handling, Skip, and the slide transition.
2. Step 1 Welcome and step 2 feature tour, with the final copy.
3. Splash on theme colours. Remove `IntroArtwork`'s elevation and the raw
   font sizes.
4. Tests: step navigation, back button, Skip, reduced motion, large text
   at 320 × 640 and tablet.

### O2. Taste picker (large)
1. Genre chips and the artist grid from `MoodsRepository` and artist pages.
   The tap-expands-related behaviour. Mixed search (artists, then songs).
2. `seedTaste(songs, artists)` with round-robin Home seeding, plus the
   `tasteSeeds` and `tasteArtists` snapshot fields with `tasteSeed` back-compat.
3. Follow picked artists (switch). The profile prior when it is off.
4. Offline and failure path ("Continue without picks").
5. Tests:
   - picking, the related expansion, the minimum of one pick;
   - seeding with several seeds;
   - a restored old snapshot;
   - the offline path;
   - Explore reading the seeds.

### O3. Setup and building (medium)
1. Step 4 rows reusing the Settings view models.
2. Android 13+ notification prompt behind a small `aria/permissions`
   method (or the activity's `requestPermissions`). Add
   `POST_NOTIFICATIONS` to the manifest.
3. Step 5 progress checklist with real progress and the cap. The one-time
   Explore hint on Home.
4. "Restore a backup" from step 1 (reuses `BackupFiles` and the preview
   dialog).
5. Tests: defaults written, permission row hidden on non-Android, hint
   shown once, restore skipping to step 4.

### O4. What's new (small)
1. `whats_new_version` gate and the sheet. Never on first install.
2. Tests for the gate (fresh install, upgrade, already seen).

### Order
O1 → O2 → O3 → O4. O4 can ship alone first if you want existing users to
hear about Explore sooner.

## 7. Guardrails

- Never redo onboarding for existing users (`wasCompleted` ≥ 2 stays true).
- Never block on the network or a permission. Every step has a way forward.
- Onboarding must not start playback. `playback.prepare` stays idle as today.
- Demo mode stays fully offline and deterministic.
- Old snapshots load unchanged. New fields are optional.
- Keep it under about 60 s for someone who just taps Continue and picks three
  artists.

## 8. Open questions

1. **"No ads" claim.** Previews and streams come without ads today, but I
   would not promise it in copy. The plan says "no account needed" only.
   Keep it that way?
2. **Follow picked artists by default?** The plan says yes (switch on), so
   Library and Explore's Following mode have content from day one.
3. **Genre source.** The provider's "Genres" tiles are regional (they follow
   the device locale). That is fine for a picker the listener drives, but
   say if you would rather start from search only.
