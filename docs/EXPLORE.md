# Explore: a swipe feed for new music: research and plan

> Since 2027-01-01: Taste fit, source learning and song matching in Explore run on the shared engine in
> `lib/app/recommend/`. [RECOMMENDER.md](RECOMMENDER.md) → Status takes precedence
> where this page differs.

Explore is a new bottom-bar tab. It is a full-screen, vertically swiped feed of
song previews picked for your listening, one song per screen, without end.
- Swipe up for the next song, down for the previous one.
- Like, follow the artist, save, or jump into the full song from the card.
- Everything runs **on the device with free, public sources**. There is no
  paid API and no server of ours.

Read with [HOME_RECOMMENDATIONS.md](HOME_RECOMMENDATIONS.md) (the listening
profile this builds on), [PLAYER_QUEUE.md](PLAYER_QUEUE.md) and
[STREAMING.md](STREAMING.md) (stream resolution and Media3),
[DESIGN_SYSTEM.md](design/DESIGN_SYSTEM.md) and
[NAVIGATION_SETTINGS.md](NAVIGATION_SETTINGS.md) (where the tab goes).

## Status (as built)

E0–E3 are built. E4 is not started. Where the build differs from the plan
below, this section wins.

- **E0 spikes.**
  - Heat markers: `next` with the WEB client returns "Most replayed" data for
    music videos. It sits under
    `frameworkUpdates.entityBatchUpdate.mutations[].payload.macroMarkersListEntity.markersList.markers[]`,
    about 100 markers of `{startMillis, durationMillis,
    intensityScoreNormalized}`, with the millis as strings. Checked on
    2026-12-20 with a public video id. The bridge method `hook` on
    `aria/catalog` walks the JSON for those keys, so the exact path
    may move without breaking it.
  - Samples browse id: not looked at; not needed.
  - Preload: **a pool of three ExoPlayers instead of
    `DefaultPreloadManager`.** Media3 is at 1.12.0-rc01, so the manager is
    available. The pool is simpler to reason about with SABR, and swiping
    back to the previous card is instant. Revisit if memory becomes a
    problem.
  - Swipe-to-sound latency on the Xiaomi: not measured yet. It needs a device
    session; see "Still to verify".
- **Playback.**
  - Android: `AriaPreviewPlayer.kt` (channels `aria/preview` and
    `aria/preview/events`), with the methods `load`, `play`, `pause`,
    `resume`, `release {keep}` and `stop`. The planned `setFeed`/`play(index)`
    API was not used.
  - Clips are 30 s, with a 350 ms fade in, a 900 ms fade out, an optional
    loop and audio focus.
  - Desktop uses `JustAudioPreviewEngine`; demo mode and tests use
    `DemoPreviewEngine`.
  - The contract is in `lib/domain/playback/preview_contracts.dart`.
- **Engine.**
  - `ExploreEngine` (`lib/app/session/explore_engine.dart`) and
    `ExploreSources` (`explore_sources.dart`).
  - Six arms (radio, session, related, mood, fresh, following), chosen by
    Thompson sampling. The Beta statistics decay with a 14-day half-life.
  - **Every arm starts from your own listening.** No charts, trending,
    regional or generic mood pages are used (a test guards this):
    - **Mood** ("Right now") plays radio from favourites whose artists you
      play at this time of day (`daypartBoost`).
    - **Fresh** goes one hop out from a favourite through its related
      artists, keeping only artists not yet in your profile.
    - With no taste at all, Explore shows its empty state instead of falling
      back to global content.
  - MMR re-ranking plus the hard rules: no artist again within 5 cards,
    at most 3 cards in a row from one seed, at most 30% known songs.
  - 30-day seen cooldown.
- **Hook order:** heat-marker peak (between 8% and 85% of the song), then the
  synced-lyrics chorus (the first repeat of the most repeated line), then 30%
  into the song. Each start is clamped so the whole clip fits.
- **Feedback.**
  - Dwell rewards: under 3 s → 0, under 10 s → 0.25, ≥ 20 s → 0.75.
  - Like, follow, save, full play or replay → 1. Not interested → 0.
  - Previews go into the listening log as `ListeningEvent(explore: true)`
    (JSON `x`), weighted 0.3 in `ListeningProfile`.
- **UI** (`lib/presentation/views/explore/explore_view.dart`).
  - The rail has Like, Follow (disabled without an artist id), Save and More.
    More holds loop, play next, copy link, go to album, Not interested and
    Don't recommend artist.
  - Double-tap likes, with a heart burst. Tap pauses; long-press opens More.
  - "Play full song" starts radio from the song and opens the player.
  - Mode chips: For you, Fresh, Mood, Following.
  - Cards sit in a centred 480 dp column on wide screens.
- **Lifecycle.**
  - Explore plays only while its tab is selected, the app is visible and no
    other screen covers it.
  - Coming back while the main player is playing waits for a tap instead of
    cutting the song off.
- **Persistence:** `exploreSeen`, `exploreArms`, `exploreMode`, `exploreLoop`
  (all optional).
- **Not done:**
  - E3's Ken Burns motion, artwork pre-cache for the next cards, and TalkBack
    custom scroll actions (the pager is reachable with standard scroll
    gestures).
  - All of E4.
- **Still to verify on a device:** swipe-to-sound latency, the hook on real
  songs, and audio focus with calls.

## 1. What we already have

- **Candidates, for free:** InnerTubeX (the open-source library we
  already ship) exposes:
  - `next`, for radio and up-next lists;
  - `browse(browseId, params)`, the generic call;
  - search, artist pages ("Fans might also like") and moods & genres pages.
  
  The bridge already offers `radio`, `relatedTracks`, `relatedPage`, `moods`,
  `moodPage`, `artist` and `home`. Generic `browse` also reaches
  `FEmusic_charts` and `FEmusic_new_releases_albums`.
- **Taste, on the device:** `ListeningProfile` gives:
  - decayed track scores, artist affinity and skip pressure;
  - the time-of-day boost;
  - likes, followed artists and the onboarding seed.
  
  `home_feed.dart` already turns this into Quick picks.
- **Negatives:** hidden tracks and artists, skips (with skip pressure), and
  "Not interested".
- **Playback:** Media3 on Android, with SABR and pre-resolve for gapless.
  `just_audio` / `media_kit` elsewhere. Synced lyrics are fetched and cached.
- **Colour:** `TrackThemeViewModel` turns artwork into a seed colour.

## 2. Research: engines and APIs

| Source | Cost / licence | What it gives | Verdict |
| --- | --- | --- | --- |
| **YouTube Music through InnerTubeX** | Free; open-source client (already in the app) | Radio from any song, related artists, mood/genre pages, charts, new releases, full streams | **Main source.** No new dependency, and every result is playable. |
| YouTube Music "Samples" | Free in the YTM app | Google's own short-clip discovery feed, personalised per account | Its browse id is not documented in any open client, and it is tied to a signed-in account. A spike only; do not depend on it. |
| YouTube "Most replayed" heat markers | Free; in the `next` response for well-viewed videos | Where listeners replay a song, which is usually the hook | **Use as the clip start when present** (spike to confirm the field for music videos). |
| ListenBrainz / Troi (MetaBrainz) | Open source, open data | Similar artists, LB Radio, popularity | Optional enrichment later. LB Radio now needs a logged-in token, and Labs endpoints change. Needs MusicBrainz ids we do not have. |
| Last.fm API | Free key; terms limit commercial use; not open source | Similar tracks and artists, tags | Not used: it needs a key and terms, and adds little over YTM radio. |
| Deezer public API | No key for catalog reads; terms unclear | 30 s MP3 previews, related artists, artist radio | Not used: we already stream full songs; it would only add a second catalogue to match against. |
| Spotify Web API | Recommendations and related-artists endpoints closed to new apps since Nov 2024 | — | Not usable. |
| Audio embeddings (Essentia, open models) | Open source (AGPL) | Sound-alike similarity | Too heavy to decode and analyse on a phone per card. Out of scope. |
| Media3 `DefaultPreloadManager` | Open source (Media3) | Preloads the next and previous items in a swipe feed, sharing the player's components | **Use on Android** for instant swipes. |

**Conclusion:** there is no free hosted "recommendation engine" to call that
fits this app. The solid approach, used by most open-source players, is:
1. generate candidates from YouTube Music's own similarity graph (radio,
   related artists, moods);
2. rank them on the device against the listening profile we already keep;
3. learn from each swipe in real time with a small exploration/exploitation
   loop.

It is free, private (nothing leaves the phone beyond the YTM requests we already
make), and explainable ("Because you like Lil Peep").

## 3. The experience

### One card = one song
- **Full-bleed artwork**, slowly scaling (Ken Burns, off with reduced motion),
  over a blurred backdrop tinted with the track's seed colour. A bottom
  gradient scrim keeps text readable.
- **Bottom left:**
  - the title (`titleLarge`, two lines);
  - the artist (tap opens the artist page);
  - a one-line reason chip ("Because you like Juice WRLD", "Trending in your
    mood", "New from an artist you follow").
- **Right rail**, 48 dp targets with tooltips and counts hidden:
  - **Like** (heart, fills with the accent; double-tap the card also likes);
  - **Follow artist** (artist avatar with a "+" badge that turns to a check);
  - **Save** to a playlist (bookmark, opens the existing playlist sheet);
  - **More** (share, Not interested, Hide artist, Go to album).
- **Bottom:**
  - a thin progress line for the clip;
  - a `FilledButton.tonalIcon` **"Play full song"**: plays this song in the
    main player with an autoplay queue seeded from it, then leaves Explore for
    the player.
- **Gestures:** tap to pause or play; long-press opens the More sheet; swipe
  up for next, down for previous. Swipe left/right does nothing (no accidental
  tab changes).
- **Clips:** 30 s from the hook, a short fade in and out, then auto-advance.
  A setting allows "Loop clip" instead.

### Around the feed
- **Header (overlay):** "Explore", plus a small mode chip row:
  - **For you** (default);
  - **Fresh** (only artists you have never played);
  - **Mood** (picks a YTM mood page);
  - **Following** (new and deep cuts from followed artists).
- **Bottom bar:** floats over the feed (transparent, scrim). The mini player
  is hidden here, because the feed is the player.
- **Main player:** entering Explore pauses it and remembers it; leaving
  Explore offers "Resume what you were playing" in the mini player. The main
  queue is never replaced unless you tap "Play full song".
- **Offline:** an empty state explains that Explore needs a connection and
  links to Downloads.
- **Cold start (no history):** uses the onboarding seed, then charts and moods,
  and learns from the first swipes.
- **Wide screens:** a centred 9:16 column with the blurred art around it.

### Design-system fit
Flat and artwork-led, theme tokens only, Phosphor light icons (filled variant
only for the active heart), `FilledButton` roles as in DESIGN_SYSTEM.md, motion
through `app_motion.dart`, reduced motion respected, and every icon labelled
for TalkBack. Swipes also work with TalkBack scroll actions.

## 4. The engine

```
seeds ──▶ candidate sources ──▶ filter ──▶ score ──▶ diversify ──▶ buffer (≥8 ready)
  ▲                                                                    │
  └──────────── session feedback (dwell, like, follow, skip) ◀────────┘
```

### 4.1 Seeds
- **Long-term:** the top tracks and artists by `ListeningProfile` score, likes,
  followed artists, and the onboarding seed.
- **Session:** every Explore card you liked, followed, saved, played in full,
  or listened to past 20 s becomes a seed straight away. This is what makes
  the feed "drift" with you, as TikTok does.
- Seeds are sampled, not taken top-down, so the same five songs do not drive
  everything. The chance of each seed is proportional to its score, with a
  small floor.

### 4.2 Candidate sources ("arms")
| Arm | Source | Typical share |
| --- | --- | --- |
| A. Radio from long-term seeds | `radio` / `relatedTracks` on a sampled seed | 35% |
| B. Radio from session seeds | the same, on this session's positives | 25% (grows as you swipe) |
| C. Related artists | artist page "Fans might also like", then their top songs | 15% |
| D. Mood/genre | a `moodPage` matching your daypart and top moods | 10% |
| E. Fresh and trending | `FEmusic_charts` / new releases, filtered by affinity | 10% |
| F. Following | new and less-played songs from followed artists | 5% |

The shares are **learned**, not fixed. Each arm keeps a Beta(α, β) reward
estimate, and Thompson sampling picks which arm fills the next slot. Arms that
produce likes and long listens get more slots; arms that get skipped fade, but
never to zero, so there is always about 10–15% exploration.

### 4.3 Filters
- Hidden songs and artists, and anything marked Not interested.
- **Seen recently:** every card shown is stored with a timestamp and not shown
  again for 30 days. Liked cards are exempt in the Following mode.
- **Novelty target:** at least 70% of cards are songs you have never played
  (Fresh: 100%, and also artists never played).
- Not a song: under 60 s, over 10 min, or with titles that look like a podcast,
  full album, live stream or "1 hour loop".
- **Duplicates:** the same normalised title and artist ("sped up", "slowed",
  "remix" and "lyrics" variants collapse unless the original was disliked).

### 4.4 Score
For each candidate *c*:

```
score(c) =  1.0 · sourceStrength      (how strongly its seeds rank; more seeds that produce it = higher)
          + 0.6 · artistAffinity       (known artist, capped so Explore stays new)
          + 0.8 · sessionMomentum      (similarity to this session's positives: shared seed, artist, related artist)
          + 0.3 · daypartBoost         (from ListeningProfile)
          + 0.2 · freshness            (recent release / chart presence)
          − 1.0 · skipPressure(artist)
          − 0.7 · fatigue              (same artist shown in the last 8 cards; same seed in the last 4)
```
The weights are starting values. They live in one place and have tests, like
`home_feed.dart`.

### 4.5 Diversify
Fill the buffer with a greedy re-rank (maximal marginal relevance). The next
card is the best score minus a penalty for similarity to the last few cards:
same artist, same seed, same arm. Hard rules: no artist twice within 5 cards,
and no more than 3 cards in a row from one seed.

### 4.6 Implicit feedback (the learning signal)
| Signal | Meaning | Reward |
| --- | --- | --- |
| Swiped away in < 3 s | Strong no | 0 (arm β+1), artist skip pressure |
| 3–10 s | Weak no | 0.25 |
| > 20 s or the full clip | Yes | 0.75 (becomes a session seed) |
| Replayed, or swiped back to it | Strong yes | 1 |
| Like / Save / Follow | Explicit yes | 1, plus the matching library action |
| Play full song | Strongest | 1, plus a seed with double weight |
| Not interested / Hide artist | Explicit no | 0, and filtered forever |

- Rewards update the arm (α += r, β += 1 − r) and the session seeds straight
  away. The next refill reflects them within a card or two.
- Explore listens are logged as a new listening-event kind, `explore`, with a
  low weight, so a 20 s preview does not count like a full play on Home.
  Likes and follows count fully everywhere.
- The arm estimates persist across sessions with gentle decay (a half-life of
  about 14 days), so the feed remembers what works for you.

### 4.7 Infinite feed and speed
- **Buffer:**
  - keep at least 8 scored, filtered cards ready;
  - refill in the background when 5 remain;
  - each source request has a timeout, and a failed arm is skipped for that
    refill;
  - nothing runs on playback progress ticks.
- **Pre-resolve:** resolve streams for the next 2 cards and the previous card
  through the existing `resolve` path, and keep resolved URLs for their
  lifetime. On Android, `DefaultPreloadManager` preloads about 5 s of the next
  card and about 3 s of the previous one, so a swipe starts sound in under
  about 200 ms.
- **Clip start ("the hook"),** first hit wins:
  1. YouTube "Most replayed" heat-marker peak from the `next` response, if
     present;
  2. a chorus estimate from synced lyrics: the most repeated line group,
     starting a line earlier;
  3. 30% into the song, kept between 20 s and (duration − 35 s).
  
  The result is cached per song.
- **Memory:** keep at most 30 cards behind you (older ones are dropped and can
  be fetched again), and decode artwork at screen size only.

### 4.8 Playback architecture
- **Android:** a second, lightweight ExoPlayer, the `AriaPreviewPlayer`:
  - in the playback service process, with no `MediaSession` and no
    notification;
  - it shares the SABR and HTTP data-source factory with the main player, so
    every stream type works;
  - it pauses on leaving the tab, the app going to the background, audio-focus
    loss, or a call.
  
  Channel `aria/preview`: `setFeed(items)`, `play(index, startMs)`,
  `pause`, plus events for position, ready and error. The main queue and its
  media session are untouched.
- **Other platforms:** a second `just_audio` player with the same contract
  behind a `PreviewEngine` interface in `lib/domain/playback/`.
- **Demo mode:** a timer-driven fake `PreviewEngine`, so tests stay offline.

### 4.9 Ownership
- `ExploreEngine` (`lib/app/session/explore_engine.dart`): pure scoring,
  filtering and diversity, plus the arm statistics. No I/O; fully unit-tested.
- `ExploreViewModel` (`lib/presentation/viewmodels/explore_view_model.dart`):
  - holds the buffer and the current index;
  - drives the refills through the repository and the preview engine;
  - records feedback.
- `MusicSession` creates it and pauses or resumes the main player around it.
- **Persistence:** new optional snapshot fields: `exploreSeen` (id → time,
  capped at 2,000), `exploreArms` (α, β per arm), `exploreMode`. Old snapshots
  load without them.

## 5. Phased plan

### E0. Spikes (small, before building)
- Does `next` return heat markers ("Most replayed") for music-video ids with
  our client? Record the field path or drop the step.
- Is there a YTM "Samples" browse id we can call without an account? For
  information only; not part of the plan.
- Media3 version in the app: confirm `DefaultPreloadManager` is available, or
  plan the bump.
- Measure: resolve time per song, and time from swipe to sound with and without
  preload, on the Xiaomi.

### E1. Feed and playback (large)
1. `PreviewEngine` contract: Android `AriaPreviewPlayer` + channel,
   `just_audio` fallback, demo fake.
2. `ExploreViewModel` with a simple source (radio from top seeds), the seen
   filter, a buffer and pre-resolve.
3. The Explore screen: a vertical `PageView` of cards, the right rail (like,
   follow, save, more), tap to pause, "Play full song", progress line, scrim,
   empty and offline states.
4. Pause and remember the main player on enter; offer resume on leave.
5. Tests: buffer refill, seen filter, pausing the main player, widget tests for
   the rail actions (demo mode).

### E2. The engine (medium–large)
1. `ExploreEngine`: arms A–F, the score, MMR diversity, hard rules and the
   novelty target, with unit tests in the style of `home_feed_test`.
2. Implicit feedback, Thompson sampling, session seeds, the `explore` listening
   event, and persisted arm statistics.
3. Reason chips from the arm or seed that produced each card.

### E3. Hook and polish (medium)
1. Clip start: heat markers (if E0 passes), then the lyrics chorus, then the
   heuristic; cached.
2. `DefaultPreloadManager` tuning; artwork pre-cache for the next two cards.
3. Modes: For you, Fresh, Mood, Following.
4. Motion: card transitions, the heart burst on double-tap, Ken Burns (all off
   with reduced motion).
5. Wide layout, TalkBack scroll actions, captures for review.

### E4. Later (optional)
- A local co-occurrence graph: songs that appear together in radio lists get
  linked, and personalised PageRank over it improves `sessionMomentum`. It is
  still on the device and free.
- ListenBrainz similar-artists enrichment, if their API settles and we can
  map artists to MusicBrainz ids.

### Order with the navigation work
N1 (the new bar and Explore slot) → E0 → E1 → E2 → E3. The settings fixes (N2)
can run in parallel.

## 6. Guardrails

- No paid or keyed APIs. No server of ours. Taste data stays on the device.
- Never replace the main queue except through "Play full song".
- Preview audio must not run in the background or show a media notification.
- Treat provider data as incomplete: missing artwork, durations or artists
  must not crash a card. Skip the card instead.
- Every network call has a timeout and a stale-result guard. No work on
  progress ticks.
- Snapshot fields stay optional and backward compatible.
- Bounded memory: the buffer, the history behind you, seen ids and artwork
  decode sizes are all capped.

## Sources

- [YouTube Music Samples announcement](https://blog.youtube/news-and-events/taking-music-discovery-to-the-next-level-with-samples/) and [help page](https://support.google.com/youtubemusic/answer/13468882)
- [ytmusicapi browsing ids](https://sources.debian.org/src/python-ytmusicapi/1.10.2-2/ytmusicapi/mixins/browsing.py)
- [ListenBrainz API](https://listenbrainz.readthedocs.io/en/latest/users/api/), [LB Radio prompt reference (Troi)](https://troi.readthedocs.io/en/latest/lb_radio.html), [MetaBrainz on LB Radio access changes](https://blog.musicbrainz.org/author/ruaok/)
- [Deezer developer FAQ](https://support.deezer.com/hc/en-gb/articles/360011538897-Deezer-FAQs-For-Developers)
- [YouTube "Most replayed" (MacRumors)](https://www.macrumors.com/2022/05/19/youtube-rolls-out-most-replayed-feature/), [heat-marker field notes (Apify)](https://apify.com/karamelo/youtube-most-replayed-scraper-heatmap-extractor)
- [Introducing preloading with Media3 (Android Developers Blog)](https://android-developers.googleblog.com/2025/09/introducing-preloading-with-media3.html)
