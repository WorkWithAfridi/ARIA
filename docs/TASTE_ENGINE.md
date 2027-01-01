# Taste engine and playlist import: research and plan

> **T2 was replaced on 2027-01-01.** `TasteRanker` and `HomeLearning` are now
> `RecRanker` and `RecLearning` in `lib/app/recommend/ranker.dart`, shared with the
> queue and Explore, and radios are saved under `aria.learning`. The T2 notes
> below are history. See [RECOMMENDER.md](RECOMMENDER.md) → Status.

Status: written 2026-12-24. **T1, most of T2, vibe radio (T3.2), autoplay
ranking (T4), I0 (Spotify part), I1 and I2 are implemented** (see
"Implemented"). Everything else is a plan.

Read with [HOME_RECOMMENDATIONS.md](HOME_RECOMMENDATIONS.md) (the signals and
Home ranking this builds on), [EXPLORE.md](EXPLORE.md) (the bandit and the
Explore sources), [PLATFORM_FEATURES.md](PLATFORM_FEATURES.md) and
[SEARCH_LIBRARY.md](SEARCH_LIBRARY.md).

Two goals:

1. **A polished, smart recommendation engine** that learns on the device, works
   the same on every platform, and keeps getting better with use.
2. **Playlist import** from Spotify, YouTube and YouTube Music into local
   playlists, where each imported playlist becomes a "vibe" the engine can
   recommend from.

The engine comes first, because import only pays off when the engine can use
a playlist as a taste signal.

## Implemented (T1: learned song embeddings)

- `lib/app/recommend/taste_model.dart`: `TasteModel.train` builds weighted song
  pairs from three kinds of co-occurrence and learns a 24-dimension vector per
  song with skip-gram and negative sampling (the word2vec method applied to
  songs, often called item2vec). Pure Dart, seeded, deterministic, bounded
  (at most 40 000 pairs, 4 epochs).
  - **Listening sessions**: qualified, non-skipped events less than 30 minutes
    apart, window 3.
  - **Local playlists** (and later imported ones): neighbours within 4 places,
    plus a few seeded random pairs, because a playlist is a set as much as a
    sequence.
  - **Provider related lists**: seed to each related song (weight falls with
    rank) and neighbours in the list. This is YouTube's own collaborative
    filtering, distilled into our vectors.
- `TasteVector`: a weighted, normalised centroid. `MusicSession.tasteModel`
  memoises the model on (events, playlists, related version), so it retrains
  only when those change, never on progress ticks.
- Home (`_computeHomeFeed`):
  - `tasteFit(song)` is the cosine between a song and the listener's taste
    vector: 70% long-term (decayed top songs) and 30% the last session.
    Discovery and shelf relevance add up to 24 and 20 points for a close fit,
    the same scale as the related-artist boosts.
  - New shelf **Sounds like _playlist_**: for up to two local playlists with at
    least four songs the model knows, unplayed songs closest to the playlist's
    centroid (cosine at least 0.35, at least four songs).
  - Related warming adds one seed from the most recently changed local
    playlist, so a playlist's neighbourhood gets candidates even before it is
    played.
- Tests: `test/taste_model_test.dart`.

## Implemented (T2: Home learns from what you play; T3.2 vibe radio; T4 autoplay)

- `lib/app/session/taste_ranker.dart`: `TasteRanker` is online logistic
  regression over 11 features (`RankFeature`): bias, taste fit, session fit,
  related score, similar artist, artist affinity, skip pressure, daypart
  match, shown before, provider listed and known to the model, each in 0..1.
  - SGD with learning rate .08, L2 .002, and weights clamped to ±4.
  - Its output is an **adjustment** added to today's hand-tuned Home score:
    `24 · (2σ(w·x without bias) − 1)`, so at most ±24 points.
  - Weights start at zero, so a new install ranks exactly as before and
    drifts only as labels arrive. The weights carry a version and reset when
    the feature list changes.
- `HomeLearning` keeps the impression log: the newest 300 non-familiar songs
  Home showed (Quick picks plus the first eight of each shelf), with their
  features and first `shownAt`.
  - A later qualified `ListeningEvent` labels the impression: completed 1,
    partial .6, skipped 0.
  - Explore clips and plays from before the song was shown do not count.
  - A suggestion left unplayed for two days is a weak 0 at weight .15.
  - `learnedUpTo` makes each event teach once.
  - It is saved in the snapshot (`homeLearning`), and the Home memo key
    includes the update count, so Home re-ranks as it learns.
  - The playback listener feeds it only when the event list changes, never
    on progress ticks.
- **Diversity.** `HomeFeedSession.spreadByTaste` runs MMR (λ .75, the top 60)
  with embedding similarity on the discovery list before the artist cap, so
  Quick picks do not cluster around one sound.
- **Radio memory.** Each autoplay radio page is remembered per seed (24 seeds
  × 50 songs, saved as `radioLists`) and fed to the taste model as related
  lists, so the endless queue also teaches the embeddings.
- **Autoplay ranking (T4).** `AutoplayViewModel` takes a `ranker`. The
  session's scorer is `.6 · fit to target + .25 · artist affinity − .5 · skip
  pressure`.
  - The target is the session vector blended with the listener's top-40
    centroid, or with the playlist vibe during vibe radio.
  - Provider order is a tiebreak (−.004 per place), so with no taste
    evidence the radio keeps its order.
- **Vibe radio (T3.2).** The playlist menu has *Play its vibe*
  (`MusicSession.playVibe`).
  - It builds the playlist's centroid and takes up to 20 known songs that fit
    it at .35 or more, skipping hidden songs and artists.
  - It shuffles the playlist with a per-day seed and interleaves two playlist
    songs per neighbour, up to 60.
  - It plays them as a `Vibe` queue source. Autoplay then continues, ranked
    toward the vibe.

Not built yet:
- the Thompson-sampled exploration share and the T2.5 diagnostics page;
- `source` on `ListeningEvent`, and impressions for autoplay picks;
- multi-centroid vibes and daily mixes (T3.1, T3.3), and nearest-neighbour
  candidates (T3.4);
- T4 for Explore, search and chips.

Tests: `test/recommend/engine_test.dart` and `test/taste_session_test.dart`.

## Implemented (I2: Spotify import and pasted lists)

**I0 findings (2026-12-24)**, from fetching public pages:

- `open.spotify.com/embed/{playlist|album}/<id>` returns HTML with
  `<script id="__NEXT_DATA__">`. Its track rows sit at
  `props.pageProps.state.data.entity.trackList[]`, with `title`,
  `subtitle` (artists joined by `,` and a no-break space), `duration` in ms,
  `isExplicit` and `entityType`.
- The list stops at **100 songs** for playlists. A 50-song playlist returned
  50, and two larger ones returned exactly 100. Albums return their full
  track list.
- The page also carries an anonymous access token. Paging the Web API with
  it failed with `429 QUOTA_EXCEEDED`, so we don't use it. Anything past 100
  songs comes from a pasted export.

What was built:

- `lib/data/datasources/spotify_embed.dart`: `SpotifyEmbedSource.load` and
  `parseSpotifyEmbed`. Every field is optional. A page without a list is a
  failure and is never guessed. `capped` is set at 100 playlist rows.
- `lib/domain/entities/track_matcher.dart` (pure):
  - `SourceTrack` and `SourceTrackList`.
  - `parsePastedTrackList`, which reads an Exportify-style CSV with quoted
    fields, or `Artist – Title` / `Title by Artist` lines. It skips numbering
    and `#` comments. A dash line is matched both ways round.
  - `TrackMatcher`: accent and case folding; strips features, release tags
    ("Remastered 2011", "Radio Edit") and upload noise ("Official Video").
    Scores are title Dice 0.5, artist 0.35 and duration 0.15. The artist is
    also searched for inside video titles. Live, cover, sped-up and similar
    variants lose points when the source doesn't have them.
  - At **0.72** a match is sure, from **0.5** it is uncertain, and below that
    the song is not found.
- `PlaylistImportViewModel`:
  - Spotify links and `startPasted` look up each song with
    `repository.search` (3 at a time, 15 s each, at most 1000 songs).
  - When every match is sure, the playlist is created straight away.
    Otherwise the state moves to `review`, and `confirm(rejected:)` keeps the
    sure matches plus the uncertain ones the listener left ticked.
- The dialog has a *Paste a list of songs instead* mode. It shows a
  determinate progress bar while matching. The review step lists uncertain
  matches with checkboxes and shows the songs that were not found, plus a
  note when Spotify stopped at 100 songs.
- `Feature.spotifyImport` is **stable** on Android, iOS, Windows, macOS and
  Linux and off on the web (CORS). Without it, a Spotify link is answered
  with "paste the songs as a list instead". Pasted lists work everywhere.
- Tests: `test/track_matcher_test.dart` (matching cases, CSV and lines,
  embed parsing and the cap, review and confirm). The review dialog is
  covered in `test/playlist_import_test.dart`.
- **Not verified on a device**: matching quality against live YouTube Music
  search results. The real embed pages above were parsed in a scratch test.

## Implemented (I1: YouTube and YouTube Music import)

- `lib/presentation/viewmodels/playlist_import_view_model.dart`:
  - `PlaylistImportLink.parse` reads YouTube and YouTube Music playlist links
    (`list=`, `/browse/VL…`, `youtu.be`, bare `PL…`/`OLAK5uy_…` ids), album
    pages (`/browse/MPREb_…`), mixes (`RD…`) and Spotify playlist and album
    links and URIs.
  - `PlaylistImportViewModel` is owned by `MusicSession` (`s.playlistImport`).
    It pages through `loadProviderCollection` (30 s per page, at most 5000
    songs). It keeps only playable songs, deduplicates them, and creates the
    playlist under a free name ("Mix (2)").
  - If a later page fails, it keeps what loaded and marks the import
    `partial`. Cancelling drops the whole import.
  - Mixes and Spotify links are recognised but refused with a clear
    message. Spotify comes in I2.
- `PlaylistMeta.source` (`PlaylistSource`: kind, id, url, importedAt, total)
  records the origin. Older snapshots have no field.
- After an import, related warming runs, so the new playlist seeds its vibe
  (T1).
- UI: Library → *Import playlist* (a text button on phones, an icon in the
  compact desktop toolbar) opens `playlistImportDialog`. A snackbar reports
  the result and offers *Open*. The entry is shown only when the repository
  implements `ProviderCollectionRepository` (`s.canImportPlaylists`), so demo
  mode hides it.
- No platform flag is needed for I1: it is shared Dart over the existing
  catalog contract (Android bridge, iOS core, desktop sidecar). Spotify (I2)
  fetches pages over HTTP from Dart and does need the `playlistImport` flag,
  because the web build is blocked by CORS.
- **Not verified against YouTube yet.** I0 is still open: paging a
  500+ song playlist through the Android bridge and the sidecar. InnerTubeX
  `playlistPage` accepts ids with or without `VL`.
- Tests: `test/playlist_import_test.dart` (parsing, paging, naming, partial
  and failed loads, cancel, snapshot round trip, dialog flows).

## 1. What exists today

Home and Explore already have a solid hand-tuned base (see
HOME_RECOMMENDATIONS.md and EXPLORE.md):

- An event log with qualified plays, partial listens and skips; decayed scores
  (14-day half-life); daypart boosts; rotation; hides; and skip pressure.
- Provider candidates: radios, Related pages, charts, chips and moods.
- In Explore, a Thompson-sampling bandit over candidate sources.

What it lacks:

1. **No notion of similarity between songs.** A song is "related" only if the
   provider listed it next to a seed. Two songs the listener always plays
   together, or that sit in the same playlist, are strangers to the ranker.
2. **Fixed weights.** Every score is a hand-picked constant (+16, ×3, −4). The
   feed never learns which signals predict a good listen *for this listener*.
3. **One taste.** Everything a listener plays is mixed into one affinity map.
   Someone with a gym playlist and a sleep playlist gets the average of the two.
4. **No vibes.** Playlists are containers. They teach the engine nothing.

## 2. Options for "on-device AI"

| Option | Platforms | Verdict |
| --- | --- | --- |
| **Own model in pure Dart**: song embeddings learned from co-occurrence (item2vec), an online-learned ranker, bandits | Every platform, including web; no native code, no download | **Chosen as the core.** Small, fast, private, testable in demo mode, and it learns from exactly the signals we have |
| Audio-content embeddings (CLAP, MusiCNN, Essentia models on TFLite or ONNX) | Needs decoded PCM and a native runtime on each platform | **Rejected for now.** Models are tens of MB. They need the audio, which we stream and often never decode where Dart can see it, and they cost battery. YouTube's own co-listening data (radios, Related) is a stronger signal for "what goes with what" than timbre |
| OS language models: Gemini Nano (ML Kit GenAI, Android 14+ on supported phones), Apple Foundation Models (iOS/macOS 26+), Phi Silica (Copilot+ PCs only) | Some devices on three platforms, none on Linux or web | **Optional extra, later (T6).** Good for words, not for ranking: naming a mix, turning "rainy night drive" into seeds or a chip. Must sit behind feature flags and never be required |
| Cloud LLM or recommender | All | **Rejected.** Sends listening history off the device, costs money, and needs an account system we don't have |
| A bundled pretrained model (for example artist embeddings trained offline on public playlist datasets) | All (ships as an asset) | **Maybe later.** It would help the cold start. Training data licensing and size need a separate check. The pure-Dart runtime from T1 could load such vectors as a prior |

So "our own model" is the answer: a small learned system made of three parts.
Each part is simple, and the strength comes from combining them.

## 3. Engine architecture

```text
Signals ─────────────► Song graph ─────► Embeddings (T1)
 events, sessions,       weighted pairs     24-d vector per song
 playlists, likes,                                │
 related lists,                                   ▼
 Explore swipes                          Taste vectors (T1, T3)
                                          long-term, session, daypart,
                                          one per playlist "vibe"
                                                  │
Candidates ─────────────────────────────────────►│
 familiar, radios, Related, charts,               ▼
 chips, nearest neighbours (T3)          Ranker (T2): features → score
                                          prior weights = today's constants,
                                          then online logistic regression
                                                  │
                                                  ▼
                                         Re-rank (T2): MMR diversity,
                                          artist caps, rotation, bandit
                                          exploration share
                                                  │
                                                  ▼
                                 Home, Explore, autoplay, mixes, vibes
```

Rules:

- **Pure and deterministic.** Training takes plain data and a seed. The same
  inputs always give the same feed, so tests stay golden in demo mode.
- **Bounded.** Pair caps, epoch caps, vector size 24. Training runs only when
  its inputs change, and is memoised like `homeFeed`. If it ever passes about
  30 ms on a mid phone, move it to `compute()` and use the previous model until
  the new one is ready. (`compute` runs inline on web, which is fine at this
  size.)
- **No telemetry.** Everything stays in the `aria` blob or memory.
- **Honest explanations.** A shelf names the real evidence: a playlist, a seed
  or a time window. "Because it sounds like X" is only allowed where the
  vectors actually say so.
- **The platform split still applies.** The engine is shared Dart with no
  platform reads. Optional OS models (T6) go behind new `Feature` flags.

## 4. Engine phases

### T1. Song embeddings and taste vectors (done)

See "Implemented".

### T2. Learned ranker and impression log (mostly done)

See "Implemented"; the remaining items are listed there.


1. **Impression log.** When Home or autoplay puts a song in front of the
   listener (Quick picks, the first eight of a shelf, an autoplay pick), store
   `{songId, surface, features[], shownAt}` (the newest 300). When a
   `ListeningEvent` for that song follows within a day, its outcome is the
   label: completed = 1, partial = 0.6, skipped = 0. Shown but never played
   counts as a weak 0.2 after a day, only for Quick picks. Add `source` to
   `ListeningEvent` here (HOME_RECOMMENDATIONS Phase 1 left it out).
2. **Features** (about 12, all in 0..1): taste fit, session fit, playlist-vibe
   fit, related score, similar-artist flag, artist affinity, skip pressure,
   daypart match, shown penalty, freshness (chart or new), familiar flag, and
   whether the provider listed it.
3. **Ranker.** Logistic regression with L2 regularisation, trained online with
   SGD. The prior weights reproduce today's constants, so a new install ranks
   exactly as now and the weights drift only as labels arrive. Store the
   weights with a version number, and reset them when the feature list
   changes.
4. **Re-rank.** Maximal marginal relevance (MMR) with embedding similarity
   (λ = 0.75) on top of the artist cap, so a shelf is not ten songs that sound
   alike. A Thompson-sampled exploration share decides how many slots go to
   low-evidence candidates, reusing `ExploreArmStats`.
5. **Diagnostics.** A debug page shows the weights, the label count and the
   acceptance rate per surface (HOME_RECOMMENDATIONS Phase 5).

### T3. Vibes and mixes

1. **Playlist vibes.** Each local playlist gets a vibe: a centroid plus a
   spread. A playlist that covers several moods gets up to three centroids
   (k-means on its vectors). "Sounds like _playlist_" moves from T1's simple
   centroid to these.
2. **Vibe radio.** The playlist page gets a "Play its vibe" action, an endless
   generated playlist. It draws candidates from the radios of several playlist
   seeds and ranks them by vibe fit. It runs through `GeneratedPlaylistViewModel`.
3. **Daily mixes.** Cluster the listener's top songs in embedding space
   (k-means, k from 2 to 4, chosen by silhouette score). Each cluster is a mix
   of about half familiar songs and half neighbours, named after its top two
   artists. This replaces the carousel that repeats shelves
   (HOME_RECOMMENDATIONS Phase 4.2).
4. **Nearest-neighbour candidates.** Songs the model knows (from any related
   list it has seen) become candidates by vector closeness. This is no longer
   limited to the radios of the current top seeds.

### T4. The engine everywhere

- **Autoplay** (`AutoplayViewModel`): rank the next songs by session fit
  rather than radio order, so an endless queue stays in the mood.
- **Explore**: add taste fit and session fit as score terms (EXPLORE.md §4.4),
  and treat a like in Explore as a session-vector update.
- **Search**: a small boost for top results close to the listener's taste.
- **Chips**: rank chip pages by taste fit (`_computeChipPage`'s `fit`).

### T5. Cold start

- Imported playlists (I1–I2) are the best cold start: one import gives
  hundreds of songs, their pairs and their artists.
- Onboarding artist picks (ONBOARDING.md O2) seed the vectors through their
  Related pages.
- Optionally, a bundled table of artist vectors (see section 2) acts as a
  prior.

### T6. Optional on-device language models

Two new flags, `deviceLanguageModel` (Android: ML Kit GenAI, iOS/macOS:
Foundation Models). They are used only for:

- naming mixes and vibes in natural words, and
- a "Describe a vibe" prompt that maps free text to chips, moods and seeds.

Nothing ranks through the model, and every surface works without it.

## 5. Playlist import

### Sources

| Source | How | Auth | Limits |
| --- | --- | --- | --- |
| YouTube Music / YouTube playlist URL (`list=…`, `music.youtube.com/playlist`, `youtube.com/playlist`, `youtu.be/…?list=`, `VL…` ids) | Existing `ProviderCollectionRepository.loadProviderCollection('Playlist', id)` with `nextPageToken` paging | None, public and unlisted only | Private playlists and auto-generated mixes (`RD…`) can't be loaded, so say so |
| YouTube Music album URL (`OLAK5uy…`, `MPREb…`) | Same call with `Album` | None | — |
| Spotify playlist or album URL / URI (`open.spotify.com/playlist/<id>`, `spotify:playlist:<id>`) | Read the public **embed page** (`open.spotify.com/embed/playlist/<id>`) and parse its embedded JSON: titles, artists, durations | None | **Needs a spike (I0)**: the embed may cap at 100 songs and its markup can change. Web builds are blocked by CORS (flag off) |
| Spotify fallback | Paste a CSV export (Exportify: title, artists, album, duration, ISRC) or plain "Artist – Title" lines | None | Covers long and private playlists |

The Spotify Web API is not used. It needs a registered app and a client secret
we can't keep secret in an open-source client, and Spotify's 2024–2025 changes
restrict new apps.

### Matching (Spotify and text only)

YouTube sources are already YouTube songs. Spotify rows have to be found on
YouTube Music:

1. Normalise: lower-case, strip accents, remove bracketed tags
   (`(Remastered 2011)`, `- Radio Edit`, `feat. X`), and split artists on
   `,`, `&`, `x` and `feat`.
2. Search YouTube Music songs for `"<title> <first artist>"`, through
   `CategorizedMusicSearchRepository.searchCategory(query, 'songs')`.
3. Score each candidate: title token overlap (Jaccard) 0.5, artist overlap
   0.35, duration closeness 0.15 (full marks within 3 s, zero past 20 s).
   Penalise "live", "cover", "karaoke", "8D", "sped up" and "slowed" unless
   the source title has them too.
4. A score of at least 0.72 matches automatically. From 0.5 to 0.72 the
   listener confirms in a review list. Anything lower is unmatched, with a
   manual search button.
5. Run at most three searches at a time, each with a timeout. The import can
   be cancelled and shows progress. It keeps working if the screen is left
   (the view model is owned by `MusicSession`).

### Result

- A local playlist created through `LibraryViewModel.createPlaylist` plus
  `addPlaylistTracks`. Matched songs go through `catalog.register` so they
  persist.
- `PlaylistMeta` gains an optional `source {kind, url, importedAt, total,
  matched}`. Older snapshots have no field.
- The playlist is a vibe immediately: its pairs train the model (T1). Related
  warming seeds from it (T1) and T3 builds its vibe radio.
- **Re-sync** (I4): import the same URL again and add only the new songs.
  Songs the listener removed stay removed.

### UI (follows docs/design)

- Library → "Import playlist" (next to "New playlist") opens a sheet (a dialog
  on desktop with `desktopMenus`). It has a URL field that detects the source
  as you type, and a "Paste a list instead" option.
- A progress row: _matched / total_, with cancel.
- A review screen for uncertain and missing songs: accept, pick another match,
  or skip.
- The finished playlist opens with a "Play its vibe" action (T3).

### Platforms

| | Android | iOS | macOS | Windows | Linux | Web |
| --- | --- | --- | --- | --- | --- | --- |
| YouTube import | ✓ (catalog bridge) | ✓ | ✓ (sidecar) | ✓ (sidecar) | demo only | — |
| Spotify embed | ✓ | ✓ | ✓ | ✓ | ✓ | ✗ (CORS) |
| CSV / text | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |

A new flag, `playlistImport`, starts at `preview` per platform, as
PLATFORM_FEATURES.md requires. Its URL fetch uses `package:http` in Dart, so
no native code is needed.

### Import phases

- **I0. Spike**: check the Spotify embed JSON shape and its track cap, and
  check YouTube playlist paging through the bridge and sidecar for 500+
  songs. Record the results here.
- **I1. YouTube and YouTube Music import**: URL parser, paging, playlist
  creation, `PlaylistMeta.source`, the import sheet and progress.
- **I2. Spotify import**: embed parser, the matcher with unit tests on tricky
  titles, the CSV and text paste, and the review screen.
- **I3. Vibe tie-in**: Play its vibe (T3.2) and a "Sounds like" shelf for the
  newest import.
- **I4. Re-sync and polish**: re-import the same URL, desktop dialog and
  drag-and-drop of a URL, and Settings → Imported playlists.

## 6. Order

| Step | Size | Depends on |
| --- | --- | --- |
| T1 embeddings + taste fit + Sounds like | Medium | — (done) |
| I0 spike | Small | — |
| I1 YouTube import | Medium | — (done) |
| T2 impression log + learned ranker + MMR | Medium–large | T1 (mostly done) |
| I2 Spotify import + matcher | Medium | I1 (done) |
| T3 vibes, vibe radio, daily mixes | Medium | T1, ideally I1 (vibe radio done) |
| T4 autoplay / Explore / search / chips | Medium | T2 (autoplay done) |
| I3–I4 | Small–medium | T3, I2 |
| T5 cold start | Small | I1, onboarding |
| T6 device language models | Medium, optional | flags |

Each step is its own commit (`feat(taste): …`, `feat(import): …`) and keeps
`flutter test` green for the tests it touches, in demo mode.
