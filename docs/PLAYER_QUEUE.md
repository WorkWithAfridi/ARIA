# Player, queue and equalizer: current state and improvement plan

> Since 2027-01-01: Autoplay and shuffle run on the shared engine in
> `lib/app/recommend/`. [RECOMMENDER.md](RECOMMENDER.md) → Status takes precedence
> where this page differs.

Audit of the Now Playing screen, the queue, track transitions and the
equalizer, followed by a phased plan. The goal: tap any song and keep hearing
music in the same vibe for as long as you like, with no gaps, no dead ends and
sound that is consistent from track to track.

Read with `docs/STREAMING.md` (playback boundaries), `docs/ARCHITECTURE.md`
(ViewModel ownership) and `docs/design/DESIGN_SYSTEM.md` (UI rules).

## Status (December 2026)

Q1 to Q5 are implemented. Sections 1 and 2 describe the app **before** this
work. Where the implementation differs from the plan below:

- **Queue model:** one flat `queue` list. The sections are sets over it:
  `userQueued`, `autoplayIds`, plus `history` and `source`. The play order
  never needs to be stitched back together.
- **Autoplay is off in demo mode,** and whenever the repository is offline,
  so demo queues stay deterministic.
- **Loudness:** YouTube's `loudnessDb` is already relative to its reference
  level. The gain is therefore `−loudnessDb` (clamped −12…+6 dB), not
  `−14 − loudnessDb`.
- **Sleep timer:** pauses at the time or at the end of the track. It has no
  10 s fade-out.
- **Gapless:** the next song is queued in ExoPlayer, so there is no gap.
  There is no crossfade yet.
- **Skip silence:** not added. The catalog has no podcast or episode content
  to apply it to.
- **Q5:** the "Because you liked" label appears only when the autoplay seed
  is a liked song. Autoplay listens count at 0.6× in `ListeningProfile`
  (`autoplayWeight`).
- **Taste-ranked autoplay:** each radio page is re-ranked by the session's
  scorer: taste and session fit, artist affinity and skip pressure, with
  provider order as the tiebreak. Pages are remembered to train the taste
  model. A *Vibe* queue (Play its vibe) keeps autoplay close to its
  playlist. See [TASTE_ENGINE.md](TASTE_ENGINE.md).

Device checks still worth doing by ear:
- gapless across SABR and HTTP sources;
- normalization on loud and quiet tracks;
- `DynamicsProcessing` against the `Equalizer` fallback;
- output switching with Bluetooth.

## 1. How it works today

### Queue
- `PlaybackState.queue` is one flat `List<Song>` held by `PlaybackViewModel`.
  "Up next" is computed as `queue` minus the current song.
- Tapping a song calls `MusicSession.playFromCollection(song, tracks)`, which
  **replaces the queue with the list the song was tapped from**.
  - From a Search "All" preview, that list is the 5 songs on screen.
  - From a Home shelf, it is the 6 to 10 songs on that shelf.
  - That is why the queue shows only 5 or 6 items.
- `play(song)` on its own appends the song to the queue.
- **Nothing ever extends the queue.** When the last song ends, `_onStream`
  only calls `next()` if the current song is not last, so playback stops.
  - With shuffle on, it picks a random song forever from the same small list.
- Shuffle is not an order. Each `next()` picks a random song, so songs repeat
  and Previous does not return to the song you just heard.
- Previous goes to `index - 1` in the list, not to what actually played.
- Repeat is a single on/off that means "repeat this track". There is no
  repeat-all.
- The queue is persisted (`playbackQueue`, `playbackCurrent`) and grows
  without a cap. The playback position is not restored (always 0).
- There is no record of *where* the queue came from ("Playing from Album X").

### What already exists to build on
- **Radio with continuations.** The bridge method `radio` (`watchQueue(videoId,
  "RDAMVM$videoId")` plus `moreItems(continuation)`) and
  `PaginatedRecommendationsRepository.recommendations(seed, pageToken)` already
  page through a song's radio without end. Only Home's generated playlists
  (`GeneratedPlaylistViewModel`) use it today.
- **Related cache.** `_relatedTracksBySeed` (radio plus "similar" songs, 24 per
  seed, 40 seeds) is warmed for played songs and persisted.
- **Taste signals.** `ListeningEvent` records completed, partial and skipped
  listens. `ListeningProfile` gives artist affinity. Hidden songs and artists
  live in `LibraryState`.
- **Remote transport.** `RemoteTransportAudioEngine.updateTransport(canNext,
  canPrevious)` drives the notification's next/previous buttons.

### Player screen (`player_view.dart`)
- Blurred artwork backdrop, 250 dp cover, title, artist link, like button,
  lyrics preview (176 dp), scrubber with waveform, shuffle / previous / play /
  next / repeat.
- "Up next" renders **every** upcoming song as a full `TrackRow` beneath the
  controls, then "View queue".
- `QueuePage` has Now playing, Up next (reorder, move up/down, remove, Clear)
  and an empty state. There is no paging, no source label and no autoplay
  section.
- The options sheet has Queue, Repeat, Equalizer, Full-screen lyrics and
  output device.
- Missing: sleep timer, "Playing from", start radio, save queue as playlist,
  autoplay toggle.

### Transitions (Android)
- Each track is a single `MediaItem`. On next, `StreamingPlaybackController`
  calls `beginTransition()` (native `player.stop()`), **then** resolves the next
  stream (InnerTubeX player request, cipher and SABR, up to 17 s), **then**
  plays.
- Every track change therefore has a silent gap of about 0.5 to 3 s, longer on
  slow networks. There is no prefetch or pre-resolve and no gapless playback.
- In the background this gap also depends on the Flutter engine being alive to
  resolve the next URL.

### Equalizer
- 5 bands (60, 230, 1k, 4k, 16k Hz), ±12 dB, 10 presets plus up to 20 saved
  ones, preamp from −12 to 0 dB and automatic headroom.
- Android applies it through `android.media.audiofx.Equalizer` on the player
  session. Each device band takes the gain of the nearest of the 5 targets.
- Preamp and headroom are applied as `player.volume`, which can only cut.
  Boosting bands relies on auto headroom lowering the whole volume, so a +8 dB
  bass preset makes everything else quieter.
- With headroom off it can clip, and there is no limiter.
- The device equalizer's band count and centers vary by phone (often 5, at
  60 / 230 / 910 / 3.6k / 14k), so the mapping is approximate.
- `just_audio` and `media_kit` on other platforms report "unavailable".
- **No loudness normalization.** Tracks differ by up to about 10 dB. InnerTubeX
  `PlayerResponse.playerConfig.audioConfig.loudnessDb` (and
  `perceptualLoudnessDb`) is available but unused.

## 2. Problems that matter for daily listening

1. Playback stops after the few songs you tapped from. This is the main
   complaint.
2. A silent gap and a loading spinner at every track change.
3. Shuffle repeats songs; Previous is not real history.
4. The queue mixes "songs I chose" with "songs the app picked" and never says
   where it is playing from.
5. Volume jumps between tracks; EQ boosts make everything quieter.
6. Up next on the player is an unbounded list of large rows.
7. No sleep timer, and no resume position after the app restarts.

## 3. Research notes

- **YouTube Music and open-source clients**: tapping a song starts a *watch
  queue* (`RDAMVM<videoId>` radio). The rest is fetched with continuations as
  the listener nears the end. A context queue (album or playlist) plays its
  tracks, then "Autoplay" continues with radio seeded from the last track.
- **Spotify**: "Next in queue" (user-added, always first) and "Next from: <context>"
  are separate sections, followed by "Autoplay" (similar music) when the context
  ends. Shuffle is a stable permutation; history makes Previous exact.
- **Avoid fatigue**: limit the same artist to at most 2 in a row and 3 in 10,
  never replay songs from the last ~50 played, skip hidden music, and down-rank
  artists the listener skipped repeatedly in this session.
- **Gapless on Media3**: keep the next item in the ExoPlayer playlist
  (`addMediaItem`) so the decoder pre-buffers it; Media3 handles gapless for
  AAC/Opus. Signed URLs live for hours, so resolving the next track about 30 s
  ahead is safe.
- **Loudness**: ReplayGain-style gain = target − loudnessDb (target about
  −14 LUFS, as YouTube uses). Apply cuts with volume; boosts need
  `LoudnessEnhancer` or `DynamicsProcessing`, with a limiter.
- **`DynamicsProcessing`** (Android 9+): multi-band EQ, pre-gain and a limiter
  in one effect. It allows 10 bands with real center frequencies, positive
  pre-gain and clip protection, and falls back to `Equalizer` on older devices.

## 4. Plan

Each phase ships on its own. Q1 is the direct fix for "play similar songs as
long as I want".

### Phase Q1: Endless, structured queue (Dart only)
1. **Queue model.** Split the flat list into named parts while keeping one
   play order:
   - `history`: what actually played, capped at 50.
   - `current`.
   - `userQueue`: "Next in queue", added with Play next or Add to queue.
   - `context`: the tapped list with a `QueueSource` (kind, title, id: "Search
     results", "Album · ASTROWORLD", "Liked Songs", "Radio · goosebumps").
   - `autoplay`: songs fetched by the app.
   - Keep `queue` as a computed getter (`[current, ...userQueue, ...contextRemaining,
     ...autoplay]`) so existing views and tests keep working.
2. **Autoplay (radio continuation).** New `QueueExtender` owned by
   `MusicSession`:
   - **When:** fetches when upcoming songs drop below 5, and on track change
     only (never on progress ticks).
   - **Seed:** the last song the listener *chose*, or the last completed
     autoplay song once a radio runs dry.
   - **Source:** `PaginatedRecommendationsRepository.recommendations(seed, pageToken)`
     page by page, keeping the continuation token.
   - **Fallbacks, in order:** `_relatedTracksBySeed`, `relatedTracks`, then
     `search('<artist> <title> similar songs')`.
   - **Filter:** drop recently played (last 50), hidden songs and artists,
     songs already queued, and songs that can't play offline. Space out same
     artists (2 in a row, 3 per 10). Down-rank artists skipped twice this
     session (from `ListeningEvent.skipped`).
   - **Guards:** generation guard per seed, 12 s timeout, backoff after 2
     failures, and a "Couldn't load more. Retry" row.
   - **Offline:** fills from downloaded songs in the same artist/album,
     ordered by affinity.
3. **Autoplay setting:** "Autoplay similar music" in the player options and
   Settings, on by default, persisted as `autoplay`. Off means playback stops at
   the end of the context, as today.
4. **Tapping a song:**
   - From a list, play that list as the context and let autoplay follow.
   - From search results or a single song, use a short context (the visible
     songs), then autoplay seeded by that song.
   - Add **Start radio** to track actions: an empty context, with autoplay
     seeded from the song.
5. **Real shuffle and history:**
   - Shuffle builds a stable permutation of the context. Turning it off
     returns to context order from the current song.
   - Previous pops `history` (after 3 s it restarts the track, as today).
   - Autoplay songs are never shuffled into the past.
6. **Repeat modes:** off → all (loop the context, no autoplay) → one. Persist
   as `repeatMode`; keep reading the old `repeat` bool.
7. **Persistence:** save `queueSource`, `userQueue`, `history` ids, the context
   and the first 50 autoplay songs (not tokens; they expire).
   - On restore, refetch autoplay from the seed.
   - Save the position on pause, track change and app background (not per
     tick), and restore it as a resume point.
8. **Transport:** `canNext` is true whenever autoplay can still fetch.

### Phase Q2: Queue and player UI
1. **Player "Up next":**
   - Show the next 3 songs as compact rows (48 art, no play button; tap plays).
   - Add a "Playing from <source>" label above the cover that opens the source.
   - Use "View queue" to see everything.
2. **QueuePage sections** following the design system, with flat rows and
   section titles:
   - **Now playing.**
   - **Next in queue** (reorder, remove, Clear).
   - **Next from: <source>** (reorder, remove).
   - **Autoplay · similar to <seed>** (remove, "Don't play this artist").
   - Autoplay keeps loading as the list scrolls (near-end trigger, loading row,
     retry row), so the queue is effectively infinite.
   - Build it with `ListView.builder` / `SliverReorderableList` for long lists.
3. **Row actions:** swipe right to Play next, swipe left to remove with Undo,
   long-press for track actions.
4. **Queue actions:** Save queue as playlist, Clear, Shuffle the rest.
5. **Player options sheet:**
   - Add Autoplay, Sleep timer, Start radio and Go to album/artist.
   - Show the repeat mode, and keep the Equalizer entry.

### Phase Q3: Seamless transitions (Android, Kotlin + Dart)
1. **Pre-resolve:**
   - When the current track passes 50% or has under 30 s left, resolve the
     next song's sources (one at a time, cancelled on queue change).
   - Cache them for 1 hour.
   - `StreamingPlaybackController.play` uses the cached sources, so the gap
     becomes buffering only.
2. **Gapless on Media3:**
   - Add a bridge call `enqueueNext(sources, metadata, generation)` that
     appends the next `MediaItem` to the ExoPlayer playlist.
   - Media3 advances by itself and reports `transitioned(generation)`; Dart
     then promotes the next song without `beginTransition()`.
   - On a queue edit, the item is replaced or removed.
   - SABR items need their own data source per item, so keep the existing path
     as a fallback when the next source is SABR.
   - The notification's next button then works even while Flutter is paused.
3. **Optional crossfade (0 to 8 s):** later, with two players or volume ramps.
   Off by default, never in albums (gapless albums must stay gapless).

### Phase Q4: Sound
1. **Loudness normalization:**
   - Return `loudnessDb` from the `resolve` bridge call.
   - Gain = clamp(−14 − loudnessDb, −12, +6) dB.
   - "Normalize volume" setting, on by default.
   - Combine it with the EQ preamp in one gain stage so the two never stack
     into clipping.
2. **`DynamicsProcessing` engine (Android 9+):**
   - 10 bands at 31 Hz to 16 kHz (fixed centers, real values, no nearest-band
     guessing).
   - Pre-gain that can boost, plus a limiter at −1 dBFS, which replaces the
     "lower the whole volume" headroom.
   - Fall back to `Equalizer` on older devices or when the effect is denied.
   - Keep the 5-band presets by interpolating them to 10 bands. Old snapshots
     restore unchanged.
3. **EQ screen:**
   - A response curve drawn from the bands, and a 5/10-band view.
   - Presets as a chip row; A/B compare (hold to bypass).
   - Live "Active / Bypassed / Unavailable" status, as today.
4. **Per-output profiles:** remember a preset per output type (speaker, wired,
   Bluetooth by device name) through `AudioDeviceCallback`, and switch
   automatically.
5. **Small wins:**
   - Sleep timer (15/30/45/60 min, end of track, fade out over the last 10 s).
   - Mono audio toggle (accessibility).
   - "Skip silence" (Media3 `setSkipSilenceEnabled`) for podcasts and episodes
     only.

### Phase Q5: Learning from the queue (Dart)
- Autoplay songs that are skipped within 30 s count as a negative signal for
  the seed's radio: fetch the next page from a different seed, such as the most
  recent fully played song.
- Show "Because you liked <song>" on autoplay rows when the seed is a liked
  song.
- Autoplay listens feed `ListeningProfile` like any play (already true), but
  are marked as `source: autoplay` in `ListeningEvent`. Home can then weight
  chosen plays above passive ones.

## 5. Suggested order and size

| Phase | Area | Size | Notes |
| --- | --- | --- | --- |
| Q1 | Queue model + autoplay, Dart | Large | Fixes the main complaint; testable in demo mode with a fake paginated repo |
| Q2 | Player and queue UI | Medium | Depends on Q1's sections |
| Q3 | Pre-resolve + gapless, Kotlin + Dart | Large | Pre-resolve alone (Dart) removes most of the gap; gapless needs device testing |
| Q4 | Loudness + DynamicsProcessing EQ | Medium–large | Native; verify on device with headphones and speaker |
| Q5 | Queue learning | Small | After Q1 has run for a while |

Recommended start: **Q1 + Q2**, then the pre-resolve half of **Q3**, then
**Q4** loudness, then the rest.

## 6. Guardrails

- No catalog, network or persistence work on playback progress ticks. Queue
  extension runs on track change and when upcoming drops below the threshold.
- Every fetch is generation-guarded, time-bounded and cancelled when the queue
  is replaced. Late results never overwrite a newer queue.
- The user's own queue always plays before the context and autoplay. Autoplay
  never reorders or removes what the user added.
- Treat provider data as incomplete: drop songs without a video id or title,
  and never fabricate metadata.
- New persistence fields are optional; old `playbackQueue`, `repeat` and EQ
  fields restore unchanged.
- Keep the Android service as the owner of background playback. Gapless must
  not depend on the Flutter UI being visible.
- Update `docs/STREAMING.md` (new bridge calls, gapless, loudness),
  `docs/ARCHITECTURE.md` (queue ownership, persistence) and tests with each
  phase.
