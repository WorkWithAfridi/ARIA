# Streaming integration

## Boundaries

`main()` creates `MusicSession.live()` by default. `ARIA_DEMO=true` selects the offline mock implementation. Tests and previews can inject a `MusicSession` into `AriaApp`; the parameterless widget retains the deterministic demo default for existing widget tests.

- `MusicRepository`: asynchronous catalog search and metadata access.
- `YoutubeMusicRepository`: YouTube search, stable `yt:<video-id>` IDs, thumbnail metadata, and playback source resolution.
- `CatalogViewModel`: discovered/cached track metadata, Home shelves, loading/retry state.
- `SearchViewModel`: debounced search, loading/error/results, history and stale-response guards.
- `PlaybackResolver`: transient audio-only stream candidates, resolved at play time.
- `StreamingPlaybackController`: stop-before-resolve, request generations, bounded resolution, one refresh after player failure and sanitized errors.
- `AudioEngine`: native transport and event translation, implemented by NativeMedia3AudioEngine on Android and JustAudioEngine elsewhere.
- `PlaybackViewModel`: the app's shared transport/queue state, backed by real engine snapshots in live mode and a timer only in demo mode.

The UI and feature ViewModels remain shared. Local metadata persistence makes live favorites and playlists usable across restarts. Temporary signed stream URLs are never stored in preferences or intentionally logged. A fresh live library starts empty; existing saved preferences and library entries remain available. Old fictional preview tracks display a playback explanation instead of pretending to stream.

## Android provider strategy

With `Feature.providerChain` (preview), playback resolves through `ProviderChainResolver`: InnerTubeX first, then NewPipeExtractor in the same core, a self-hosted Piped/Invidious instance, the built-in `youtube_explode_dart` path and opt-in catalogs, with per-provider health, failover after a player error and Settings ▸ Music sources (`docs/PROVIDERS.md`). The core's `resolve` takes an `engine` argument (`innertubex` by default, `newpipe`).

Android search, home shelves, and stream resolution use the pinned InnerTubeX library through `aria/catalog`. The bridge uses its InnerTube client, remote player configuration and cipher services, BotGuard PO-token provider, content-aware client fallback, and client health feedback. Resolved direct audio streams and their required request headers are passed to ARIA's existing audio engine. Stream URLs stay transient in memory.

Android resolution enables InnerTubeX SABR and passes its bootstrap into a seekable, disk-backed Media3 data source. SABR is attempted first when available, with the direct stream retained as a fallback candidate. The prior VisionOS InnerTube and Android SDK-less strategy remains the fallback implementation on non-Android targets. Android search applies InnerTubeX song, album, artist, and featured-playlist filters; provider-backed album, artist, and playlist pages load continuation pages as the user scrolls. Home also expands collection cards within its shelves.

Android Home uses the same stack: `home` returns charts, curated searches and the account feed with the provider's mood/activity chips, `home` with a chip's `params` loads that chip's shelves, and `relatedPage` returns a song's radio plus its Related page (similar songs, artists and playlists). All requests are time-bounded and fall back to search or radio. See [HOME_RECOMMENDATIONS.md](HOME_RECOMMENDATIONS.md).

Only compatible, nonempty audio URLs are used. AAC/MP4 is preferred, with Opus/WebM fallback on supported targets; Apple platforms exclude WebM. High quality orders each compatible format by descending bitrate; standard reverses bitrate preference. Signed query strings stay intact, with only a format fragment hint added. A new play request invalidates older resolution work and stops previous playback. Source failures refresh once, then expose retry in the player. Android feeds playback success and failure back to the provider's client health monitor and avoids reusing a failed cached stream.

The reference project is unchanged. Its source resolution behavior was adapted behind ARIA's provider and playback boundaries.

## Platforms and limitations

iOS/macOS use just_audio's native implementation. Linux/Windows use just_audio_media_kit with the corresponding native audio libraries. Android's main manifest permits network access; macOS entitlements allow outbound network connections. Windows native plugin builds require the host's symlink support.

Android playback now runs in a service-owned Media3 player/session, with lock-screen and notification transport controls while the Flutter activity is backgrounded. Direct and SABR candidates include provider playback metadata. Casting, authenticated library sync, and durable offline audio are still outstanding. iOS/macOS/Linux/Windows still use ARIA's previous resolver and local playback engines. Live audio follows system routing. Offline downloads remain an explicitly simulated demo feature.

Browser extraction/playback may be blocked by CORS and autoplay policies. Use Android for real streaming verification; demo mode remains fully offline across UI targets.

Future provider adapters should implement MusicRepository and PlaybackResolver, and can reuse AudioEngine. Background playback and durable audio download storage should be separate transport/storage additions, preserving ViewModel state ownership.

## Equalizer processing

`EqualizerAudioEngine` carries ten band gains (31 Hz to 16 kHz, `AudioEqualizerSettings.frequencies`), master bypass, preamp (−12 to +6 dB), automatic headroom and mono, independently of playback snapshots. MusicSession applies changed configurations only; progress and processing-status events do not trigger DSP updates. Preferences keep up to 20 named curves; five-band curves from older snapshots are spread over ten bands on a log-frequency scale (`AudioEqualizerSettings.expandBands`).

Android Media3 playback runs one gain stage: the EQ preamp (minus automatic headroom).
- **Android 9+:** a session-scoped `DynamicsProcessing` effect with ten fixed pre-EQ bands (cutoffs halfway between centres), an input gain that can boost, and a limiter at −1 dBFS.
- **Older devices, or if `DynamicsProcessing` fails:** `android.media.audiofx.Equalizer`, with each device band read off the ten-band curve; the gain can then only cut, through player volume.

Effects are recreated with audio-session changes and released on loss of control. EQ updates are coalesced at 50 ms and never start the playback service. Latest settings accompany each play request.

**No loudness normalization.** Every track plays at its own level. The "Normalize volume" setting was removed: it lowered most tracks by several dB and, on Windows, could push quiet ones past 100% into clipping. InnerTubeX still returns `loudnessDb` and `AudioSourceCandidate` still carries it, but no engine applies it; an old `normalizeVolume` key in saved data is ignored.

**Mono and ARIA DSP.** `AriaDspAudioProcessor` sits in the ExoPlayer audio sink. Without a spec it is the old mono processor (averages stereo 16-bit PCM, toggles live). With `dspEngine` enabled by default on Android the bridge sends the whole pipeline (`EXTRA_DSP_FILTERS` as `[type, hz, gain, q]`, stereo, preamp) and the processor runs `AriaDsp` from `native/core` (biquads, crossfeed, width, balance, look-ahead limiter, dither); `DynamicsProcessing` and the legacy equalizer are released while it runs and remain the fallback. The bridge also answers `spectrum` / `spectrumStop` (64 log bands from a PCM tap, only while the equalizer page polls) and `networkMetered`. See `docs/AUDIO.md`.

**Quality and downloads (`audioQuality`, `originalDownloads`).** Auto streams high quality unless `networkMetered` says otherwise; Data saver asks for the lowest bitrate. Downloads default to Original: FFmpeg copies the stream into `.opus` (Ogg) or `.m4a` with tags. "Convert downloads to MP3" encodes at 320 kbps. Without the flags downloads are MP3 192k.

**Outputs.** `AriaMedia3Bridge` registers an `AudioDeviceCallback` while Flutter listens and sends `{output, outputName}` events (speaker, wired, bluetooth, usb, other; Android 13+ asks `getAudioDevicesForAttributes`, older versions prefer Bluetooth, then USB, then wired). `NativeMedia3AudioEngine` exposes them as `OutputAwareAudioEngine.outputs`; `EqualizerViewModel` remembers a preset per output key and switches when the output changes.

Processing status distinguishes ready, active, bypassed and unavailable outputs. Optional effect creation/control failures leave playback running at unity volume and report unavailable. Other platforms retain settings without claiming live processing. The retained JustAudio Android engine implements the same configuration contract. Hardware band ranges and audio routing can vary, so actual sound processing requires an Android device check.

## Background playback and paginated browsing

Android's `AriaApplication` owns the Flutter engine and provider/media bridges. Activity detachment keeps the queue owner and transient source resolver running; re-entering the app reuses the engine. The service explicitly registers its MediaSession with MediaSessionService because Flutter controls it without binding a MediaController. Media3 manages the public MediaStyle notification, artwork, seek state and standard transport actions. A monochrome ARIA icon identifies status-bar playback. Audio focus, becoming-noisy events and network/CPU wake handling remain native. Active playback or source transitions survive task removal; force-stop and OS process termination are not playback-resumption guarantees.

### Pre-resolve and gapless transitions

About 8 s after a track starts playing, `PlaybackViewModel` asks `StreamingPlaybackController.prepareNext` for the next song (nothing when repeat-one or the end-of-track sleep timer is set; first song again for repeat-all). The controller resolves it once and caches the sources for 20 minutes (or until they expire), so starting it later skips resolution. Queue edits that change the next song re-prepare it.

When the engine is a `GaplessAudioEngine` (Android Media3), the controller also queues the first source in the service through `enqueue` on `aria/media3` (and `clearNext` to drop it). The service adds it as a second ExoPlayer media item; on an automatic transition it swaps the playback generation and SABR resource, trims the finished item, and broadcasts a state event with `transitioned: true`. The Dart engine promotes the queued sources before its generation filter, the controller emits on `transitions`, and `PlaybackViewModel` makes the song current without restarting the engine. Queued generations are offset by `1 << 20` from play generations so late events cannot be confused. A `play`, `transition` or `stop` drops anything queued and releases its SABR resource. Crossfade is not implemented.

Remote next/previous commands cross `RemoteTransportAudioEngine` into the existing queue owner, preserving shuffle and previous-track restart behavior. Availability updates only when queue capabilities change. `TransitionAudioEngine` stops the old audio while retaining a buffering service/session during bounded source resolution; explicit stop, disposal or resolution failure tears down the service. Native commands and snapshots are tagged with the playback generation. The latest service state is sent when a bridge listener reconnects.

Home preview sizes are independent of generated playlist contents. `GeneratedPlaylistViewModel` owns a deduplicated browsing snapshot, fills toward 30 tracks, and appends batches of 30 using `PaginatedRecommendationsRepository` radio continuations. When a radio ends, another track in that playlist can seed further related music. Requests are bounded, loading/error states support retry, and closed views ignore late results. Offline browsing uses only its initial snapshot. Collection pages expose automatic near-end paging plus an explicit load-more action. Fetching never starts playback.

Search fills short initial category pages toward 30 unique items and preserves provider continuations for both categorized and All searches. All-search cursors retain each category's continuation. Failed page requests keep their retryable cursor and loaded items; query/category generations reject stale responses. Paging fetches real provider results rather than repeating a small preview.

Search "Browse all" uses two bridge methods on `aria/catalog`: `moods` (InnerTubeX `moodsAndGenres()`, tiles with title, `browseId`, `params`, colour; cached a day in `YoutubeMusicRepository`) and `moodPage` (`browsePage(browseId, params)`, expanded into `DiscoverySection`s). `aria/downloads` also answers `size` (file size of a downloaded track) for the Downloads page. Onboarding's "Trending worldwide" uses `chartArtists` (`countries`: ISO codes, `ZZ` for Global): the core posts an anonymous WEB_REMIX `browse` of `FEmusic_charts` with `formData.selectedValues` per country (InnerTubeX's `charts` cannot pick a country), parses the "Top artists" shelf and the country menu (`ChartArtists.kt`), and returns `{markets: [{country, artists}], countries: [{code, name}]}`. The provider's unfiltered search page is not used because it omits songs and albums; All search stays a per-category fan-out.

Network/emulator checks: `flutter test integration_test/discovery_paging_test.dart -d <android-id>`. The background integration test additionally expects the host to send Home, media-next, pause and play at its logged stages; inspect `dumpsys media_session`, `dumpsys notification` and the service while locked, then return to the app before teardown. It does not change system volume or clear user preferences.

### Public audio downloads (Android 10+)

New downloads are converted to tagged 192 kbps MP3 audio in `Music/ARIA` through
Android MediaStore. Title, artist, and album are registered with the audio
library; other music apps can discover the files, and the track action sheet
can share a downloaded audio file using a temporary read grant.

The download queue resolves sources independently of playback, transfers one
track at a time, reports byte progress, supports cancellation and retry, and
honors the Wi-Fi-only preference. Both HTTPS sources and the existing SABR
reader are supported. Source audio is staged privately, then FFmpegKit Audio
8.1.9 / LAME converts it to MP3. Download progress occupies 0–85%; conversion
occupies 85–99%. The UI shows “Converting to MP3” during encoding. Cancellation
stops the transfer or the encoder session and removes unfinished files. Original
M4A downloads remain playable. MP3 output includes ID3 title, artist, and album
tags. Library notices are bundled under Android assets/licenses. A data-sync foreground service keeps an active transfer
running when the activity is hidden. Album/playlist actions fetch remaining
collection pages before queueing tracks. Completed transfers are checked for
nonzero size, expected byte length when known, and readable audio duration
before their pending MediaStore row is published. Errors/cancellation remove
the unpublished file; pending rows from a killed process are cleaned next launch.

The persisted `downloadFiles` map stores content URIs keyed by track ID. Startup
checks those URIs and drops missing files. Playback prefers a verified local URI
before resolving a network source; explicit offline mode never falls back to
network resolution. The Downloads view includes queued, active, failed, and
completed tracks. Deleting a download deletes its public file after confirmation.
The previous timer-based `downloads` flags are deliberately not trusted as files.

Transfers interrupted by process termination must be retried; this version does
not persist/resume queued or partial transfers. Public storage downloads are
Android-specific; other platforms report that limitation. The native encoder is exercised by Mp3Instrumentation with generated AAC and
WebM/Opus inputs, checking MP3 codec, duration, and embedded tags on an Android
emulator. Provider-dependent transfers, notification behavior, and third-party
player discovery still require full device validation before release.

### Home screen widgets (Android)

Two widgets (Now Playing, Start listening) are described in [WIDGETS.md](WIDGETS.md). The streaming-side contract:

- Channel `aria/widgets` (`AriaWidgetBridge.kt` ↔ `widget_platform.dart`): Dart calls `update` with the snapshot JSON, `takePending` (commands queued while Flutter booted) and `pin`; native calls `command`. The settings page also uses `placed`, `info`, `openPermissions` and `configure` (`WidgetPinning`); a `pinned` command from the pin `successCallback` is routed to the page, not to `WidgetSync`.
- The playback service reports play state and position to `WidgetStore` on `onIsPlayingChanged`, `onPlaybackStateChanged`, `onPositionDiscontinuity` and `onMediaItemTransition`. Dart never pushes progress ticks.
- `ACTION_WIDGET_TOGGLE` toggles playback in the service when a song is loaded, otherwise sends `resume` to Dart. `ACTION_PREPARE` promotes the service to the foreground while Flutter resolves a song and stops it after 30 s if nothing loaded (`noSourceCheck`).
- Commands handled by `WidgetSync`: `resume`, `next`, `previous`, `like`, `jump`, `playSong` (with a `list` of `liked`, `downloads` or Quick picks), `playMix`, `shuffleLiked`, `open`.

### Explore previews (Android)

The Explore feed ([EXPLORE.md](EXPLORE.md)) plays clips on a separate player so the main queue, media session and notification are untouched.

- `AriaPreviewPlayer.kt` keeps up to three ExoPlayers (the card on screen and its neighbours). It is created with the playback engine in `AriaApplication` and uses the same SABR (`aria-sabr`) and HTTP data sources, so it plays every stream the main player can.
- Channel `aria/preview`: `load {id, url, headers, startMs}`, `play {id, startMs, clipMs, loop}`, `pause`, `resume`, `release {keep}`, `stop`. Events on `aria/preview/events`: `{id, state: ready|playing|paused|ended|error|position, positionMs, durationMs}`. A 100 ms ticker does the fades, the clip end and the loop.
- It requests audio focus and pauses on becoming noisy. Dart pauses the main player before a clip starts.
- `aria/catalog` method `hook(videoId)` reads the "Most replayed" heat markers from `next` (WEB client) and returns `{startMs, durationMs, score, markers}` or null.

### Library backup files (Android)

Channel `aria/backup` (`AriaBackupFiles.kt`, registered by `MainActivity`): `save {name, text}` opens the system create-document picker and writes the file; `open` opens the document picker and returns the text (32 MiB cap). No storage permission. Auto Backup includes only `FlutterSharedPreferences.xml`.

### Runtime permissions (Android)

Channel `aria/permissions` (`AriaPermissions.kt`, registered by `MainActivity`): `notificationStatus` returns `granted`, `denied` or `notNeeded` (before Android 13), and `requestNotifications` shows the system prompt and returns whether notifications are allowed. Onboarding asks only for download progress notifications; media-session notifications are exempt, so playback controls never depend on it.

