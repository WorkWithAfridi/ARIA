---
name: desktop-audio
description: Work on desktop audio (Windows and macOS) - MpvAudioEngine on libmpv through media_kit, gapless, output devices, AfChain EQ rendering, the libmpv filter probe, Explore preview pool, and which audio flags a desktop platform may claim.
---

# Desktop audio (libmpv)

Windows and macOS share `MpvAudioEngine` (`lib/data/audio/mpv_audio_engine.dart`)
and `MediaKitPreviewEngine` (`lib/data/audio/preview_engines.dart`). Read
`docs/AUDIO.md` (§3.3, §8.1), `docs/STREAMING.md` (gapless), `docs/MACOS.md`
D3 and `docs/PLAYER_QUEUE.md` before changing them.

## Facts that are easy to get wrong

- The stock media_kit libmpv on both platforms has **only** the FFmpeg
  `equalizer` filter (plus `aresample`). No `volume`, `pan`, `aformat`,
  shelves, `alimiter`, `crossfeed`, `stereotools`. `AfChain` fits the whole
  pipeline to 31 peaking bands and uses mpv `volume` for gain and
  `audio-channels` for mono.
- `LibmpvFilters.probe` reads the library that holds the filters:
  `libmpv-2.dll` beside the exe on Windows, `Avfilter.framework` in
  `Contents/Frameworks` on macOS.
- Gapless uses mpv's playlist (`gapless-audio=weak`, `prefetch-playlist`);
  the controller's `enqueue` adds the next loopback URL.
- macOS libmpv: `media_kit_libs_macos_audio` (pinned universal xcframeworks,
  minimum macOS 11). Output is Core Audio; device ids come from mpv's
  `audio-device-list` (`coreaudio/<uid>`).
- Never label playback as lossless, hi-res or bit-perfect. YouTube streams
  are Opus ~130–160 kbps or AAC; see `docs/AUDIO_HIFI.md`.

## Flags

`mpvEngine`, `pooledPreview`, `parametricEq`, `headphoneCorrection`,
`audioQuality`, `desktopDsp`, `originalDownloads`. A flag a platform claims
must match what the engine really does there; keep unsupported controls off.

## Checks

```sh
flutter test test/af_chain_test.dart test/eq_pipeline_test.dart test/gapless_test.dart
flutter test integration_test/macos_playback_test.dart -d macos     # macOS, real audio
flutter drive --driver=test_driver/integration_test.dart \
  --target=integration_test/windows_playback_test.dart -d windows --profile   # Windows
```
