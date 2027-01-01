# Home and recommendations: current state and improvement plan

> Since 2027-01-01: Home ranking runs on the shared engine in
> `lib/app/recommend/`. [RECOMMENDER.md](RECOMMENDER.md) → Status takes precedence
> where this page differs.

Status: written 2026-12-19. **Phases 1, 2 and most of 3 are implemented** (see "Implemented" below). Sections 1 and 2 describe the code *before* those phases; Phases 3–5 are still a plan.

## Next: the learned taste engine

[TASTE_ENGINE.md](TASTE_ENGINE.md) adds an on-device model on top of this
ranking. T1 is built: song embeddings learned from sessions, playlists and
related lists, a taste fit term in discovery and shelf relevance, and the
*Sounds like _playlist_* shelf. T2 adds a learned ranker: Home logs what it
showed, labels it by what you then played, completed or skipped, and shifts its
scores by up to ±24 points. An MMR pass keeps Quick picks varied. Autoplay
ranks the endless queue by taste and session fit, and playlists get *Play its
vibe*. Daily mixes and the rest are still planned.

## Implemented (Phase 3: provider recommendations, Android)

Checked against the pinned InnerTubeX (`1956379e…`): it provides `home(params)` with `BrowsePage.chips`, `charts()`, `browsePage(id)` and a `WatchQueue.relatedBrowseId`. It has no dedicated new-releases call. **The Kotlin compiles, but the response shapes of these endpoints have not been run against YouTube on a device yet**; every call is time-bounded and falls back to the previous behaviour.

- **Related page.** The bridge call `relatedPage(videoId)` does one watch-queue request and returns the radio songs plus the sections of the song's Related page (similar songs, artists, playlists). `MusicSession` interleaves radio and similar songs into the seed's related list. It also keeps the similar artists and recommended albums/playlists per seed (`relatedExtras`, saved, trimmed with the related cache). Similar artists get a +16 discovery boost (the older "artist seen in related songs" boost stays at +12), and both feed the *Artists for you* and *Albums & playlists* grids. If the page fails, the plain radio (`relatedTracks`) and then a search are used as before.
- **Provider shelves.** `home` now returns `{sections, chips}`. Charts (`charts()`, up to two song sections, ids `charts-N`) replace the "Trending worldwide" and "Sounds around the world" keyword searches; the old trending search remains as a fallback only when charts return nothing. Shelf artists *and* albums/playlists (`DiscoverySection.collections`) now reach the Home grids.
- **Chips.** `HomeChipViewModel` holds the provider's mood/activity chips, the selected one and its shelves (10-minute cache, generation-guarded against stale responses, 30 s timeout). Home shows a chip row; choosing a chip **replaces the Home body in place** with that chip's shelves, and *All* (or the chip again) returns to the personal feed. Chips are **taste-matched**, because the provider's chip pages are regional trending lists: (1) for the listener's top three non-hidden artists, `MusicSession._tasteChipSections` searches `<artist> <chip>` (12 s timeout) and keeps only songs actually by that artist (`homeArtistParts` handles collaborations), giving shelves like *Relax · Travis Scott* that lead the page and still show if the provider call fails; (2) `chipPage` drops provider songs unless their artist is one the listener plays, a similar artist from a Related page, or an artist from related music of what they play, orders the rest by fit (provider order is the tiebreak), and keeps artist cards and albums/playlists only when they match those artists. A listener with no history sees the provider page unfiltered; when everything is filtered out the page says nothing in this mood matches yet. Hidden/disliked music is always removed. Known looseness: the weakest tier (related-music artists) can still surface adjacent artists; raise the tier threshold in `_computeChipPage` to make it stricter. Chips never touch taste, plays or the personal feed. Pull to refresh reloads the open chip; going offline leaves it. Chips are saved (`homeChips`) so the row shows at launch.
- **Region.** InnerTube already uses the device locale; charts follow it. A separate "content region" setting was not built.
- **Hidden artists** are now also removed from the Home artist grid (previously only tracks were filtered there).

Not built: *New releases from your artists* (the library only exposes an album year, not a date).

## Implemented (Phases 1 and 2)

- **Event log.** `ListeningEvent` (`music_entities.dart`) is recorded by `PlaybackViewModel` when a listen ends: `completed`, `partial` (qualified, then the listener moved on) or `skipped` (left before qualifying). The newest 500 events within 90 days are saved under `listeningEvents`. The playback state exposes them as `PlaybackState.events`.
- **Qualified plays.** With a real engine, a play counts (`playCounts`, `recentlyPlayed`) only after 30 s of *actually played* time, or half of a shorter track. Time is summed from engine position snapshots; seeks and pauses don't count. The simulated demo transport has no real listening, so it still counts a play immediately and records no events.
- **Scoring.** `ListeningProfile` (`lib/app/session/listening_profile.dart`) replaces the fixed familiarity formula: weights are 10 per completed play, 6 per partial, −6 per skip, decayed with a 14-day half-life, plus a stable like bonus (12) and onboarding-song bonus. Plays that predate the log are folded in as 30-day-old observations (the newest one placed by its position in `recentlyPlayed`). Disliked songs and heavily skipped artists are pushed out of discoveries.
- **Time windows.** Quick picks add 1.5× the last 7 days. New **Forgotten favorites** shelf: liked or repeatedly played songs not played for 30+ days.
- **Daypart.** Artists get up to a 15% boost for the current time of day (morning, afternoon, evening, night), only once there are 30 qualified plays. The weekday/weekend split from the plan was *not* built: it is too sparse at this volume.
- **Rotation.** Songs shown on Home the last three days are penalised, and exact score ties are broken by a stable per-day hash instead of insertion order. Yesterday's list is saved in `shownHistory`; today's list is overwritten on each recompute, so a feed never penalises itself within a day.
- **Negative feedback.** Track menu → *Not interested* / *Don't recommend this artist* (with Undo). Stored in `LibraryState.hiddenTracks` / `hiddenArtists`, saved, and listed with *Restore* in Settings → Hidden from Home. They're hard filters in the feed and in related-music warming.
- **Bounded candidates.** Home draws from evidence (plays, likes, playlists, queue, downloads), the taste song, provider shelves, related lists and the repository's own starting catalog; arbitrary old search results no longer count as discoveries. The saved `catalog` keeps referenced tracks plus the newest 600 others.
- **Memoised feed.** `MusicSession.homeFeed` caches its result and recomputes only when its inputs change (catalog, plays, events, queue, library, downloads, offline, taste song, related cache or the day). Playback state now keeps collection identity across progress ticks, and persistence skips position-only updates. `HomePage` no longer rebuilds on Search state.
- **Related cache.** Each seed stores a fetch time (`relatedFetchedAt`); lists older than 3 days are refreshed (a failed refresh keeps the old list), up to 8 seeds are warmed (taste song, recent, top-scored, one per top artist, likes), and only the 30 newest are kept.

Not yet done from these phases: `source` on events and recent collections/artists in *Jump back in* (needs the entry point passed through playback).

Tests: `test/home_signals_test.dart` (profile maths, event recording, hides, rotation, forgotten favorites, cache refresh, persistence and legacy snapshots).

## 1. How Home works today

### Data sources (all fetched on launch and on pull-to-refresh)

`MusicSession.refreshHome()` (`lib/app/session/music_session.dart`) runs three things in parallel:

| Task | What it fetches | Where |
| --- | --- | --- |
| `catalog.discover(query, personalized, seeded)` | **Provider shelves** come from native `home` (`CatalogBridge.kt`). That call does 4 hard-coded global *searches* ("Trending worldwide" = `global hit songs`, "New music", "Sounds around the world", "Artists to discover"), plus the anonymous InnerTube `home()` feed. A shelf that only holds an album or playlist is expanded into songs. **Personal search**: only when a `tasteSeed` exists, a plain search for `homeDiscoveryQuery` (for example `"<artist> <title> similar songs"`), stored as section `taste-seed`. | `catalog_view_model.dart`, `CatalogBridge.kt` `"home"` |
| `_warmRelatedTracks()` | Up to 5 seeds (taste seed, 3 recent, 3 most played, 3 likes) get a YouTube Music **radio** (`watchQueue(RDAMVM<id>)`) of at most 24 tracks. If the radio fails, a "similar songs" search is used. **The result is cached forever per seed.** | `music_session.dart` |
| `catalog.discoverItems(query)` | Typed artist/album/playlist search for the top taste artist, used for the "Artists for you" and "Albums & playlists" grids. | `catalog_view_model.dart` |

### Listening signals

Signals are kept in `PlaybackViewModel` and persisted in the `aria` JSON blob:

- `playCounts: Map<id,int>` goes up by 1 **as soon as a track reaches `playing`**. There is no play duration, no completion, no timestamp, and no skip signal.
- `recentlyPlayed: List<id>` holds **the last 12 unique tracks**, with no timestamps.
- `likes`, saved playlists, `tasteSeed` (the onboarding song) and search history.
- There is no "dislike", "not interested", "don't recommend this artist", or "hide" signal.

### Ranking (`lib/app/session/home_feed.dart`, the `homeFeed` getter)

A pure, synchronous projection over `availableTracks`, which is the **entire catalog of every track ever registered**, including all search results.

- `familiarity` = taste seed 24, plus 3 × min(plays, 20), plus 8 for a like, plus a recency bonus based on position in the 12-item list.
- `affinity[artist]` = sum of familiarity across that artist's tracks.
- `discoveryScore` = 3 × related-radio overlap, weighted by seed strength, plus 12 if the artist is a related artist, plus min(affinity, 40).
- Quick picks (6): familiar and recommended tracks alternate, with at most 2 per artist.
- Shelves, in order: *Jump back in* → up to 3 provider "trending/new" shelves (re-ranked by relevance) → *More like {seed}* (up to 2) → *From artists you return to* → *Discover something new* / *Start exploring* → *More from your library* → remaining provider shelves (up to 5 in total, ordered by relevance).
- The mix (up to 30) interleaves quick picks with discoveries.
- The artist and collection grids are built from track groupings and typed discovery items (8 each).

### Screen (`lib/presentation/views/home/home_view.dart`)

The screen shows, in order: the **"Curated & trending"** carousel (cards for the *personal* shelves only), each shelf as a heading with an 8-track strip, Quick picks placed after *Jump back in*, and then the **Artists for you** and **Albums & playlists** grids.

The page rebuilds on `catalog`, `listening`, `library`, `downloads`, `preferences` and `search` state, and **recomputes `homeFeed` on every rebuild**.

## 2. Problems that matter for daily use

Each problem is ranked by impact on someone opening the app every day.

1. **Skips count as plays.** A 3-second skip gives the same +3 familiarity as a full listen, and it also makes the track a related-radio seed. The feed learns from things the user rejected.
2. **No sense of time.** Recency is a 12-slot list and counts never decay. A song binged last spring outranks this week's songs forever, and Home looks the same day after day. Time-of-day and day-of-week habits (a morning commute versus evening wind-down) can't be learned because there are no timestamps.
3. **Related radios never refresh.** `_relatedTracksBySeed.containsKey` skips refetching, so "More like X" and discoveries freeze after the first fetch. On top of that, only 5 seeds are warmed.
4. **The catalog is the candidate pool, and it grows forever.** Every search result becomes a "discovery" candidate. These leak into *Discover something new* with a score of 0, ordered by insertion. The same unbounded catalog is persisted to SharedPreferences on every save, and `homeFeed` re-sorts it on every Home rebuild. The cost grows with usage.
5. **No negative feedback.** The user can't say "not this", so the only way to steer Home is to like or play more.
6. **Provider shelves are mostly searches, not recommendations.** "Trending worldwide" is a keyword search for `global hit songs`. The anonymous `home()` feed is regional and cookie-less. The real YouTube Music recommendation surfaces aren't used: song *related* pages, mood/genre chips, charts and new releases. Radio is used only as a related-track list.
7. **Little that is new on a return visit.** Without decay, rotation or freshness tracking, the same tracks show again and again in quick picks and shelves. There is no "already shown" memory.
8. **The Home view is broad.** It rebuilds on any search-state change, such as typing in Search, and recomputes the full feed.
9. **No daily-use entry points.** There's no one-tap "continue where I left off" (last queue/collection), no "daily mix" per taste cluster, no "forgotten favorites", and no mood or activity filter.

## 3. Research notes: what works elsewhere

- **YouTube Music and open-source clients built on InnerTubeX:**
  - Typical clients store an `Event` row per play (song id, timestamp, `playTime`).
  - Its *Quick picks* are radio/related tracks of the most-played songs **in a recent time window**, mixed with forgotten favorites (often played earlier, not recently).
  - Its Home also shows *Keep listening* (recent songs, albums and artists), *Similar to …* (from each top artist's related page) and the provider's chips.
  - ARIA's model is close to this. What's missing is the event log and the time window.
- **InnerTube surfaces available through the same client.** These need to be checked against the pinned InnerTubeX revision (`1956379e…`) before use:
  - `next(videoId)` → the "Related" tab browse endpoint, which returns *You might also like* songs, recommended playlists, similar artists and *About the artist*. This is richer than RDAMVM radio for "More like X", and it also gives artist and playlist cards.
  - `home(params = chip)` for mood/activity chips (Energize, Relax, Workout, Focus, Commute, …) and `home(continuation)` for more shelves.
  - `moodAndGenres()` / `browse(FEmusic_moods_and_genres_category, params)`, `newReleaseAlbums()`, and charts (`FEmusic_charts`).
  - `artistPage(id)` sections such as "Fans might also like" and singles.
- **Common patterns in daily-use recommenders** (Spotify Daily Mix / Release Radar, Apple Music "Replay"):
  - Exponential time decay on plays (a half-life of days to weeks).
  - Count a play only after about 30 seconds or about 50% of the track. Count a skip when the track is abandoned within about 30 seconds and it wasn't the user's last action.
  - Cluster taste by artist neighbourhood into 2–6 "mixes".
  - Rotate and penalise recently *shown* items so the feed changes daily.
  - Keep explicit negative feedback as a hard filter.
  - Build one candidate pool per surface instead of one global pool.
- **Licensing.** ARIA is GPL-3.0 (InnerTubeX is GPL-3.0). Reuse *ideas* from other clients, but write our own ranking code.

## 4. Plan

Every phase stays inside the existing architecture:
- Signals live in `PlaybackViewModel` / `MusicSession`.
- Ranking stays a pure projection in `home_feed.dart`, so it remains testable without the network.
- Provider calls go behind the domain repository contracts, with the Android work in `CatalogBridge.kt`.
- Nothing new runs on progress ticks.

### Phase 1: Trustworthy signals (Dart only, highest value)

1. **Listening event log.** Add `ListeningEvent { songId, artistKey, startedAt, listenedMs, durationMs, outcome: completed | skipped | partial, source: home|search|collection|radio|queue }` to `lib/domain/entities/music_entities.dart`.
   - Record one event per play generation when the track **changes or ends**, not on every tick.
   - The finalisation point is `PlaybackViewModel` at track change, end, or stop. Position is already in state there.
   - Keep the newest 500 events, or 90 days, in the persisted blob under a new optional `listeningEvents` key.
2. **Fix what counts as a play.** A *qualified play* is ≥30 s or ≥50% of the duration. A *skip* is under 30 s and under 50%, followed by next or another play.
   - `playCounts` becomes a derived view: qualified plays only, which keeps the old key compatible.
   - Migrate the existing `playCounts` as old events with an unknown time.
   - `recentlyPlayed` stays as the "Jump back in" source, but only qualified plays go into it.
3. **Negative feedback.**
   - Add "Not interested" (for a track) and "Don't recommend this artist" to the existing track action sheet. Both are stored in `LibraryViewModel` state as `hiddenTracks` and `hiddenArtists`.
   - Both act as hard filters in `homeFeed` and in related warming, and both can be undone in Settings → Library.
   - Count repeated skips of an artist (for example 3 or more within 7 days) as a soft penalty.
4. **Bound the candidate pool.** Home candidates should be: familiar tracks, related/radio results for current seeds, `taste-seed` results, provider shelf tracks and typed discovery.
   - Stop treating arbitrary past search results as discoveries.
   - Cap the persisted `catalog` to tracks that are referenced (likes, playlists, history, events, queue, downloads, current shelves and related lists) plus the newest N tracks (for example 1000).
5. **Memoise `homeFeed`.**
   - Compute it in `MusicSession` when its inputs change: events, likes, hidden items, catalog sections, related cache, offline/downloads. Cache it with an input version number.
   - Remove `SessionAspect.search` from `HomePage`, or narrow it to history only.

Tests: extend `home_personalization_test.dart` and `quick_picks_test.dart`. Cover:
- A skipped track doesn't become a seed and doesn't raise affinity.
- Hidden artists never appear.
- Old snapshots that have only `playCounts` still load.
- Search results alone don't fill *Discover something new*.

### Phase 2: Time-aware ranking and freshness

1. **Decayed scores.**
   - `trackScore = Σ events w(outcome) · 0.5^(age / 14 days)`, where completed = 1.0, partial = 0.4, skipped = −0.6. Likes add a constant that doesn't decay.
   - Build `artistAffinity` from decayed track scores.
   - Swap these in for `familiarity` and `affinity` in `home_feed.dart`. The ranking structure stays the same.
2. **Time windows for surfaces.**
   - *Quick picks* seed from the top tracks of the **last 7 days** and fall back to all time.
   - *Forgotten favorites* (new shelf): high all-time score with no play in the last 30 days.
   - *Jump back in* adds recent **collections and artists** as well as songs. This needs `source` and collection ids on events.
3. **Daypart context (light).** Take the hour-of-day histogram of each artist's qualified plays and give a small boost (for example ≤15%) to artists matching the current daypart (morning, afternoon, evening, night) and the weekday/weekend pattern.
   - Only apply this once there are at least 30 events.
   - Explanations must name it truthfully, for example "Often played in the evening".
4. **Rotation and shown-history.**
   - Keep the ids shown in quick picks and the first 8 of each shelf for the last 3 days, with a capped list and a date stamp.
   - Penalise repeats and add a daily deterministic shuffle among near-tied scores, seeded by date and user, so Home changes each day but stays stable within a day.
5. **Refresh related caches.** Store `fetchedAt` per seed. Refetch when older than 3 days or when the seed set changes. Keep the old list on failure. Raise the number of warmed seeds from 5 to about 8, taken from the decayed top tracks and top artists, still in parallel with timeouts.

Tests: deterministic clock injection (add a `DateTime Function() now` to `MusicSession`, defaulting to `DateTime.now`) and golden ranking fixtures.

### Phase 3: Better provider recommendations (Android first)

Add these behind optional domain interfaces in `music_repository.dart`, the same way `RelatedTracksRepository` is done, so the mock and other platforms keep working:

1. **`SongRelatedRepository.related(seed)`** returns `{songs, artists, playlists}` from the InnerTube *related* tab through a `relatedPage` bridge method. Use it for "More like X" (songs) and to fill the Artists and Albums & playlists grids with real recommendations instead of track groupings. Keep RDAMVM radio for endless mixes and pagination.
2. **Mood/activity chips.** Add `homeSections(params:)` and expose the provider's chips from `home()`. Show them as a chip row under the Home title. Picking a chip loads that chip's shelves into a separate catalog slot, re-ranked by affinity. It doesn't replace the personal feed and it is never persisted as taste.
3. **Replace keyword pseudo-shelves.** Swap the hard-coded "global hit songs" searches for charts and `newReleaseAlbums()`.
   - Use **New releases from your artists**: new-release albums filtered to artists with affinity, plus `artistPage` singles for the top 5 artists, refreshed at most once a day.
   - Keep a search fallback when those endpoints fail.
4. **Locale.** Pass the device locale/region to InnerTube (`hl`/`gl`) explicitly, instead of the current hard-coded "indian music" filter. A user setting for "Content region" should default to the device region.
5. Update `docs/STREAMING.md` (provider strategy) when this lands.

### Phase 4: Daily-use surfaces and UI

1. **Continue listening card** at the top of Home: the last queue or collection, with its position, and resume in one tap. `playbackQueue` and `playbackCurrent` are already persisted.
2. **Daily mixes (2–4).**
   - Cluster the decayed top artists by overlap in their related-artist and related-track sets (a simple greedy grouping is enough).
   - Each mix holds about 50% familiar tracks and about 50% related tracks from that cluster. Rebuild once a day.
   - Each mix opens through the existing `GeneratedPlaylistViewModel` with radio continuations.
   - These replace the "Curated & trending" carousel, which currently only re-shows the shelves below it.
3. **Section order by daypart and evidence.**
   - New users: chips → Start exploring → provider.
   - Established users: Continue → Quick picks → Daily mixes → New releases from your artists → More like… → Forgotten favorites → provider shelves.
4. **Feedback in the UI.**
   - Long-press on quick picks and shelf tiles opens the track action sheet, which has "Not interested".
   - Each shelf header gets a "Why this?" line, which already exists as `hint`.
5. **Explicit, honest explanations.** Every shelf hint must come from real evidence: a seed name, a time window or a chip. Don't make up moods.

### Phase 5: Measure (local only, no telemetry)

- Add a debug-only "Home diagnostics" page under Settings → System state. It shows:
  - event counts, qualified-play and skip rates
  - the quick-pick acceptance rate: the share of plays started from Home that were qualified
  - shelf-level start counts
  - the age of the related cache.
- Use this to tune the decay half-life, the skip thresholds and the rotation penalty on a real device over a week of daily use.

## 5. Suggested order and size

| Step | Scope | Risk |
| --- | --- | --- |
| 1.1–1.2 event log + qualified plays | `PlaybackViewModel`, persistence, tests | Low; Dart only, backward compatible |
| 1.3 negative feedback | Library state, action sheet, feed filter | Low |
| 1.4–1.5 bounded pool + memoised feed | `music_session.dart`, `home_feed.dart`, `home_view.dart` | Medium; touches persistence size |
| 2.x decay, windows, rotation, cache refresh | `home_feed.dart`, `music_session.dart` | Low/medium; pure ranking |
| 3.1 related page | Bridge + repo + feed | Medium; needs an InnerTubeX API check |
| 3.2–3.4 chips, releases, locale | Bridge + catalog + Home UI | Medium |
| 4.x continue card, daily mixes, layout | Home view + feed | Medium; UI review needed |
| 5 diagnostics | Settings page | Low |

Each step is its own commit (`feat(home): …`, `feat(playback): …`) and keeps `flutter test` passing in demo mode. Provider steps also need `integration_test/discovery_paging_test.dart` on an Android device.
