# Audio quality and equalizer: research and plan

This plan covers two goals: better sound from the streams we already get, and
a much more capable equalizer. Its main rule is **don't break what works**.
Every new piece ships behind a feature flag, starts at `preview`, and runs
alongside the current path until it is proven on a device and by ear.

Related docs: [STREAMING.md](STREAMING.md) (provider, EQ processing today),
[PLAYER_QUEUE.md](PLAYER_QUEUE.md) (Q4 loudness and DynamicsProcessing),
[WINDOWS.md](WINDOWS.md) (libmpv engine, `AfChain`),
[PLATFORM_FEATURES.md](PLATFORM_FEATURES.md) (flags). Lossless sources and hi-fi
listening continue in [AUDIO_HIFI.md](AUDIO_HIFI.md).

---

## 1. What we have today

### 1.1 The stream

| Step | Android | Windows |
| --- | --- | --- |
| Resolve | `StillwaveCore` (`native/core`) calls InnerTubeX `extract(..., audioQuality = HIGH)` | Same core, in the JVM sidecar |
| Format picked | InnerTubeX `selectBestAudioFormat`. With `HIGH`, a score prefers `audio/webm` (100) over `audio/mp4` (50), stereo, then bitrate, then sample rate (up to 48 kHz). In practice: **Opus, itag 251, about 130–160 kbps VBR, 48 kHz** | Same |
| Transport | SABR (when offered) or a direct URL | Loopback `StreamServer` (4 MB ranged fetches) or SABR port |
| Decode | Media3 ExoPlayer, platform Opus/AAC decoder, 16-bit PCM | libmpv (FFmpeg decoders) |
| Output | `DefaultAudioSink` → AudioTrack → AudioFlinger | mpv `ao=wasapi`, shared mode |

How the format was checked: `javap` on the pinned InnerTubeX jar
(`FormatSelectorsKt.audioFormatScore`, `AudioQuality { AUTO, LOW, HIGH, MP4 }`).

**What limits quality:**

- **The format.** Anonymous clients get Opus 251 at most. YouTube Music's
  256 kbps Opus/AAC (itag 774 / 141) needs a signed-in Premium session, which
  Stillwave doesn't have. **We can't make the source better without sign-in.**
  We can make sure nothing between the source and the speaker makes it worse.
- **What makes it worse today:**
  1. **Two different EQs.** Android's `DynamicsProcessing` pre-EQ splits the
     spectrum into ten bands at fixed cutoffs, with a flat gain per band. That
     gives stepped "regions". Windows runs ten octave-wide peaking filters. The
     same preset sounds different on the two platforms, and neither matches
     the curve the UI draws (straight lines between band points).
  2. **The fallback EQ varies by device.** The legacy
     `android.media.audiofx.Equalizer` fallback (Android < 9, or when DP fails)
     has OEM band counts and centres, and can only cut.
  3. **16-bit processing.** Processing runs in 16-bit with no dither. Small,
     but audible on quiet passages with big cuts.
  4. **No limiter on Windows.** The bundled libmpv's minimal FFmpeg has only
     the `equalizer` filter (no `volume`, `pan`, `alimiter`, shelves), so
     boosts rely on headroom alone.
  5. **Downloads re-encode.** Android (FFmpegKit) and Windows (ffmpeg.exe)
     transcode Opus to **MP3 at 192 kbps**. That is a lossy-to-lossy
     transcode, so downloads sound worse than streaming.
  6. **Format preference on non-Media3 engines.** `selectAudioSources` (Dart)
     ranks AAC ahead of Opus for every engine, which is right for Apple but
     wrong where Opus decodes fine.

### 1.2 The equalizer

`AudioEqualizerSettings` (`lib/domain/playback/audio_contracts.dart`):

- Ten bands, 31 Hz to 16 kHz.
- Preamp −12…+6 dB, automatic headroom.
- Loudness normalization from YouTube's `loudnessDb`, clamped −12…+6 dB.
  **Removed** after testing: tracks now play at their own level.
- Mono.
- Up to 20 named curves.
- A remembered preset per output device.
- Hold-to-compare.

The view: Simple (5 ranges) and Detailed (10 sliders).

Engines:

- **Android:** `DynamicsProcessing` (10 bands, input gain, limiter at
  −1 dBFS), else legacy `Equalizer`, plus `StillwaveMonoAudioProcessor` in the
  Media3 sink.
- **Windows:** `AfChain` builds an `af` string; the gain goes through mpv
  `volume`; mono through `audio-channels`.

The custom Media3 `AudioProcessor` for mono already works in production. That
proves we can run our own DSP inside the Android sink.

---

## 2. Goals

1. **The same sound on every platform.** One description of the processing,
   rendered by each engine, with the response checked against the maths.
2. **The curve on screen is what you hear.** The graph draws the true
   magnitude response of the actual filters.
3. **A powerful EQ** that stays simple by default:
   - Graphic EQ (10 bands today, 15 and 31 later).
   - Parametric EQ: peak, low and high shelf, low and high pass; frequency,
     gain and Q per filter.
   - Headphone correction from AutoEQ profiles, as its own layer.
   - Bass/treble quick controls.
   - Loudness compensation at low volume.
   - Crossfeed, balance, stereo width.
   - A limiter that keeps every boost from clipping.
   - Import and export in Equalizer APO / AutoEQ text format.
   - A spectrum analyzer.
4. **Better sound end to end:**
   - Float processing with dither.
   - No needless resampling.
   - An optional exclusive mode on Windows.
   - Downloads that keep the original stream.
   - A visible "stream info" readout so quality is checkable.
5. **No regressions.** The current EQ path stays the default until the new
   one is stable on that platform, and old saved settings load unchanged.

**Out of scope:**

- Premium-only formats (needs account sign-in; separate project).
- Spatial audio / HRTF.
- Room correction from a microphone.
- Bit-perfect playback on Android: AudioFlinger always mixes, except with USB
  DAC exclusive APIs on Android 14+. Noted as future research.

---

## 3. Architecture

### 3.1 One processing description: `AudioPipelineSpec`

A pure Dart value in `lib/domain/playback/`, built from the user's settings by
`EqualizerViewModel`. Every engine renders the same spec.

```
AudioPipelineSpec
  enabled                         master bypass (Compare holds this off)
  gainDb                          preamp + normalization, one stage (as today)
  layers: [
    correction: List<EqFilter>    headphone profile for this output (AutoEQ)
    user:       List<EqFilter>    graphic or parametric curve
    tone:       bass, treble      shelves at 105 Hz / 8 kHz
    loudness:   phon offset       ISO 226-style compensation, volume-driven
  ]
  stereo: balance, width, crossfeed (bs2b level), mono
  limiter: ceiling −1 dBFS, on whenever any stage can boost
EqFilter { type: peak|lowShelf|highShelf|lowPass|highPass, hz, gainDb, q, on }
```

- **Legacy settings convert exactly.** Ten bands become ten `peak` filters at
  the same centres with octave width (Q ≈ 1.41), which is the Windows filter
  today. `AudioEqualizerSettings` stays as the stored format for graphic mode.
  New fields are optional, as `ARCHITECTURE.md` requires.
- **Automatic headroom from the real curve.** The peak of the computed
  response replaces the largest slider value, so stacked filters can't clip.
- **One response function** (`EqResponse.magnitudeDb(spec, hz, sampleRate)`,
  RBJ cookbook biquads) serves three jobs: the UI curve, headroom, and the
  parity tests for every engine.

### 3.2 Android: our own DSP in the Media3 sink

The new `StillwaveDspAudioProcessor` replaces `StillwaveMonoAudioProcessor`
and does the same job plus everything else. The maths lives in
**`native/core/dsp/`** (pure Kotlin, no `android.*`), so it can be tested on
the JVM and reused.

- **`Biquad`:** RBJ coefficients in double precision, transposed direct form
  II.
- **Click-free changes:** a new spec swaps coefficients through a short
  crossfade or per-sample ramp (about 20 ms), so slider drags never pop.
- **`Limiter`:** lookahead about 2 ms, ceiling −1 dBFS, release about 60 ms.
- **`Crossfeed`:** bs2b-style low-pass cross mix.
- **`StereoMatrix`:** balance, width, mono.
- **Formats:**
  - Input is PCM 16-bit or float; processing is in float.
  - Output is float when the sink allows it, otherwise 16-bit with TPDF
    dither.
  - The A0 spike confirms Media3 1.12 behaviour with float output plus
    processors.
- **Threading:** the spec arrives on the main thread, is published through an
  `AtomicReference`, and the audio thread picks it up between buffers. No
  allocation on the audio thread.
- **Spectrum tap:**
  - A ring buffer in the processor; FFT (1024, Hann) only while the EQ screen
    listens.
  - Results go to a separate EventChannel at at most 30 fps, never on the
    playback state stream (AGENTS.md: keep progress paths light).
  - No `Visualizer` API, so no RECORD_AUDIO permission.
- **Fallback:** `DynamicsProcessing` and the legacy `Equalizer` stay.
  - Flag **`dspEngine`** enables this path by default on Android.
  - If the processor fails to configure, the service falls back to DP and
    reports `EqualizerProcessingStatus.fallback`.
- **Cost estimate:**
  - About 20 biquads on stereo 48 kHz is under 5 M multiply-adds per second.
    That is well under 1% of one core on a mid-range phone.
  - Budget is checked in A2 with a JVM benchmark and on a device.
  - Audio offload stays off while processors run (as today).

### 3.3 Windows: a fuller libmpv and `AfChain` v2

The bundled `media_kit_libs_windows_audio` libmpv is the blocker: it has only
`equalizer`.

- **Option A, stay on the stock build:**
  - `equalizer` with `t=q` is a full parametric peak, so the user layer and
    most AutoEQ profiles (mostly peaks) work.
  - Shelves get approximated by peaks.
  - No limiter (headroom only), no crossfeed.
  - Zero packaging risk, partial features.
- **Option B, ship our own audio-only libmpv:**
  - A reproducible build script in `tool/` (mpv + FFmpeg with `--disable-everything`
    plus the decoders we need and the filters `equalizer, lowshelf, highshelf,
    lowpass, highpass, biquad, alimiter, volume, pan, crossfeed, extrastereo,
    stereotools, aresample` with soxr).
  - Built in CI, checksummed, swapped in by `tool/build_windows.ps1`.
  - Expected size increase: about 1–3 MB.
- **Recommendation: B, with A as the automatic fallback.**
  - `AfChain` v2 renders the spec to named FFmpeg filters, so FFmpeg computes
    coefficients at the real sample rate (48 kHz for Opus).
  - At start-up it probes once whether the filters exist. If a filter is
    missing, it drops to the peak-only chain and reports `fallback`, the same
    as Android.
- **Quality options:**
  - `audio-exclusive` (WASAPI exclusive: no system mixer, no system volume or
    effects), off by default, under Settings ▸ Desktop.
  - `audio-samplerate` left at the source rate.
  - The soxr resampler when one is needed.
- **Spectrum:** libmpv gives no PCM tap. Windows shows the curve without a
  live analyzer until a later phase checks mpv's `lavfi` `astats`/`ebur128`
  metadata or an `ao=pcm`-free route. Not promised.

### 3.4 Parity and testing

- **Dart:**
  - `EqResponse` against published RBJ reference values.
  - Legacy → spec conversion is exact.
  - AutoEQ / APO text parse and print round-trip.
  - Headroom.
  - `AfChain` v2 strings.
- **JVM (native/core):**
  - The impulse response of `Biquad` chains matches `EqResponse` within
    0.1 dB from 20 Hz to 20 kHz.
  - The limiter never exceeds its ceiling.
  - Ramps keep the per-sample step under a threshold (no clicks).
  - Dither statistics.
  - A benchmark.
- **Cross-engine (CI, optional):** render a sweep through ffmpeg CLI with the
  `AfChain` filters, and compare its response with `EqResponse`.
- **Device and ear checklist:**
  - Speaker, wired, Bluetooth, USB DAC.
  - Hold-to-compare.
  - Drag sliders while playing (no zipper or click).
  - Gapless transitions keep the EQ.
  - Normalization on loud and quiet tracks.
  - Windows exclusive mode on and off.

---

## 4. The equalizer, from the user's side

Keep the screen as approachable as today and add depth progressively:

1. **Graphic** (default): today's Simple/Detailed sliders.
   - The curve becomes the true response.
   - Detailed can switch to 15 or 31 bands (ISO centres).
2. **Parametric:**
   - Drag nodes on the curve: x is frequency, y is gain.
   - Mouse wheel, pinch, or the node sheet sets Q.
   - Pick a filter type per node; up to 16 filters.
   - Desktop: arrow keys nudge, Delete removes, double-click adds
     (DESKTOP_UI.md patterns).
3. **Headphone correction:**
   - Search the AutoEQ index by model. The index and profiles are fetched on
     demand from AutoEQ's public GitHub repository and cached, and nothing
     about the user is sent.
   - Shown as a separate, dimmed curve, and remembered per output device (the
     per-output plumbing exists).
4. **Tone and space:**
   - Bass/treble, balance, width, crossfeed (headphones only by default).
   - Loudness compensation, which adds bass and treble at low volume and
     follows the app or system volume.
5. **Dynamics:**
   - The limiter is always on when boosting (shown, not configurable at
     first).
   - Optional "night mode" compressor later.
6. **Presets:**
   - Built-ins re-tuned as parametric curves.
   - User presets.
   - Import/export as text (`Filter 1: ON PK Fc 105 Hz Gain 3.2 dB Q 0.70`)
     and a share string.
7. **Analyzer:** a live spectrum behind the curve (Android first).
8. **Stream info:** "Opus · 157 kbps · 48 kHz · SABR · web_remix", plus the
   processing path (DSP / DynamicsProcessing / fallback). In Settings and
   behind a long-press or right-click on the EQ status.

Design follows `DESIGN_SYSTEM.md` (flat, artwork-tinted, Manrope); the curve
uses the accent colour. Phones keep touch targets ≥ 48 px. Wide windows lay
the curve and node list side by side (DESKTOP_UI.md `desktopLayouts`).

---

## 5. Streaming quality changes

| Change | Where | Risk |
| --- | --- | --- |
| Quality setting: **Auto** (High on unmetered, user choice on metered), **High**, **Data saver**; replaces the `highQuality` bool, with the old value mapped | Dart prefs → `resolve(highQuality)`; Android reads metered state via `ConnectivityManager` | Low |
| Prefer Opus over AAC in `selectAudioSources` when the engine decodes Opus (Media3, mpv); keep AAC first for Apple | `audio_contracts.dart`, engine capability flag | Low; guarded by tests |
| Stream info readout (codec, bitrate, sample rate, transport, client) from the candidate maps the core already returns | Dart only | None |
| Downloads: **Original** (keep the Opus/WebM or M4A stream, remux to `.opus`/`.m4a` with tags and cover, no re-encode) as the new default; MP3 stays as an option at **320 kbps or V0** instead of 192k | Android FFmpegKit args, Windows ffmpeg args, a setting | Medium: tag/cover handling for Opus (Vorbis comments + METADATA_BLOCK_PICTURE) needs tests; MediaStore MIME types on Android |
| Media3 buffer tuning (`DefaultLoadControl` min/max buffer) for fewer rebuffers on SABR | Kotlin | Low; device test |
| Windows: exclusive mode option, soxr resampling | `MpvAudioEngine` | Low; off by default |
| Normalization 2.0: target level choice (−14 / −18 LUFS-equivalent), positive gain allowed up to +6 dB because the limiter now guarantees no clipping, and "album" mode that holds one gain across consecutive tracks of the same album | Dart + engines | Low |

---

## 6. Phases

Each phase ends with tests green, `flutter analyze` clean, docs updated, and
the flag still at `preview` until the ear checklist passes on that platform.

| Phase | Scope | Flag | Size |
| --- | --- | --- | --- |
| **A0 Spike** | Measure what plays (codec/rate/bitrate log + stream info readout); Media3 float + processor behaviour; JVM biquad prototype vs `EqResponse`; Windows libmpv filter probe; custom libmpv build proof | none (debug) | S |
| **A1 Model** | `AudioPipelineSpec`, `EqFilter`, `EqResponse` (true curve in today's UI), legacy conversion, AutoEQ/APO parser, headroom from response | `parametricEq` (all, preview) | M |
| **A2 Android DSP** | `native/core/dsp` (Biquad, ramps, Limiter, Crossfeed, StereoMatrix, dither); `StillwaveDspAudioProcessor`; bridge sends the spec; DP fallback kept | `dspEngine` (Android, preview) | L |
| **A3 Windows DSP** | Custom audio libmpv build + CI; `AfChain` v2 with probe and peak-only fallback; exclusive mode | `desktopDsp` (Windows, preview) | L |
| **A4 EQ UI** | Graphic 10/15/31, parametric node editor (touch + mouse/keys), import/export, preset re-tune | `parametricEq` | L |
| **A5 Correction and extras** | AutoEQ search and cache, per-output correction layer, bass/treble, loudness compensation, balance/width/crossfeed, limiter indicator | `headphoneCorrection`, `parametricEq` | M |
| **A6 Analyzer** | Android PCM tap + FFT EventChannel, curve overlay; Windows research | `audioAnalyzer` (Android, preview) | M |
| **A7 Streaming and downloads** | Quality setting with metered Auto, Opus preference, Original downloads + MP3 320/V0, buffer tuning, Normalization 2.0 | existing `downloads`/`desktopDownloads` + settings | M |

**Order:**

- A0 → A1 → A2 → A4 → A3 → A5 → A7 → A6.
- A1 already improves today's EQ visibly: the true curve and correct headroom.
- A2 removes the platform mismatch where most users are (Android).
- A7's "Original downloads" is independent and can run at any point.

**Promotion:**

- `dspEngine` and `desktopDsp` move to stable only after the device and ear
  checklist and a week of use with the fallback path unused in logs.
- Promoting `dspEngine` doesn't remove `DynamicsProcessing`; it stays as the
  fallback.

---

## 7. Risks and open questions

- **Media3 float output with custom processors.** Historically ExoPlayer
  skipped processors for float output. The A0 spike settles the Media3 1.12
  behaviour. If it is still a problem: process in float internally and output
  16-bit with dither.
- **Custom libmpv build upkeep.** We'd own security updates for FFmpeg/mpv.
  Mitigation: pin versions, build in CI, rebuild with media_kit releases, and
  keep the stock build as the fallback.
- **AutoEQ data.** The profiles are MIT-licensed measurements; we fetch them,
  we don't bundle them. Request the index only when the user opens the
  search.
- **Opus in downloads on Android.** Some third-party players handle `.opus`
  poorly. Keep MP3 available and explain the trade-off in the setting.
- **Loudness compensation needs the real volume.**
  - On Android, the app volume is 1.0 and the system stream volume matters,
    so read `STREAM_MUSIC`. It is approximate for Bluetooth absolute volume.
  - On Windows, the app slider is the volume.
  - Ship it off by default.
- **Battery.** The DSP itself is cheap; the analyzer runs only while visible.
- **Persistence.**
  - The parametric profile and correction layer go under new optional keys
    in the `stillwave` blob.
  - The Windows-only exclusive mode goes in `stillwave.desktop`, like other
    desktop state.

---

## 8. Done list

The implemented audio flags are stable on Android and Windows. See the
[platform matrix](PLATFORM_FEATURES.md#audio-rollout-docsaudiomd) for availability.

- [x] A0 findings (partial, see 8.1). Not yet measured on a device: float
      output, codec/bitrate across 20 tracks.
- [x] A1 `AudioEqualizerSettings.pipeline` (the spec), `EqFilter`,
      `EqResponse`, `ParametricEqText`, `GraphicLayout`; headroom from the
      real response (`eq_pipeline.dart`, `eq_pipeline_test`).
- [x] A2 Android DSP behind `dspEngine`: `native/core/.../dsp/StillwaveDsp.kt`
      (biquads with click-free crossfade, gain ramp, crossfeed, width,
      balance, mono, look-ahead limiter, TPDF dither) in
      `StillwaveDspAudioProcessor`; JVM tests (`StillwaveDspTest`, 7).
      **Device ear checklist not done.**
- [~] A3 `AfChain` v2 renders the pipeline with a filter probe
      (`LibmpvFilters`) and a fitted 31-band fallback; exclusive mode setting.
      **The custom libmpv build is not done** (see 8.1).
- [x] A4 Parametric node editor (touch, mouse wheel, keys), 10/15/31 bands,
      APO import/export, saved curves (`eq_editor.dart`).
- [~] A5 AutoEQ search and per-output correction, bass/treble, balance,
      width, crossfeed. Loudness compensation and the limiter indicator are
      not done.
- [~] A6 Android PCM tap + FFT (`SpectrumTap`) drawn behind the curve, polled
      over the method channel (not an EventChannel). Windows: none.
- [~] A7 Auto/High/Data saver with metered Auto (Android), Opus first for
      progressive players, stream info readout, Original downloads (default)
      and MP3 320k. Not done: V0, Opus cover art, Media3 buffer tuning.
      Normalization was removed instead of reworked (see STREAMING.md).
- [x] STREAMING.md and PLATFORM_FEATURES.md updated.

### 8.1 Findings so far

- **What plays.** InnerTubeX's `AudioQuality.HIGH` already prefers Opus/WebM
  (itag 251, about 130–160 kbps, 48 kHz): its format score is WebM 100,
  MP4 50, then stereo, bitrate and sample rate (checked in the pinned jar).
  The Dart progressive path (`selectAudioSources`) ranked AAC first; with
  `audioQuality` it now ranks Opus first when WebM is allowed.
- **libmpv filters.** The stock media_kit audio libmpv has only `equalizer`.
  media_kit's *video* libmpv also lacks `lowshelf`, `highshelf`, `lowpass`,
  `highpass`, `alimiter`, `crossfeed`, `extrastereo` and `stereotools`. So the
  full Windows chain needs our own FFmpeg/libmpv build. Until then
  `AfChain` fits the whole pipeline to 31 peaks (within 0.8 dB in tests) and
  skips the limiter, crossfeed and width.
- **macOS.** `LibmpvFilters.probe` also looks for `libmpv.2.dylib`, and the
  audio flags are off on Apple platforms, so a macOS build starts from the
  same fallback.
- **Downloads.** `-c:a copy -f opus` (WebM to Ogg Opus) and
  `-c:a copy -movflags +faststart -f ipod` (AAC to M4A) were checked with the
  bundled ffmpeg.exe: tags kept, no re-encode. Android writes `audio/ogg` and
  `audio/mp4` to MediaStore; not yet checked on a device.
