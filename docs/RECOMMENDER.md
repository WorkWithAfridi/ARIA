# Recommender: queue, Home and Explore on one engine

Research, measurements and plan (2027-01-01). **R0–R6 are built on `feat/recommender`; see Status.** Sections 1–8 are the plan as written, so “today” in them means before this work. It builds on `HOME_RECOMMENDATIONS.md`, `TASTE_ENGINE.md`, `PLAYER_QUEUE.md` and `EXPLORE.md`, and replaces their open ranking items (T2.5, T3.1, T3.3, T3.4, T4, E4).

Fixed rules: everything runs on the device. No server, telemetry, account or paid API. Demo mode stays deterministic. Nothing runs on progress ticks. Saved fields stay backward compatible.

## Status

| Phase | State |
| --- | --- |
| R0 | Built. Radio paging fixed in `AriaCore.kt` and checked live: page 2 returned 49 new songs, none repeated. Corpus and collector in `test/recommend/` and `tool/rec_eval/` |
| R1 | Built. Graded signals, `end`/`source`/`picker` on events, one song identity, learning saved under `aria.learning` |
| R2 | Built. Live queue, settled songs fixed, smart shuffle |
| R3 | Built. `RecRanker` is shared by the queue, Home and Explore; `taste_ranker.dart` is gone |
| R4 | Built. Up to six tastes, memory curve, one mix per taste on Home, Explore on the shared arms, taste fit and learning |
| R5 | Built. Familiar/Balanced/Discover, More like this, Not now, Why this song, Settings → Your taste |
| R6 | Built as an **opt-in experiment, off by default**, where the engine can measure a spectrum (Android). Its gate was “kept only if checks improve”, and we have no audio data to run that check, so its benefit is unproven |

Checked with automated tests on Windows only. Not yet listened to on any device, and the learned weights have not seen real use.

### Measured with the app's own code

`test/recommend/playlist_quality_test.dart`, 107 playlists, correct picks in the first 20:

| Strategy | Correct |
| --- | ---: |
| One radio (before) | 18.8% |
| Two / three radios blended | 23.5% / 26.8% |
| Five radios blended | 31.1% |
| The full queue plan (with spacing and mix rules) | 30.3% |

The queue plan's gain over one radio is 9.6 to 13.4 points (95% interval). With one stray song among five, the blend keeps 28.6%; following the stray gives 0%. Separate tastes: 2.4 of 3 found, 89% pure. Planning about 300 candidates takes 4 ms on a desktop PC.

`test/recommend/live_queue_test.dart` simulates a listener: 50 songs with no recording twice, the queue turning within two skips, a stray song, queued songs staying put. There is no replay test against real histories yet: no real history was available.

### What building it taught us

- **Every pair of songs looked alike to the taste model** (cosine .96 and up), because training pushes all songs along one shared direction. “Sounds like” filters let nearly everything through. The direction is now removed when songs are more alike than `maxAlike` on average. Small libraries with separate groups never reach that.
- **Starting training from the last model was worse**, halving the distance between tastes, so each training starts fresh. Nothing may keep a taste vector across trainings; keep song ids.
- **Letting songs play drifted the queue.** With every finished song counting in full, only 20 of 50 stayed in the mood the listener started. Songs that autoplay picked now weigh at most .8 of what was chosen or liked, and a leading radio that runs low is read further. In the simulation 32 to 42 stay, depending on when training finishes.
- **Blaming a radio for a skip blamed the wrong one.** The skipped song often came from a good seed's list. Skips now count against music that sounds like what was skipped.

### Where it differs from the plan

- No feature flag: the engine is pure Dart and identical on all platforms. The branch is the way back.
- A session is worked out from 30-minute gaps, not stored.
- “Familiar” means a known song or an artist the listener plays. The shares aimed for are .85, .6 and .2.
- Radios are cached for 7 days, 48 seeds.
- Early skips are counted under 10 s, not 30 s, because longer skips are stored as plays.
- In the browser, taste training runs on the page's own thread after a listen ends. It may cost a few frames; not measured.

### Files

`lib/app/recommend/` is standalone Dart without Flutter: `signals`, `identity`, `fusion`, `memory`, `ranker`, `bandit`, `sequencer`, `shuffle`, `taste_model`, `tastes`, `queue_planner`, `sound`. `lib/app/session/recommender.dart` connects it to the session. `autoplay_view_model.dart` runs the queue.

## 1. In short

1. **Blend several songs' radios instead of following one.** On 27 real playlists this raised correct picks in the first 20 from 19% to 32% (§3). It is the largest gain we found, and it needs no machine learning.
2. **Radio paging is broken on every platform** because the core calls the wrong endpoint. Fix it first (§2.1).
3. **Make the queue live.** Re-rank the songs not yet committed after every like, skip or finish. Today a batch is ranked once.
4. **Keep separate tastes separate.** One averaged taste found songs for 0.9 of 3 tastes; separate ones found songs for 2.1 of 3.
5. **Use one learned ranker everywhere**, trained on queue outcomes as well as Home, and accept changes only when a repeatable test says they help.

We will not build a neural sequence model. One listener produces a few hundred events, and published comparisons show simple neighbour methods matching or beating neural ones even with far more data (§4).

## 2. What exists today

### 2.1 Bug: radio page 2 is empty

`AriaCore.kt`, method `radio`, continues with `innerTube.moreItems(...)`. That calls YouTube's `browse` endpoint. A radio is a watch queue, which continues through `next`, and InnerTubeX has `moreQueue(continuation, playlistId)` for it.

Measured: 135 radios returned 20 second-page songs in total, where about 49 per radio is expected. Autoplay therefore runs out after one page and must change seed. Explore's radio paging has the same problem. The replacement call is not yet tested against the live service.

### 2.2 Queue

| Today | Effect |
| --- | --- |
| One seed's radio is the main source | One odd song steers everything after it |
| A batch is ranked once, when appended | Likes and skips do not change songs already queued |
| It reacts after two skips in a row | The first skip is ignored |
| Duplicates are matched by id | Video, audio and "slowed" versions can all play |
| No balance of familiar and new, no exploration | The mix depends on what YouTube returned |
| Shuffle is a plain `shuffle()` | Same artist back to back; recently heard songs come first |

### 2.3 Learning

- Events have three outcomes and no source or session. A skip at 2 s equals one at 25 s, and an album play equals a search.
- The learned ranker (11 features) learns only from Home impressions. It ignores the queue, where most listening happens.
- Its adjustment is at most ±24 points, while the hand-set `related` term starts at 36 for one seed (12 × 3). Learning can rarely change the order.
- Impressions do not record position, so songs shown first look better than they are.
- The taste model retrains from scratch on each change, ignores skips, and returns 0 for unknown songs.
- Home, queue and Explore each have their own scoring formula, so a fix in one does not reach the others.
- No test measures recommendation quality. The weights are guesses.

### 2.4 Worth keeping

The event log, pure and memoised projections, isolate training, generation guards, Explore's Thompson sampling and variant matching, honest "because…" labels, and the hide controls.

## 3. What we measured

Method: 27 community playlists (rock, Bollywood, Bangla, K-pop, jazz, drill, Punjabi and others), fetched through the app's own core. For each, five random songs are the "session" and the remaining songs are the right answers. Score: the share of the first 20 picks that are in the playlist. Good songs that the playlist happens to lack count as misses, so compare rows with each other and do not read them as absolute quality.

| Strategy | First 10 | First 20 | First 40 |
| --- | ---: | ---: | ---: |
| One song's radio (close to today) | 22.5% | 19.1% | 16.5% |
| One song's Related page | 7.9% | 7.7% | 3.8% |
| Five radios, taking turns | 22.6% | 24.1% | 20.2% |
| Two radios, blended by rank | 27.4% | 24.8% | 19.3% |
| Three radios, blended | 32.2% | 25.9% | 21.5% |
| **Five radios, blended** | **36.7%** | **31.5%** | **25.8%** |
| Five radios + Related at half weight | 37.0% | 31.7% | 26.4% |
| Same with at most 2 per artist (full-weight Related) | 33.0% | 29.6% | 22.9% |

Blending is reciprocal rank fusion: a song earns `1 / (60 + rank)` from each list it appears in. Against one radio, the gain in the first 20 is 12.3 points (95% interval 8.3 to 16.6), better on 23 of 27 playlists.

| Second test (first 20, from the same data) | Result |
| --- | ---: |
| Blend alone | 31.7% |
| Graph walk over all stored radios | 28.3% |
| Nearest songs by embedding only | 17.4% |
| Blend + embedding score | 32.6% |
| Session with one stray song, stray's radio only | 0.0% |
| Session with one stray song, blended | 29.3% |
| Three tastes, one average: correct / tastes covered | 9.5% / 0.9 of 3 |
| Three tastes kept separate: correct / tastes covered | 19.6% / 2.1 of 3 |

What follows from this:

- Agreement between radios is the main ranking signal. Embeddings help as a small extra, not as the source: their +0.9 is too small to trust on 27 playlists.
- Two radios from the same playlist share only 8% of their songs, so each extra seed adds real choice. The same radio fetched twice is 93% identical, so caching is safe.
- Blending absorbs a stray play, which today would take over the queue.
- Related adds new songs (79% are not in the radio) but no accuracy. Use it for discovery slots.
- An artist cap costs accuracy here. Keep it for variety, but apply it to spacing, not as a hard filter.
- 76% of radio entries are not plain audio tracks, so matching by title and artist matters.

Limits: playlists are more coherent than real sessions, 27 is a small set, and the embedding was a factorised stand-in for our item2vec model. Phase R0 repeats this with the real code.

## 4. What the industry and research say

| Finding | What we take |
| --- | --- |
| The top teams in Spotify's playlist challenge mostly used two stages, candidates then a ranker with hand-made features ([analysis](https://arxiv.org/pdf/1810.01520)) | Candidates → ranker → sequencer |
| Neighbour methods stay competitive with neural ones. On one music set (NOWP), v-sknn scored precision .066 and recall .183, GRU4Rec .045 and .136 ([study](https://arxiv.org/pdf/1910.12781)) | Blend and neighbours, no neural model |
| Skips used as negatives gave about 6% better accuracy; removing them cost 5.4–6.3 points ([paper](https://arxiv.org/html/2406.04488v1)) | Learn from skips, strongest within the session |
| YouTube Music feeds its ranker how a song was started, the share played and the time since. A skip means different things in different situations ([Google](https://research.google/blog/transformers-in-music-recommendation/)) | Record intent, share played and context |
| Replays follow memory: recency and frequency predict best alone, and adding what is played together improves them ([ACT-R](https://arxiv.org/html/2108.02138v2)) | A memory curve for familiar songs |
| Repeat-aware models generally beat others on listening data ([Deezer](https://arxiv.org/abs/2408.16578)) | Rank familiar and new songs separately |
| Spotify makes several random orders and plays the one with recent songs latest ([Spotify](https://engineering.atspotify.com/2025/11/shuffle-making-random-feel-more-human)) | Smart shuffle, simple and explainable |
| Spotify picks Home's content mix per user and context with a bandit ([paper](https://arxiv.org/abs/2509.05460)) | Learn the familiar/new share per listener |

**Outside data.** ListenBrainz is the best open source, but its similar-artist data sits on an undocumented labs endpoint and MetaBrainz has tightened access to its radio endpoints. It would also send listening data off the device. We do not depend on it; an opt-in source can come later.

## 5. Target design

```
events ──► listener state (session, tastes, memory)
                     │
candidate sources ──► blend ──► filter ──► ranker ──► sequencer ──► surface
(radios, related,     (RRF)    (identity,  (learned)  (spacing,     (queue, Home,
 artists, library)              hidden)                familiar/new)  Explore, mixes)
                     ▲                                                │
                     └────────── outcomes with source and position ───┘
```

New pure code goes in `lib/app/recommend/` as standalone libraries without Flutter or platform imports. `MusicSession` only wires it.

### 5.1 Signals

`ListeningEvent` gains optional fields: `source` (search, album, playlist, radio, autoplay, home shelf, explore), `session`, `position`, `picker` (which candidate sources offered it) and `end` (finished, next, replaced, stopped).

Each listen becomes a graded value from −1 to +1:

- Skip before 10 s: −1. Between 10 and 30 s: −0.6. After 30 s: rises with the share played. Finished: +0.7. Chosen by the listener and finished, or replayed: +1. Like, playlist add or download: +1, as its own event.
- Three or more quick skips in a row mean the listener is looking for something. Each counts a third for taste, but fully for the session.
- Skipping a known favourite means "not now": it lowers that song's memory score, not the artist.
- An error, sleep timer or app exit is no signal, as today.

### 5.2 Listener state

- **Session:** songs accepted since the last 30-minute gap, weighted by recency and by whether the listener chose them, plus session rejects.
- **Tastes:** up to 6 clusters of liked and finished songs, each with its strongest seeds and usual time of day. Clusters keep their identity between updates so mixes do not reshuffle daily.
- **Memory:** for known songs, `ln Σ (days since play)^-0.5`. It ranks replays. A song heard in the last hours waits, and a loved song unheard for weeks comes back.

### 5.3 Candidates

| Source | Used for |
| --- | --- |
| Radios of up to 5 session seeds | Queue, main source |
| Radios of taste-cluster seeds | Home, mixes, queue start |
| Related page songs and artists | Discovery slots |
| Followed and top artists' songs and releases | Home, Explore |
| Library songs due for a replay | Familiar slots |
| Downloads | Offline queue |

Fetch budget: at most one radio per accepted song, two at once, and a 12 s limit. Radios are cached for 7 days, up to 96 lists. The queue starts with the first list and improves as others arrive, so playback never waits. A rejected seed leaves the blend.

### 5.4 Filter

One shared identity for all surfaces: normalised title plus lead artist, from Explore's `identity` and `ArtistCredits`. Variants (slowed, sped up, live, remix, cover) are allowed only if the listener plays such versions. Non-songs, hidden items and songs heard in the last hours are removed.

### 5.5 Ranker

Logistic regression, as today, but shared: inputs scaled 0 to 1, one weight set plus a small correction per surface.

Inputs: blend score, number of agreeing sources, session fit, cluster fit, artist affinity, memory, session rejects by artist and source, time of day, newness, variant mismatch, and times shown. Blend score carries the starting weight, so a new listener gets §3's result before any learning.

- The label is the graded value from §5.1. Older evidence fades.
- Position is an input when learning and fixed when ranking, which corrects for songs seen first.
- The learned part may reorder fully after enough evidence; its limit grows with the number of outcomes instead of staying at ±24.
- Embeddings stay as an input. Training starts from the previous vectors, skips act as negatives, and unknown songs take their artist's average.

### 5.6 Sequencer

It picks songs one at a time, trading score against what was just placed:

- Same artist at most 2 in any 10, never adjacent unless the listener started an artist or album radio.
- A familiar/new share learned per listener, starting at 60/40 for the queue, adjustable in §5.8.
- One exploration slot in about 8, chosen by Thompson sampling over sources. None directly after a skip.
- After a skip, the next song is a safe one: high agreement and a familiar artist.

### 5.7 Live queue

- **Committed:** the current song and the next one. They are buffered for gapless play and never change silently.
- **Flexible:** the following autoplay songs, re-ranked after each finish, skip, like or hide.
- **The listener's:** anything they queued or dragged, and the album or playlist they started. Never touched.

First skip: lower that artist and the lists that offered the song. Second skip in a row: drop those seeds and refill, including the next song. Like: that song becomes a strong seed. Re-ranking is pure and runs on events only. The queue page animates changes and never moves a song under a finger.

### 5.8 Controls and explanations

- Queue control: **Familiar · Balanced · Discover**.
- Song menu: **More like this** and **Not now** (session only), beside the existing hide actions.
- **Why this song**, from the real top reason ("In the radios of 3 songs you played").
- Settings → Your taste: the clusters, with rename, mute and reset, plus the local quality figures.

### 5.9 Shuffle

Make 12 seeded random orders and keep the best: recently heard songs later, artists apart. The listener's chosen first song stays first. Turning shuffle off still restores the original order.

## 6. Proving it works

| Check | What it answers |
| --- | --- |
| **Playlist test**: saved public playlists and radios, run by a Dart tool against the real code | Do we find songs that belong together? |
| **Simulated listeners**: fixed tastes, mood changes, stray plays, skip bursts | Does the queue recover, and how fast? |
| **Replay**: the local event log in time order | Would the new ranker have predicted this listener better? |
| **Local figures**: autoplay skip rate, skips before 30 s, songs per session, new songs liked | Is it better in real use? |

Rules: a ranking change must not lower the playlist test beyond its 95% interval, and a new signal must improve at least one check or it is removed. Collecting playlists is a manual, rate-limited step; normal tests use the saved file and no network. The file contains only public playlist data, grown to at least 100 playlists so that differences of a few points are visible.

Targets:

- First-20 score at least 30% with five seeds, against 19% now.
- After a mood change, at least 7 of the next 10 songs fit the new mood within two skips.
- No duplicate recordings within 50 queued songs.
- Re-ranking 300 candidates under 10 ms on a mid-range phone, and no frame over budget.
- Local data for this engine under 600 KB.

The phone and data limits are budgets to verify, not measurements.

## 7. Phases

Each phase is usable alone and sits behind a flag at `preview` until checked.

| Phase | Content | Size | Done when |
| --- | --- | --- | --- |
| **R0 Foundation** | Fix radio paging; playlist test, simulated listeners and baseline numbers in the repo | S | Page 2 returns songs on each platform's core; baseline recorded here |
| **R1 Signals** | Event fields, graded values, session tracking, shared identity; store learning data under its own key | M | Old saves load; replay test runs |
| **R2 Live queue** | Blend, filter, sequencer, committed/flexible queue, skip and like reactions, smart shuffle | L | Queue targets in §6 met |
| **R3 One ranker** | Shared ranker with queue outcomes and position correction; Home moves to it and drops the `related × 3` formula | L | Beats R2 on replay without lowering the playlist test |
| **R4 Tastes and memory** | Clusters, memory curve, daily mixes, replay slots, Explore on the shared ranker | L | Covers at least 2 of 3 tastes in the mixed test |
| **R5 Controls** | Familiar/Discover, Not now, Why this song, Your taste page | M | Design and accessibility checks pass |
| **R6 Sound (experiment)** | Tempo and energy from audio already playing, for smoother order | M | Kept only if simulated and replay checks improve |

Order matters: R0 makes the rest measurable, and R2 delivers most of what a listener will notice. **Start with R0 to R2.**

R6 is last because only played songs have audio to analyse, so new candidates lack values, and the browser build cannot read the audio at all.

### Files

| Area | Files |
| --- | --- |
| Paging fix | `native/core` `AriaCore.kt` (`radio`) |
| Engine | New `lib/app/recommend/`: `signals`, `candidates`, `fusion`, `identity`, `ranker`, `sequencer`, `tastes`, `memory` |
| Queue | `autoplay_view_model.dart`, `playback_view_model.dart`, `music_session.dart` |
| Home and Explore | `home_feed.dart`, `taste_ranker.dart`, `taste_model.dart`, `explore_engine.dart`, `explore_sources.dart` |
| Tests | `test/recommend/`, `tool/rec_eval/` |

## 8. Risks

| Risk | Answer |
| --- | --- |
| More YouTube requests lead to rate limits | Cache, one radio per accepted song, back off to the cached blend |
| A narrowing bubble | Exploration slots, separate tastes, fading evidence, Discover setting |
| A wrong lesson from a few events | Strong starting weights, learning limit that grows with evidence, reset |
| The queue changes unexpectedly | Committed songs fixed, the listener's songs untouched, animated changes |
| Good test scores but worse listening | Simulated, replay and local figures together; flag to switch back |
| Browser storage is about 5 MB | Learning data capped and under its own key |
| YouTube changes its radios | Several sources; rerun the playlist test |
