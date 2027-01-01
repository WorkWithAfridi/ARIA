# Web: "Install app" and the portfolio mini player

Status, 2027-01-01: **E0–E2 are built and live at
https://workwithafridi.github.io/ARIA/.** E3 is in the portfolio's repository. Read `docs/WEB.md` first for how
the browser build works.

Two goals:

1. The web version offers **Install app**, which opens the latest GitHub release.
2. ARIA opens from the owner's portfolio, and a song keeps playing in a **mini
   player** while the visitor browses the rest of the portfolio.

## Decisions

| # | Decision | Why |
| --- | --- | --- |
| E1 | The portfolio keeps **one ARIA iframe** above its routes for the whole visit, and only resizes it: full view on `/aria`, mini elsewhere | Audio stops when its document unloads. The portfolio is a client-routed React app, so a frame outside the routes never unloads |
| E2 | **ARIA draws the mini player itself**, as a layout inside the same frame | The tap lands in the document that plays, which is what Safari wants. One player and one state |
| E3 | ARIA is hosted **on its own origin** (GitHub Pages from this repo), not in the portfolio's Firebase site | See "Hosting" |
| E4 | The frame loads **only when the visitor opens ARIA** | A first load is about 2.7 MB compressed |
| E5 | The portfolio and ARIA talk through a small `postMessage` protocol with a list of allowed origins | They are on different origins, and any site can frame a GitHub Pages site |
| E6 | "Install app" opens `releases/latest`. Direct per-system downloads come later | The page always works. Asset names contain the version, so there are no stable direct links |

## What was tested

A fake portfolio framing the real release build in headless Chrome on Windows,
with a real song, both same-origin and cross-site (`127.0.0.1` and `localhost`):

| Check | Same origin | Cross-site |
| --- | --- | --- |
| App starts in the frame, YouTube requests work | yes | yes |
| Play from a click inside the frame | yes | yes |
| Keeps playing through `pushState` navigation and a resize to 380×80 | yes | yes |
| Keeps playing with the frame at `display: none` | yes | yes |
| Song ends while hidden: the next one starts | yes | yes |
| `localStorage` is still there after a reload | yes | yes |
| A click on the host page only lets the frame start audio (`allow="autoplay"`) | yes | yes |
| Moving the iframe in the DOM | **reloads it, music stops** | same |
| Document Picture-in-Picture opened from the frame | **refused, top-level only** | same |

At 380×80 today's app shows a cropped Now Playing page, so a mini layout is
required; shrinking the frame is not enough.

Not tested: Safari, Firefox, any phone, HTTPS, the lock screen, the real
portfolio.

Found in the docs and bug trackers:

- WebKit does not pass a tap to a cross-origin frame, so on iPhone a play button
  drawn by the portfolio would probably fail. E2 avoids that.
- Browsers give a framed site separate storage for each embedding site. A
  library built in the portfolio is not the one at ARIA's own address. Safari
  may also clear it sooner.
- Document Picture-in-Picture exists in Chrome and Edge 116+ and Firefox 151+,
  not in Safari.

## Hosting

Compressed size of a first open: app 1.62 MB, core 0.43 MB, fonts 0.60 MB.
CanvasKit comes from Google's CDN.

| | Inside the portfolio (`/aria/` on Firebase) | Own origin (GitHub Pages) |
| --- | --- | --- |
| Free traffic | 10 GB a month, about 3,800 first opens, shared with the portfolio | 100 GB a month (soft limit) |
| Over the limit | Firebase **disables the portfolio** until the next month | Only ARIA is affected |
| Security | ARIA's code runs on the same origin as the portfolio's owner login | Separate |
| Deploy | 47 MB of build output copied into another repository | A workflow in this repository |
| Visitor's library | Shared with the portfolio's origin | Separate for the embed and the standalone page |
| Cache headers | Ours to set | Fixed by GitHub |

A YouTube complaint about the public player would also hit ARIA's host and not
the portfolio. That risk exists either way, and it is larger for a public page
than for a local build.

If ARIA later gets its own domain, only the allowed origins and the base path
change.

## Part 1: Install app

Shown only in a browser (`Features.current.showsInstallApp`, next to
`showsDownloads`), never in the mini layout.

| Place | What |
| --- | --- |
| Desktop top bar, right side | "Install app" button with the `download-simple` icon |
| Phone width, top of Home | One row, "Install ARIA · Downloads and equalizer", with a close button that is remembered |
| Settings, first row | "Install app", always there (web has no "About & updates" row) |

- A tap opens `https://github.com/WorkWithAfridi/ARIA/releases/latest` in a new
  tab, so the music goes on. The address comes from `updateRepository`.
- The web host (`installWebHost`) gets an `openUrl` method that accepts only
  `https:` links and uses `noopener`.
- The browser's own "Install" turns the page into an app window without
  downloads or the equalizer. Say "Install app" only for the GitHub one.
- Later: a sheet that picks the right file. GitHub's release API can be read
  from a page (CORS `*`, 60 requests an hour per address). Windows gets the
  setup file, macOS the DMG, Android the arm64 APK, iPhone the sideloading
  guide. An iPad reports itself as a Mac, and a Mac does not say whether it is
  Intel, so "All downloads" stays visible. Any failure falls back to the page.

## Part 2: mini player

```
Portfolio (React)
├─ Routes: /, /projects, /about, /aria …     change freely
└─ AriaFrame                                 mounted once, never moved
   └─ iframe → ARIA with ?embed=1
      ├─ full: the normal app, below the portfolio header, on /aria
      └─ mini: artwork, title, artist, previous, play/pause, next, open, close
```

What the visitor sees:

1. They open **ARIA** in the portfolio (`/aria`), and the full app loads.
2. They play a song and click Projects. ARIA shrinks to the mini player.
3. The mini player's artwork or title returns to `/aria`, at the same place.
4. Close pauses the music and removes the mini player.
5. If nothing was played, no mini player appears.

Sizes: 360×72 in the bottom-right corner; on phones the full width, above the
safe area. The page gets the same bottom padding, so the footer stays reachable.

### Messages

`?embed=1` inside another page's frame turns embed mode on; opened directly, the
same address is the normal app. Every message is flat, with `aria: 1` (the
protocol version) and a `type`. Both sides check `event.origin` and
`event.source`, and send to an exact origin.

| Direction | `type` | Fields |
| --- | --- | --- |
| ARIA → page | `ready` | `version` (the app's; empty if it could not be read) |
| ARIA → page | `state` | `hasTrack`, `playing`, `title`, `artist`; on change only |
| ARIA → page | `open`, `close` | From the mini player. `close` has already paused |
| ARIA → page | `error` | `code`: `catalog_unavailable` or `playback_unavailable`, once per failure |
| ARIA → page | `shortcut` | `key`: `search` (Ctrl/⌘+K), or `escape` when nothing is left to close |
| ARIA → page | `rail` | `shown`: the desktop icon rail is in view, with no full player, sheet or dialog over it. Its 48 px slot above Settings is left free for the page |
| page → ARIA | `mode` | `mode`: `mini` or `full` |
| page → ARIA | `appearance` | `theme`: `light` or `dark`; `reducedMotion` |
| page → ARIA | `pause` | Never starts music |

- The page sends `mode` and `appearance` after `ready`, and again on change.
- **Order matters:** send `mode: mini` before shrinking the frame, and
  `mode: full` once it has grown, so ARIA does not lay out on every frame.
- `playing` stays true while the next song loads or buffers.
- `appearance` wins over the saved theme and never changes it. `reducedMotion`
  adds to the system setting; it cannot switch that off.
- Allowed pages come from `--dart-define=ARIA_EMBED_ORIGINS=a,b`
  (`.github/workflows/pages.yml`). Other pages get no messages, and theirs are
  ignored. They can still show the app: GitHub Pages cannot forbid framing.
- If the page hides its address (`Referrer-Policy: no-referrer`), `ready` is
  tried on each allowed origin. The browser delivers only to the right one.

### In ARIA

| Piece | Where |
| --- | --- |
| Message parsing, `EmbedPort` | `lib/app/embed/embed_protocol.dart` |
| Browser side | `openEmbedPort` in `web_core_bridge_web.dart`; the stub answers null |
| State and reporting | `EmbedViewModel` |
| Layout, keys, mini player | `EmbedFrame`, `EmbedMiniPlayer` in `views/embed/embed_frame.dart` |
| No onboarding or What's new | `EmbedIntroStore`; nothing is marked as seen |
| Try it | `python tool/embed_host/serve.py`, then http://localhost:5173/ |

- The app stays alive behind the mini player at its last full size, with tickers,
  focus and semantics off. Explore stops its clip (`AppCovered`).
- Below 480 px the strip stacks close over open; above, they sit side by side
  with 44 px targets. Text scales up to 1.3×, like the rest of the chrome.
- The strip turns Flutter's semantics on, so screen readers get real buttons
  without the "Enable accessibility" step. The full app still has that step.
- Never compare a window with Dart's `==`: on another site's window it throws.
  Use `strictEquals`.

### In the portfolio (separate repository)

- `AriaFrame` sits beside `<Routes>` in `src/App.tsx`, outside `PublicLayout`.
  Its key and its place in the DOM never change.
- `/aria` route, navigation entry, command menu entry, sitemap and metadata.
- `allow="autoplay; fullscreen"`, a `title`, and a loading state.
- Its own `view-transition-name`, so page transitions do not fade it.
- Hidden and paused on `/admin`. Leaving it there is not useful.
- Lenis must not catch scrolling inside the frame. Dialogs and the command menu
  stay above it. Reduced motion skips the resize animation.
- If the frame is not `ready` in 15 seconds: "Open ARIA in a new tab".

A full page reload stops the music: browsers do not let it continue. ARIA
remembers the song, and it loads again when the visitor opens ARIA.

## Phases

| Phase | Work | Where | Done when |
| --- | --- | --- | --- |
| E0 ✓ | Install app: three places, `openUrl`, tests | ARIA | Opens the release page while a song plays; absent on every other platform |
| E1 ✓ | Embed mode, mini layout, messages, a test host page | ARIA | The checks above pass against the real mini layout, with 2× text, both themes and a screen reader |
| E2 (deployed) | Pages workflow: core, web build with `--base-href`, versioned addresses, deploy | ARIA | The hosted build plays a song over HTTPS |
| E3 | `AriaFrame`, `/aria`, navigation | Portfolio | A song plays through every public route and Back/Forward |
| E4 | iPhone Safari, Android Chrome, Firefox, desktop Safari; lock screen; a one-hour session | Both | Results in the log below |
| E5 | Optional: per-system download sheet; pop-out window drawn by the portfolio | Both | |

E0 and E1 do not depend on each other. **E4 on an iPhone is the largest
unknown**: try E2 on one before finishing E3.

## Risks

| Risk | Answer |
| --- | --- |
| iPhone pauses framed audio when locked, or cannot resume it (WebKit bug 206525 reports this) | Test in E4. If it fails, the mini player still works while the page is open, and "Open in a new tab" covers the rest |
| YouTube changes what it accepts from a browser | Affects all of web; same fix as in `docs/WEB.md` |
| The music core or the app uses too much memory on old phones | Loads only on request; close removes the frame |
| An old app file with a new core after a deploy | Solved: everything sits in `v/<hash>/` (`docs/WEB.md`) |
| Storage is blocked or cleared | The app must start without it; check in E4 |

## Needs the owner

- Done 2027-01-01: Settings → Pages → Source is "GitHub Actions".
- Done 2027-01-01: the public link is in the README.

## Sources

- [Firebase Hosting quotas](https://firebase.google.com/docs/hosting/usage-quotas-pricing)
- [GitHub Pages limits](https://docs.github.com/en/pages/getting-started-with-github-pages/github-pages-limits)
- [Document Picture-in-Picture](https://developer.chrome.com/docs/web-platform/document-picture-in-picture)
  and [`requestWindow()`](https://developer.mozilla.org/en-US/docs/Web/API/DocumentPictureInPicture/requestWindow)
- [WebKit on activation in cross-origin frames](https://lists.webkit.org/pipermail/webkit-help/2024-October/004212.html),
  [bug 282323](https://bugs.webkit.org/show_bug.cgi?id=282323),
  [bug 206525](https://bugs.webkit.org/show_bug.cgi?id=206525)

## Verification log

2027-01-01: the table under "What was tested".

2027-01-01, E0–E2 locally: the packed release build under `/ARIA/`, framed by
`tool/embed_host` from another site, headless Chrome on Windows, real songs.

- New profile: Home without onboarding, one tap plays. Also at 390×844.
- Music continues from `/aria` to another page and into the mini player.
  Previous, next, play, pause, open and close work. `close` and `pause` pause.
- Next song starts with the frame hidden. A reload restores the song, paused.
- Tab goes through the strip's buttons and back to the page.
- Ctrl+K arrives as `search`; Escape closes Settings first, then arrives.
- Site storage blocked: the app starts and plays, and forgets on reload.
- A page that is not allowed: no messages either way.
- A cached page naming a removed version: reloads itself once and runs.
- Install app opens the release page in a new tab while the song plays.
- Same results with Chrome's site isolation on (played, next song).
- First load 2.71 MB compressed, without CanvasKit from Google's CDN.
- Not checked: Safari, Firefox, real phones, lock screen, a
  real screen reader, long sessions.

2027-01-01, E2 live (`4a45b9a`): https://workwithafridi.github.io/ARIA/,
headless Chrome on Windows, real songs.

- Opened directly: onboarding, then a playlist song and the preloaded song play.
- Framed by `tool/embed_host`: one tap plays, the song continues into the mini
  player on another page, next works, `ready` and `state` arrive.
- No missing files and no page errors. First load 2.95 MB from github.io.
- `ready.version` is 1.8.1: the release bot raises the version after the push.
- Still not checked: Safari, Firefox, real phones, lock screen, a real screen
  reader, long sessions.
