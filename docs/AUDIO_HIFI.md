# Lossless and hi-fi listening: research and plan

This plan follows [AUDIO.md](AUDIO.md), which built the shared processing
pipeline, the Android DSP, the parametric EQ and AutoEQ correction (A0–A7). It
answers three questions:

1. Can Stillwave play FLAC and other lossless audio, and from where?
2. What still makes the current streams sound worse than they could?
3. What would make the lows and highs better on real headphones and
   speakers, without turning the app into a mixing desk?

The same rules as AUDIO.md apply. Every piece ships behind a flag at
`preview`, the current path stays the default until a device and ear check
passes, and old saved settings load unchanged.

Researched December 2026. Items marked **verify** need a device or a build
check before we rely on them.

---

## 1. The honest starting point

### 1.1 YouTube Music has no lossless audio

- The best anonymous stream is Opus (itag 251), about 130–160 kbps VBR at
  48 kHz (AUDIO.md §1.1).
- YouTube Music's own top tier is 256 kbps AAC/Opus, and only for Premium
  accounts. Google's help page lists 256 kbps as the ceiling for both
  streaming and downloads. The YouTube Music team said in 2018 that it had no
  plans to go above 256 kbps, and no later source reverses that.
- **So no YouTube track can ever be lossless in Stillwave.** Converting the
  Opus stream to FLAC makes a bigger file with exactly the same sound. We
  will not offer that. It would mislead people into thinking they get better
  quality.

### 1.2 Where lossless can come from

| Source | Formats | Cost to the listener | Legal and practical notes |
| --- | --- | --- | --- |
| **Local files** (phone storage, PC folders) | FLAC, ALAC, WAV/AIFF, Opus, MP3, AAC; hi-res 24-bit/96–192 kHz | None | The music the listener already owns (CD rips, Bandcamp and Qobuz purchases). The biggest win for the least work. |
| **The listener's own server**: OpenSubsonic (Navidrome, Gonic, Airsonic-Advanced), Jellyfin | Original files (`format=raw`) or server transcodes | Running a server | Standard, documented APIs. Navidrome also offers an experimental Jellyfin-compatible API. Symfonium and Feishin prove the model. |
| **Internet Archive** (Live Music Archive, netlabels, public domain) | FLAC and 16/24-bit originals | None | Free and legal, with licences given per item. A niche catalogue (live recordings, older works). |
| YouTube Music Premium (signed in) | 256 kbps Opus/AAC | Premium subscription | **Not lossless.** It needs account sign-in, which AUDIO.md keeps out of scope. Listed for completeness only. |
| Tidal, Qobuz, Apple Music, Amazon | FLAC/ALAC hi-res | Subscription | No public third-party playback API, and the terms forbid it. **Out of scope.** |

**Recommendation:**

- Lossless in Stillwave means "bring your own lossless": local files first,
  then the listener's own server, then Internet Archive as an optional free
  catalogue.
- YouTube stays the discovery and streaming backbone. Home and Explore can
  rank local and server tracks alongside it.

### 1.3 What the current Opus path already does well

- Opus 251 at 48 kHz on a 48 kHz output: no resampling on most Android
  phones.
- Our own DSP processes in float, with a look-ahead limiter and TPDF dither
  (A2).
- Downloads keep the original Opus/M4A stream (A7), so they no longer lose
  quality to an MP3 re-encode.

---

## 2. What still costs quality today

Found by reading the current code (`StillwavePlaybackService.kt`,
`native/core/.../dsp`, `AfChain`) against what the platforms offer.

| # | Problem | Why it matters | Fix | Effort |
| --- | --- | --- | --- | --- |
| Q1 | **Decoding is 16-bit on Android.** `buildAudioSink` passes through `enableFloatOutput` from `DefaultRenderersFactory`, which is off unless `setEnableAudioFloatOutput(true)` is called, so MediaCodec hands us 16-bit PCM. | Modern masters are loud. Decoded Opus often has peaks above 0 dBFS (intersample overs), and a 16-bit decoder clips them before our limiter sees them. That is harsh, crunchy highs on loud tracks. Float decoding keeps the overs, and our limiter or −1 dB headroom brings them back cleanly. | Turn on float output on API 24+, keep the DSP in float, and dither only at the end. **Verify** that the platform Opus decoder (codec2 libopus) honours `KEY_PCM_ENCODING = FLOAT` on Android 10–15. If not, add Media3's libopus extension decoder, which decodes in float. | S |
| Q2 | **No headroom when the EQ is flat.** With the EQ off, overs reach the output at full level. | Same harsh clipping on loud tracks, even with no EQ. | A fixed true-peak safety stage: −1 dB of gain plus the limiter whenever float decoding is on, also when the EQ is bypassed. It is not audible as "quieter", because loudness normalization (Q4) sets the level. | S |
| Q3 | **DRC variants.** YouTube serves "stable volume" (dynamic range compressed) versions of some formats to some clients. **Verify** whether InnerTubeX or SABR ever selects them (format `xtags`, `isDrc`). | Compression flattens kick drums and cymbals: exactly the "lows and highs" the listener notices. | Log the chosen format's DRC flag in stream info. Rank non-DRC formats strictly above DRC formats in `selectBestAudioFormat` or in our wrapper. | S |
| Q4 | **No loudness normalization.** It was removed in A7 because positive gain could clip. | Jumping between a quiet 1970s master and a brickwalled 2020 master makes the quiet one sound dull. Matched loudness is the cheapest "sounds better" there is. | Normalization 2.0 (AUDIO.md §5): YouTube's `loudnessDb` (or ReplayGain tags for local files), a target of −14 or −18 LUFS, positive gain allowed now that Q1+Q2 guarantee no clipping, and an album mode. **Off by default** at first, since it was removed once. | M |
| Q5 | **Windows has no limiter, shelves or soxr.** The stock media_kit libmpv has only `equalizer` (AUDIO.md §8.1). | Boosts rely on headroom alone, shelves are fitted from peaks, and resampling uses the default resampler. | Ship our own audio-only libmpv (AUDIO.md §3.3 option B), still not done. Until then, `audio-format=float` and a −1 dB gain when any boost is active. | L |
| Q6 | **Bit-perfect is impossible on Android today.** AudioFlinger always mixes and resamples to the mixer rate. | It matters for USB DAC users with lossless files, not for Opus. | Android 14+ `AudioMixerAttributes` with `MIXER_BEHAVIOR_BIT_PERFECT` on USB devices (§4.3). It is optional per vendor: it needs the AIDL audio HAL and a bit-perfect mix port. | M |

---

## 3. Better lows and highs: listening experience

### 3.1 What actually changes perceived quality

In rough order of impact for typical listeners:

1. **Headphone or speaker frequency response.** Most headphones deviate from a
   neutral target by ±5–10 dB. AutoEQ correction (done in A5) is by far the
   largest audible improvement available, much larger than any
   lossy-vs-lossless difference at 160 kbps Opus.
2. **Level matching** (normalization), and **loudness compensation at low
   volume**: ears lose bass and treble sensitivity at low levels (equal
   loudness contours).
3. **No clipping or harshness** (Q1, Q2).
4. **Source quality** (lossless files, 256 kbps): audible on good gear and
   with some material, but small compared with 1–3.

So "great highs and lows" is mostly about 1–3. The plan spends most of the
effort there.

### 3.2 Features

| Feature | What the listener gets | How | Defaults |
| --- | --- | --- | --- |
| **Target curves** | One choice: "Neutral (Harman)", "Warm", "Bright", "Studio (diffuse field)" on top of headphone correction | AutoEQ already ships results for several targets. Store the target per output, and tilt with bass and treble shelves (existing tone controls) as named presets | Harman when a correction profile is set |
| **Loudness compensation** (from AUDIO.md A5, not done) | Full bass and air at low volume, a flat sound at high volume | ISO 226:2023 contour difference between the listening level and an 80 phon reference, applied as low and high shelves. Android reads the `STREAM_MUSIC` index; Windows uses the app volume | Off; a "Loudness" switch in Tone |
| **Dynamic bass** | More bass that does not distort or pump at high levels | A low-shelf boost whose gain is reduced by a slow compressor sidechained on the 20–150 Hz band (a dynamic EQ band). Runs in `StillwaveDsp` | Off; part of the Bass control when the boost is above +4 dB |
| **Virtual bass** for phone speakers and small earbuds | Bass you can hear on a speaker that cannot reproduce 60 Hz | Psychoacoustic bass: generate harmonics (2f, 3f) of the 40–120 Hz band through a waveshaper, then high-pass the original below the speaker's cut-off. Only for the built-in speaker output | Off; offered on the speaker output only |
| **Speaker protection** | Less distortion at full volume on phone speakers | A high-pass at about 150 Hz plus the limiter on the built-in speaker route | On for the built-in speaker when the DSP engine is on |
| **Crossfeed presets** (done in A5) | Less fatiguing hard-panned stereo on headphones | Already built. Add "light / medium / strong" names from bs2b levels | Unchanged |
| **Stream info and quality badge** | Trust: you can see what plays | Extend the existing readout: codec, bitrate, sample rate, bit depth, Lossless / Hi-Res badge, DRC flag, processing path (bit-perfect / DSP / fallback), output (speaker, Bluetooth, USB) | Shown in Settings and the player menu |
| **Hold-to-compare and ABX** | Honest A/B of any setting | Hold-to-compare exists. Add a level-matched blind "A/B/X" mode for EQ and target choices (a debug or advanced screen) | Off |

### 3.3 What we will not do

- **"Hi-res upsampling" of lossy streams.** It adds nothing.
- **Exciters or fake air.** They add distortion that sounds impressive for a
  minute and fatiguing after an hour. Treble comes from the target curve and
  correction.
- **Changing the Bluetooth codec** (LDAC, aptX). Android only lets privileged
  apps read or change the A2DP codec. We can show the output type and a tip
  ("Use a wired or USB output for lossless") but not the codec.

---

## 4. Lossless playback architecture

### 4.1 Domain

- `Song` gains an optional `origin`: `provider` (YouTube, today), `local`
  (file URI), `server` (server id plus item id) or `archive` (item plus file).
  Missing means `provider`, so old snapshots load unchanged.
- `AudioFormatInfo { codec, container, lossless, bitDepth, sampleRate,
  channels, bitrate, drc }` is filled by every source and shown in stream
  info.
- A new `LocalLibraryRepository` and a `ServerRepository` sit behind the
  existing `MusicRepository` contract. They are merged by a
  `CompositeMusicRepository`, so Home, Search, Library and the queue work
  unchanged. Search shows a source chip (YouTube, On this device, Server
  name).
- Library feeds (`library_feed.dart`) list local albums and artists from tags
  as collections.

### 4.2 Decoding

| Format | Android (Media3 1.12) | Windows (libmpv) |
| --- | --- | --- |
| FLAC 16/24-bit | Built-in FLAC extractor plus the platform FLAC decoder (API 27+ c2 decoder). **Verify** that 24-bit comes out as float or 24-bit rather than truncated to 16. The fallback is Media3's FLAC extension (libflac, NDK build) | FFmpeg `flac` (in the media_kit audio build, **verify** with the filter/decoder probe already used for `LibmpvFilters`) |
| ALAC | MP4 extractor plus the platform ALAC decoder where present (**verify**, per device). Otherwise Media3's FFmpeg extension with `alac` enabled | FFmpeg `alac` |
| WAV/AIFF | Built-in | Built-in |
| WavPack, APE, DSD (DSF/DFF) | Media3 FFmpeg extension only. DSD is decoded to PCM | FFmpeg; DSD to PCM |
| Opus, MP3, AAC, Vorbis | Unchanged | Unchanged |

**Recommendation:**

- Start with the platform decoders (FLAC, ALAC, WAV), which cover most
  libraries with no native build.
- Add the Media3 FFmpeg extension (a custom NDK build with `flac alac wavpack
  ape dsd_*` only) in a later phase. Size cost is about 1–2 MB per ABI.

### 4.3 Output paths

- **Android, normal (default):**
  - Float sink, then the DSP, then AudioTrack at the source rate.
  - AudioFlinger resamples to the device mixer rate (usually 48 kHz) and
    mixes. That is good enough for nearly everyone, and the EQ works.
- **Android, bit-perfect USB (Android 14+, opt-in):**
  - When a USB DAC is connected, query
    `AudioManager.getSupportedMixerAttributes(device)`. If a
    `MIXER_BEHAVIOR_BIT_PERFECT` entry matches the track's format and rate,
    call `setPreferredMixerAttributes`.
  - Then bypass the DSP, because bit-perfect means no EQ, volume or mixing;
    volume is set on the DAC.
  - The setting reads "Bit-perfect USB output (turns off the equalizer)".
  - Not every phone supports it: it needs the AIDL HAL and a vendor mix port.
    The setting only shows when the query returns a bit-perfect entry.
  - Media3 does not wrap this API, so we call `AudioManager` directly from the
    playback service. **Verify** how DefaultAudioSink's AudioTrack creation
    interacts with it on a device.
- **Windows, shared (default):**
  - `audio-format=float`.
  - libmpv resamples to the Windows mixer rate (soxr once the custom libmpv
    lands).
- **Windows, exclusive** (already a setting):
  - WASAPI exclusive at the file's own rate and bit depth (`audio-samplerate`
    unset). mpv opens the device at the source format when it can.
  - Stream info shows "Exclusive · 24-bit / 96 kHz".
  - With the EQ on, processing still runs in float before the device.

### 4.4 Local library

- **Android:**
  - `READ_MEDIA_AUDIO` on Android 13+ (`READ_EXTERNAL_STORAGE` before that).
  - A `MediaStore.Audio` query for tracks, with tags from MediaStore. A
    `MediaMetadataRetriever` fallback covers missing fields and embedded art.
  - An optional SAF folder pick for files outside MediaStore.
  - Rescan when the app starts and on a `ContentObserver` change.
- **Windows:**
  - The user adds folders in Settings ▸ Library ▸ Folders.
  - A background isolate scans them, with tags read by libmpv's metadata or a
    small Dart tag reader for FLAC/MP4/ID3/Vorbis comments.
  - A `FileSystemWatcher`-style rescan keeps it current.
- **Both:**
  - An index in a separate file (`stillwave.library.json`, not the main
    snapshot, which must stay small).
  - Each track stores its ReplayGain tags for normalization.
- **Privacy:** nothing leaves the device. Local tracks are never sent to
  YouTube; "Start radio" from a local track searches YouTube by artist and
  title only when online.

### 4.5 Server connector (OpenSubsonic first)

- **Auth:** a token (`t = md5(password + salt)`, `s = salt`) or an API key
  where the server offers OpenSubsonic API keys. The password is never stored
  in the snapshot.
- **Credentials:** kept with `flutter_secure_storage` (Android Keystore,
  Windows DPAPI). That adds a dependency, which goes through review.
- **Calls:** `search3`, `getAlbumList2`, `getArtist`, `getAlbum`,
  `getCoverArt`, `stream?format=raw` for lossless and `scrobble`.
- **Quality setting per connection:**
  - "Original (lossless)" on Wi-Fi.
  - "Opus 192k" or "MP3 320k" on mobile data, using the server's transcoding.
  - Community reports show transcoding behaviour varies by server
    (Navidrome assigns transcoding per player), so "Original" is the default
    and the most predictable.
- **Seeking on raw FLAC** works through HTTP ranges. With transcodes,
  seeking needs OpenSubsonic's transcode-offset extension. Disable seeking
  ahead on servers without it.
- **Jellyfin** comes later, as a second implementation of the same
  `ServerRepository`.

### 4.6 Downloads

- YouTube tracks keep "Original" (Opus/M4A copy) or MP3 320k. **No FLAC
  option**, because it would be a lossy-to-lossless re-wrap.
- Server tracks: "Download original" saves the server's file (FLAC stays
  FLAC).
- Local tracks need no download.

---

## 5. Phases

| Phase | Scope | Flag | Size |
| --- | --- | --- | --- |
| **H0 Measure** | Debug readout: decoder name, output encoding (16-bit / float), overs counter (samples > 0 dBFS before the limiter), DRC flag, mixer rate. Measure 30 tracks on 3 Android devices and on Windows | none (debug) | S |
| **H1 Clean Opus path** | Q1 float decoding (or the libopus extension), Q2 safety stage, Q3 non-DRC ranking, stream info badge | `floatDecode` (Android, preview) | S–M |
| **H2 Loudness** | Q4 Normalization 2.0 (off by default), loudness compensation (ISO 226:2023), target curves on top of AutoEQ | `loudnessNormalization`, `loudnessComp` | M |
| **H3 Better bass** | Dynamic bass, speaker protection, virtual bass for the speaker route, in `native/core/dsp` with JVM tests (no overshoot, no pumping above a threshold, CPU budget) | `dynamicBass` (Android, preview) | M |
| **H4 Local library** | Android MediaStore and Windows folders, tag reading, composite repository, source chips, FLAC/ALAC/WAV playback, ReplayGain, stream info with bit depth and rate | `localLibrary` (both, preview) | L |
| **H5 Hi-res output** | Android 14+ bit-perfect USB (opt-in, DSP bypass), Windows exclusive at the source format, Media3 FFmpeg extension for WavPack/APE/DSD | `bitPerfectUsb` (Android), existing exclusive setting | M |
| **H6 Server** | OpenSubsonic connector, secure credentials, quality per network, original downloads; Jellyfin later | `subsonicServer` (both, preview) | L |
| **H7 Windows DSP parity** | The custom audio-only libmpv from AUDIO.md A3: limiter, shelves, soxr, crossfeed on Windows | `desktopDsp` | L |
| **H8 Internet Archive (optional)** | A search and browse source for free lossless (Live Music Archive and netlabels), licence shown per item | `archiveSource` | M |

**Order and reasoning:**

- H0 → H1 → H2 → H4 → H3 → H5 → H6 → H7 → H8.
- H1 and H2 improve every YouTube stream for every user, and are cheap.
- H4 is the first real lossless and the largest new capability.
- H3 needs the most ear-tuning, so it comes after the level work it depends
  on.
- H5 and H6 serve smaller audiences with more hardware variance.
- H7 is already planned in AUDIO.md and is mostly build work.

**Tests per phase:**

- **JVM:** the overs counter, limiter ceiling with float input above 1.0,
  dynamic bass gain-reduction curve, virtual bass harmonic levels.
- **Dart:** `AudioFormatInfo` parsing, the composite repository merge and
  dedupe (the same song locally and on YouTube shows once, local preferred),
  Subsonic auth token, ReplayGain to gain.
- **Device:** loud masters (overs) through speaker, wired, Bluetooth and USB;
  24-bit/96 kHz FLAC to a USB DAC with bit-perfect on and off; hold-to-compare
  for every new control.

---

## 6. Risks and open questions

- **Float decoding support varies by device.** A per-device fallback to
  16-bit keeps today's behaviour. H0 measures before H1 changes anything.
- **Normalization was removed once.** It ships off by default with a clear
  setting and needs the safety stage first.
- **Bit-perfect needs vendor support.** The setting is hidden unless the API
  reports a bit-perfect mix port, and EQ, volume and DSP are off while it is
  active.
- **Storage permission on Android.** `READ_MEDIA_AUDIO` is a runtime
  permission. Ask only when the listener opens "On this device", never at
  launch (ONBOARDING.md).
- **Secrets.** Server credentials never go in the JSON snapshot, logs or
  backups. The backup exports server addresses only.
- **Size.** The Media3 FFmpeg extension (H5) and the custom libmpv (H7) add
  native code we must keep patched. Both are pinned, built in CI and checksummed.
- **Scope creep.** Tidal, Qobuz and other subscription services stay out:
  there is no legal third-party API.

---

## 7. Sources

- Google, YouTube Music help, "Change your audio quality" (256 kbps
  AAC/Opus ceiling): https://support.google.com/youtubemusic/answer/9076559
- Android Authority, YouTube Music lossless statement (2018):
  https://www.androidauthority.com/youtube-music-lossless-906589/
- Android developers, "Improve audio playback" (`AudioMixerAttributes`,
  bit-perfect): https://developer.android.com/media/platform/improve-audio-playback
- AOSP, "Preferred mixer attributes on USB devices" (AIDL HAL requirement):
  https://source.android.com/docs/core/audio/preferred-mixer-attr
- Media3, supported formats and decoder extensions:
  https://developer.android.com/media/media3/exoplayer/supported-formats
- ExoPlayer FFmpeg extension (flac, alac decoders):
  https://android.googlesource.com/platform/external/exoplayer/+/7ac484aefaaf4a89dde8f727f1a8eacbab9d5abe/tree/extensions/ffmpeg/README.md
- Android in-process codecs (platform libopus decoder):
  https://developer.android.com/media/platform/in-process-codecs
- Navidrome Subsonic API compatibility and Jellyfin API:
  https://www.navidrome.org/docs/developers/subsonic-api ,
  https://www.navidrome.org/docs/developers/jellyfin-api/
- Symfonium support forum, raw FLAC and transcoding behaviour on
  Navidrome: https://support.symfonium.app/t/flac-raw-streaming-fails-on-navidrome-subsonic/14226
