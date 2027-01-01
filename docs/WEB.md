# Web: ARIA in a browser

ARIA runs as a plain website: no server of ours, no relay, no extension. It is
the same app and the same Kotlin core as the other platforms; only the edges
(network, player, system controls) are the browser's.

## Build and run

```sh
./android/gradlew -p native/web installWebCore   # builds web/core/aria-core.js
flutter build web --release                      # output in build/web
python -m http.server 8080 -d build/web          # http://localhost:8080
```

To host it, pack it first:

```sh
flutter build web --release --base-href /ARIA/
python tool/package_web.py                       # build/web-dist
python tool/embed_host/serve.py                  # http://localhost:8080/ARIA/
```

In Git Bash, set `MSYS_NO_PATHCONV=1` or `/ARIA/` turns into a Windows path.

`.github/workflows/pages.yml` does this on every push to `main` and publishes to
https://workwithafridi.github.io/ARIA/. GitHub Pages lets browsers keep each file
for ten minutes, so `package_web.py` puts everything in `v/<hash>/` and only
`index.html` keeps its address. An old app can then never load a new core. A
cached `index.html` whose version is gone fetches itself again, once.

`web/core/` is build output and not in git. Without the first command the app
opens, but every catalog call answers `engine_unavailable`.

## How it works

| Piece | Where |
| --- | --- |
| Shared core and InnerTubeX, compiled with Kotlin/JS | `native/web`, sources in `native/core/src/main` and `native/core/src/web` |
| Dart to core, JSON both ways | `WebCoreTransport` → `callWebCore` (`web_core_bridge_web.dart`) → `window.ariaCore.call` |
| The core's HTTP engine | `PageEngine.kt` → `window.ariaFetch` (`web/aria_fetch.js`) |
| Player | `JustAudioEngine` (an `<audio>` element); Explore uses `JustAudioPreviewEngine` |
| `aria/desktop` host | `installWebHost()`: Media Session and full screen |
| Flags | `_webTable` and `_webDesktopTable` in `features.dart`. A browser on a desktop OS also gets the desktop UI |

`native/web` unpacks the published `sources` jars of InnerTubeX and quackjs and
compiles them unchanged, with a few `actual` declarations of ours. There is no
fork. The JS bundle is 1.5 MB (425 KB gzipped) and loads on the first catalog
call.

### Reaching YouTube from a page

InnerTube answers 403 when `Origin` is another website, but accepts the opaque
origin `null`. A `<iframe sandbox="allow-scripts">` has that origin, so
`aria_fetch.js` sends YouTube requests from a hidden one. The JSON goes as
`text/plain` with no other header, which avoids a preflight.

**This is the build's biggest risk.** It relies on behaviour YouTube does not
document and could close at any time; search, Home and playback would all stop.

YouTube's HTML and player script stay unreadable. So:

- InnerTubeX's visitor ID page (`sw.js_data`) is answered from InnerTube's
  `visitor_id` endpoint, in the same shape.
- The player refuses some of those IDs for every song (400
  `FAILED_PRECONDITION`, about one visit in four on 2027-01-01). `aria_fetch.js`
  then asks for another ID, retries up to three times and keeps the one that
  works for the rest of the visit.
- `CorePlatform.configParser` lets the web skip the watch page
  (`WebConfigParser`). There is no signature timestamp, so only the clients that
  give out plain URLs play (VISIONOS in practice).
- `BuiltInYoutubeProvider` (youtube_explode reads those pages) is off.

Image hosts answer 429 to a localhost `Referer`, so the page sends none.

## What does not work, and why

`googlevideo.com` sends CORS headers only to Google's own origins (checked with
`null`, our own, youtube.com and google.com). An `<audio>` element may play the
stream, but script may not read its bytes. That rules out, for YouTube audio:

- the equalizer, normalization, mono and the analyzer (Web Audio outputs silence
  for such a source);
- downloads and offline playback;
- SABR, and gapless joins through Media Source.

The equalizer, downloads and the offline library are therefore hidden on the web
for now (2027-01-01), through `Features.showsEqualizer` and `showsDownloads`. To
bring one back, change that getter.

Also missing: NewPipe and yt-dlp (need a JVM or a process), Spotify import
(CORS), self-hosted servers, local files, and the remote provider kill switch
(GitHub's release download has no CORS, which logs one console error).

## Open work

1. Check Firefox, Safari, a real phone, and an HTTPS host. Autoplay rules and
   background tabs differ, and Safari's Opus support varies.
2. State is one JSON blob in `localStorage`, which holds about 5 MB. A new
   profile already used 0.37 MB. Move it to IndexedDB before it fills.
3. Equalizer and downloads for sources whose bytes are readable (Audius,
   Internet Archive, the listener's server).
4. PWA: offline app shell and install prompt.
5. Embedding in the portfolio and checks on real phones: `docs/WEB_EMBED.md`.
6. The release job raises the version after the push that Pages builds, so the
   live site reports the previous version number until the next push.

## Verification log

2027-01-01, Windows 11, headless Chrome, release build served from localhost:

- Core alone: search, typed search, suggestions, Home, moods, chart artists,
  radio, related tracks and resolve all answer.
- App at 390×844: onboarding with artwork, Home, search, playing a search
  result, synced lyrics, skip, Explore clips.
- App at 1440×900: desktop shell, Library, Explore, Equalizer, Settings; play,
  next, seek, volume; Media Session title, play state, pause, seek and next.
- First play about 1.2 s after the click. Home's catalog call finishes 1.4 s
  after it starts.
- Not checked: other browsers, real phones, long sessions, HTTPS hosting.

Blocked site storage no longer stops the app: `index.html` keeps settings in
memory instead. Embed mode and packing: see the log in `docs/WEB_EMBED.md`.

2027-01-01, refused visitor IDs: on the live site 5 of 21 fresh visits could not
play. With the retry, 8 of 8 played against YouTube, one of them after a refusal
(headless Chrome, packed build).
