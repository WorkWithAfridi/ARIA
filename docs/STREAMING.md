# Streaming integration

## Boundaries

`main()` creates `MusicSession.live()` by default. `STILLWAVE_DEMO=true` selects the offline mock implementation. Tests and previews can inject a `MusicSession` into `StillwaveApp`; the parameterless widget retains the deterministic demo default for existing widget tests.

- `MusicRepository`: asynchronous catalog search and metadata access.
- `YoutubeMusicRepository`: YouTube search, stable `yt:<video-id>` IDs, thumbnail metadata, and playback source resolution.
- `CatalogCubit`: discovered/cached track metadata and Home loading/retry state.
- `SearchCubit`: debounced search, loading/error/results, history and stale-response guards.
- `PlaybackResolver`: transient audio-only stream candidates, resolved at play time.
- `StreamingPlaybackController`: stop-before-resolve, request generations, bounded resolution, one refresh after player failure and sanitized errors.
- `AudioEngine` / `JustAudioEngine`: native play/pause/seek and player event translation.
- `PlaybackCubit`: the app's shared transport/queue state, backed by real engine snapshots in live mode and a timer only in demo mode.

The UI and existing library Cubits remain shared. Local metadata persistence makes live favorites and playlists usable across restarts. Temporary signed stream URLs are never stored in preferences or intentionally logged. A fresh live library starts empty; existing saved preferences and library entries remain available. Old fictional preview tracks display a playback explanation instead of pretending to stream.

## Adapted client strategy

The implementation follows `E:\Developer\YTM Player`: explicitly request the VisionOS InnerTube client, then Android SDK-less as fallback. This avoids the default client's TV fallback that caused empty URL/403 errors in the source project. Retain the explicit profile when upgrading the pinned extractor dependency.

Only compatible, nonempty audio URLs are used. AAC/MP4 is preferred, with Opus/WebM fallback on supported targets; Apple platforms exclude WebM. High quality orders each compatible format by descending bitrate; standard reverses bitrate preference. Signed query strings stay intact, with only a format fragment hint added. A new play request invalidates older resolution work and stops previous playback. Source failures refresh once, then expose retry in the player.

The reference project is unchanged. Its source resolution behavior was adapted behind Stillwave's Cubits, rather than replacing the UI with the reference app.

## Platforms and limitations

Android/iOS/macOS use just_audio's native implementation. Linux/Windows use just_audio_media_kit with the corresponding native audio libraries. Android's main manifest permits network access; macOS entitlements allow outbound network connections. Windows native plugin builds require the host's symlink support.

This integration is foreground streaming, matching the reference service. It does not add background service/lock-screen media controls, casting, authentication, offline audio storage or a dedicated YouTube Music album/artist API. Live audio follows system routing. Android equalizer gains use nearest supported hardware bands and platform gain limits; unsupported outputs retain preferences without interrupting playback. Offline downloads remain an explicitly simulated demo feature.

Browser extraction/playback may be blocked by CORS and autoplay policies. Use Android for real streaming verification; demo mode remains fully offline across UI targets.

Future provider adapters should implement MusicRepository and PlaybackResolver, and can reuse AudioEngine. Background playback and durable audio download storage should be separate transport/storage additions, preserving Cubit state ownership.
