# Streaming integration

## Boundaries

`main()` creates `MusicSession.live()` by default. `STILLWAVE_DEMO=true` selects the offline mock implementation. Tests and previews can inject a `MusicSession` into `StillwaveApp`; the parameterless widget retains the deterministic demo default for existing widget tests.

- `MusicRepository`: asynchronous catalog search and metadata access.
- `YoutubeMusicRepository`: YouTube search, stable `yt:<video-id>` IDs, thumbnail metadata, and playback source resolution.
- `CatalogViewModel`: discovered/cached track metadata, Home shelves, loading/retry state.
- `SearchViewModel`: debounced search, loading/error/results, history and stale-response guards.
- `PlaybackResolver`: transient audio-only stream candidates, resolved at play time.
- `StreamingPlaybackController`: stop-before-resolve, request generations, bounded resolution, one refresh after player failure and sanitized errors.
- `AudioEngine` / `JustAudioEngine`: native play/pause/seek and player event translation.
- `PlaybackViewModel`: the app's shared transport/queue state, backed by real engine snapshots in live mode and a timer only in demo mode.

The UI and feature ViewModels remain shared. Local metadata persistence makes live favorites and playlists usable across restarts. Temporary signed stream URLs are never stored in preferences or intentionally logged. A fresh live library starts empty; existing saved preferences and library entries remain available. Old fictional preview tracks display a playback explanation instead of pretending to stream.

## Android provider strategy

Android search, home shelves, and stream resolution use the pinned Metrolist InnerTubeX stack through `stillwave/metrolist`. The bridge uses its InnerTube client, remote player configuration and cipher services, BotGuard PO-token provider, content-aware client fallback, and client health feedback. Resolved direct audio streams and their required request headers are passed to Stillwave's existing audio engine. Stream URLs stay transient in memory.

Android resolution enables InnerTubeX SABR and passes its bootstrap into a seekable, disk-backed Media3 data source. SABR is attempted first when available, with the direct stream retained as a fallback candidate. The prior VisionOS InnerTube and Android SDK-less strategy remains the fallback implementation on non-Android targets. Android search applies InnerTubeX song, album, artist, and featured-playlist filters; provider-backed album, artist, and playlist pages load continuation pages as the user scrolls. Home also expands collection cards within its shelves.

Only compatible, nonempty audio URLs are used. AAC/MP4 is preferred, with Opus/WebM fallback on supported targets; Apple platforms exclude WebM. High quality orders each compatible format by descending bitrate; standard reverses bitrate preference. Signed query strings stay intact, with only a format fragment hint added. A new play request invalidates older resolution work and stops previous playback. Source failures refresh once, then expose retry in the player. Android feeds playback success and failure back to the provider's client health monitor and avoids reusing a failed cached stream.

The reference project is unchanged. Its source resolution behavior was adapted behind Stillwave's provider and playback boundaries.

## Platforms and limitations

Android/iOS/macOS use just_audio's native implementation. Linux/Windows use just_audio_media_kit with the corresponding native audio libraries. Android's main manifest permits network access; macOS entitlements allow outbound network connections. Windows native plugin builds require the host's symlink support.

Android playback now runs in a service-owned Media3 player/session, with lock-screen and notification transport controls while the Flutter activity is backgrounded. Direct and SABR candidates include provider playback metadata. Casting, authenticated library sync, and durable offline audio are still outstanding. iOS/macOS/Linux/Windows still use Stillwave's previous resolver and local playback engines. Live audio follows system routing. Offline downloads remain an explicitly simulated demo feature.

Browser extraction/playback may be blocked by CORS and autoplay policies. Use Android for real streaming verification; demo mode remains fully offline across UI targets.

Future provider adapters should implement MusicRepository and PlaybackResolver, and can reuse AudioEngine. Background playback and durable audio download storage should be separate transport/storage additions, preserving ViewModel state ownership.
