# Lyrics timing: research and plan

Synced lyrics come from LRCLIB, timed against a studio release. ARIA plays
many other versions of a song: music videos with an intro, live and radio
edits, catalog matches from other sources, and files on the device. When
the version differs, every line arrives early or late. This plan lets the
listener fix that, and lets ARIA fix it on its own where it can.

## Status (L1 built 2026-12-26, per-song only since 2026-12-26)

- **Per song only.** The owner asked for timing to belong to each track,
  not the app. The all-songs offset and Settings → Lyrics timing are gone;
  the only control is the Timing button under a song's synced lyrics.
  Moving to another song closes the timing bar, and that song starts from
  its own offset (in sync unless it was shifted before). Older snapshots'
  `lyricsOffset` is no longer read and drops out on the next save.

- `activeLyricLine` and `lyricsLeadMilliseconds` are in
  `lyrics_repository.dart`. `LyricsPanel`, the phone player preview and
  the desktop lyrics card all use them.
- `LyricsTimingViewModel` is `MusicSession.lyricsTiming`.
  - `MusicSession.lyricsTimingKey(song)` and `lyricsOffset` give the key
    and the offset for what is playing.
  - Offsets are saved in the snapshot as `lyricsOffsets`.
- `LyricsPanel(s: …)` shows a tonal button at the **top** of synced
  lyrics: "Lyrics early or late? Adjust timing", or the offset once set.
  It used to be a text button at the bottom, where the phone's mini player
  covered it in full-screen lyrics. The bar opens there too, above the
  lines.
- Ways in on the phone: tap the lyrics preview on the player (opens
  full-screen lyrics), or Player options → Lyrics timing (opens them with
  the bar already open, `LyricsPanel(openTiming: true)`).
  - The button opens `LyricsTimingBar`: the value, Reset, Done,
    `LyricsNudgeRow` and the hint.
  - While the bar is open, each line is a button that calls `syncTo`.
- The bar remembers which version it was opened for (`_timingKey`), so
  the next song closes it.
- The desktop shortcuts are Alt+[ and Alt+] (±0.1 s) and Alt+0 (reset).
- `test/lyrics_timing_test.dart` covers the active line, nudges and
  clamping, the cap of 500, tap-to-sync, persistence, wording, the bar,
  closing on the next song, and that Settings has no timing page.
- **Changed from before:** the phone player's three-line preview now uses
  the same 250 ms lead as the full lyrics.
- **Not done yet:** L2 (duration suggestion, other versions) and L3.
  Explore hooks still ignore offsets.

## 1. What is there today

- **Repository.** `LyricsRepository` (`lib/data/repositories/lyrics_repository.dart`)
  - Calls LRCLIB `/api/get` with the title, artist, album and duration.
  - Parses LRC into `LyricLine(at, text)` and caches it in preferences
    under `lyrics-v1:<metadata key>`.
  - It keeps no record of the duration LRCLIB timed the lyrics against.
- **Active line.** Four places each compute it their own way:
  - `LyricsPanel` (the phone player's lyrics, desktop side panel and
    player tabs) uses `position - 250 ms`.
  - The desktop `_LyricsCard` preview also uses `position - 250 ms`.
  - The phone player's three-line `_PlayerLyricsPreview` uses `position`
    with no lead.
  - Explore's hook finder uses line times directly to pick preview
    starts.
- **No adjustment exists.** A video with a 10 s intro shows every line
  10 s early, for good. Tapping a line does nothing.

## 2. Research notes

- **Causes, in order of how often we see them:**
  1. Music videos (OMV) with spoken or cinematic intros. YouTube Music
     search often returns these for a song.
  2. Different releases: radio edit, extended, remaster with silence
     trimmed, live.
  3. Catalog matches from other sources (Audius, Internet Archive, own
     servers) and local files. These are a different recording, so they
     need a different offset from the YouTube version of the same song.
  4. Output latency (Bluetooth). Android usually compensates through A2DP
     delay reporting; some headsets do not. That is a constant for every
     song, not a per-song value.
  5. LRCLIB lines that lead the vocal slightly. The current 250 ms lead
     already handles this.
- **Signals we can use:**
  - LRCLIB returns the `duration` its lyrics were timed against, and its
    `/api/get` matches within ±2 s of the duration we send.
  - The player knows the real stream duration.
  - A stream noticeably longer than the lyrics' duration is the
    fingerprint of an intro or outro.
  - LRCLIB `/api/search` returns every version with its duration, so a
    better-matching version can be offered.
- **How others do it:**
  - Video players (VLC, mpv) offer subtitle delay in fixed steps (50 to
    100 ms) through keyboard shortcuts, and also a global delay.
  - Lyric apps (Musixmatch, the Lyricify family) let you nudge a song's
    timing and remember it.
  - "Tap the line you hear" is the fastest correction for big offsets:
    one tap fixes a 12 s intro, where 0.1 s steps would take 120 taps.

## 3. Design

- **The offset model.**
  - The offset belongs to this version of the song, in ms. There is no
    app-wide offset: Bluetooth lag is left to the OS (A2DP delay
    reporting).
  - Positive means the lyrics come **later**. The active line is the last
    one whose time is ≤ `position − 250 − offset`.
- **The key for "this version":**
  - YouTube-kind sources all play the same video id, so the key is the
    song id.
  - A catalog or owned source (`ProviderKind.catalog`/`owned`) plays
    another recording, so the key is `songId@providerId`.
  - Local files key by their own song id.
- **One function.** `activeLyricLine(lines, positionMs, offsetMs)` holds
  the 250 ms lead and is used by every view, including the phone preview,
  which loses its zero-lead difference.
- **State.**
  - `LyricsTimingViewModel` (Cubit) owns `songs` (key → ms).
  - Values are clamped to ±60 s and saved in the session snapshot as
    `lyricsOffsets`, newest last.
  - At most 500 song offsets are kept; the oldest are dropped.
  - A zero offset removes its entry.
- **Inline timing bar** in `LyricsPanel`, synced lyrics only. A "Timing"
  button at the bottom opens a bar under the lyrics, so the listener
  watches the lines while adjusting:
  - The current value: "In sync", "Lyrics 1.5 s later" or "Lyrics 0.8 s
    earlier".
  - Nudge buttons for −0.5, −0.1, +0.1 and +0.5 s. Reset appears when the
    value is not zero, and Done closes the bar.
  - The hint "Tap the line you hear". While the bar is open, tapping a
    line sets this version's offset so that line is active now.
  - Semantics: the value is a live region; each button's label says which
    way it moves the lyrics.
- **No settings page.** Timing lives only where the lyrics are. The bar
  closes when the song changes.
- **Desktop shortcuts** (L1): Alt+[ and Alt+] nudge the current song's
  lyrics by 0.1 s, and Alt+0 resets.

## 4. Phased plan

### L1. Manual offset (build now)

1. `activeLyricLine` used by `LyricsPanel`, `_PlayerLyricsPreview` and
   `_LyricsCard`.
2. `LyricsTimingViewModel` with snapshot persistence, and
   `MusicSession.lyricsTimingKey(song)` / `lyricsOffset`.
3. The inline timing bar with nudges, reset and tap-to-sync.
4. ~~Settings → Lyrics timing (the global offset, reset all).~~ Removed:
   timing is per song only.
5. Tests:
   - the active line with an offset;
   - nudge, clamp, zero removes, the cap of 500;
   - tap-to-sync makes the tapped line active;
   - catalog sources get their own key;
   - snapshot round trip;
   - the widget: open the bar, nudge, tap a line.

### L2. Automatic help

1. Keep LRCLIB's `duration` in `TrackLyrics` and the cache (key
   `lyrics-v2`, which reads v1 without it).
2. When the playing stream is 3 s or more longer than the lyrics'
   duration and no offset is set, the timing bar opens with the
   suggestion "This version is 12 s longer than the lyrics. Shift them
   12 s later?" (Apply / No). An intro is the usual cause, but an outro
   is possible, so it is a suggestion, never automatic.
3. "Other versions": LRCLIB `/api/search` lists versions by duration, and
   picking one replaces the cached lyrics for this song.

### L3. Drift and the rest

1. **Two-point sync** for versions at a slightly different speed: the
   listener syncs a line near the start and one near the end, and ARIA
   stores an offset plus a rate. Rare; build it only if reports show
   drift.
2. Explore hooks honour the offset when choosing preview starts.
3. Desktop: show the offset in the now-playing panel's lyrics card.

## 5. Guardrails

- Offsets never change the cached lyrics. They are applied when the
  lyrics are drawn and can be reset.
- Playback, seeking and progress events stay untouched. The offset is
  read in the lyric views only, so no new work runs on every progress
  tick.
- Old snapshots load without the new keys.
- Plain (unsynced) lyrics show no timing controls.
