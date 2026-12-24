# Discord presence: research and plan

Status: written 2026-12-24. **D0 (in part), D1 and most of D2 are
implemented** (see "Implemented"). The ARIA Discord application exists (id
`1585592814870470809`, built in as the default), and Discord on Windows 11
accepted its handshake and a Listening activity (2026-12-24). The flag is
`stable` on Windows, macOS and Linux since 2026-12-24; the setting stays opt-in.

## Implemented

- **Transport** (`lib/data/datasources/discord_ipc.dart`): pure Dart, in the
  app process.
  - `connectDiscord()` opens the first endpoint that answers.
  - Windows uses a named pipe opened as a file. Dart reads `\\.\pipe\…` as a
    network share, so the path is `\\?\pipe\discord-ipc-N`.
  - macOS and Linux use Unix sockets in `XDG_RUNTIME_DIR`, `TMPDIR`, `TMP`,
    `TEMP` and `/tmp`, plus the Flatpak and Snap folders.
  - `DiscordIpc` handles framing, the handshake, ping and pong, and
    `SET_ACTIVITY`. It runs one exchange at a time.
- **Presence** (`lib/app/session/discord_presence.dart`):
  - `DiscordPresence` waits a second so a burst of changes sends once. It
    allows at most 5 updates per 20 s, and the newest state wins.
  - It reconnects with backoff from 5 s to 60 s, and never connects just to
    clear.
  - `status` drives the Settings line: off, waiting or connected.
  - `activityFor` builds the activity in the table below.
- **Session hookup:** `DiscordSync` listens to playback (song, play state,
  seeks), the preferences and the library (hidden songs and artists).
  `MusicSession.live` creates it when `Feature.discordPresence` is on and an
  id is configured. Closing the session clears the profile on a best-effort
  basis.
- **Settings** (Desktop group):
  - *Show what I'm listening to on Discord*, off by default, with the status
    as its subtitle.
  - *Hide song titles on Discord*.
  - Both are saved as `discordPresence` and `discordHideTitles`.
- **Checked on Windows 11 against real Discord:** the app's transport opens
  `discord-ipc-0` and gets Discord's reply. Without a real id that reply is
  `Invalid Client ID`.
- Tests: `test/discord_presence_test.dart`, with a fake Discord that speaks
  the real frame format.

### Setup (done 2026-12-24; kept for a new application)

1. Go to https://discord.com/developers/applications → **New Application**
   and name it **ARIA**. That name is the "Listening to …" text.
2. Copy the **Application ID** from *General Information*.
3. Under **Rich Presence → Art Assets**, upload
   `docs/assets/discord/aria.png` with the key `aria` and
   `docs/assets/discord/paused.png` with the key `paused` (1024×1024,
   drawn by `tool/brand_icons.py`).
4. Put the id in as `defaultValue` of `DiscordPresence.configuredClientId`
   (done), or override it with `--dart-define=ARIA_DISCORD_CLIENT_ID=<id>`.
   It is public, not a secret.
5. Run any build (the flag is `stable`), turn the setting on and play a
   song. Then check the profile from a second account or the phone app.
   Discord hides buttons from your own view.

Still open:
- confirm in Discord's UI that `type: 2` and `status_display_type` render as
  planned;
- macOS and Linux sockets against real Discord;
- D3 and D4.

The goal is that when you play a song in ARIA, your Discord profile shows
**Listening to ARIA** with the song, the artist, the artwork and a
progress bar. This is what Spotify does.

## 1. How Spotify does it, and what we can do

Spotify is a first-party Discord *Connection*: Discord's servers read your
Spotify playback through Spotify's API. Discord does not offer that to other
apps. Other apps use **Rich Presence**, and how it works depends on the
platform.

| Platform | How | Verdict |
| --- | --- | --- |
| Windows | Local IPC to the Discord desktop app over the named pipe `\\.\pipe\discord-ipc-0` … `-9` | **Do it** |
| macOS | Unix socket `$TMPDIR/discord-ipc-0` … `-9` (ARIA is not sandboxed, see MACOS.md) | **Do it** |
| Linux | Unix socket in `$XDG_RUNTIME_DIR` (also `app/com.discordapp.Discord/` for Flatpak and `snap.discord/` for Snap) | **Do it** |
| Android, iOS | No local IPC. Discord's **Social SDK** can set presence after the listener links their account with OAuth, but it is built for games. | **Research spike (D4)** |
| Android (unofficial) | Log in to the Discord gateway with the user's token (what "Kizzy"-style apps do) | **No.** It breaks Discord's terms (self-botting), can get the account banned, and means storing a token. |
| Web | A browser can't reach the local IPC | Not possible |

The desktop apps only need the Discord desktop client running on the same
machine. The listener doesn't log in or link anything in ARIA.

## 2. The protocol (desktop)

Each frame is `opcode: u32 LE`, then `length: u32 LE`, then UTF-8 JSON.

1. Connect to the first pipe or socket from 0 to 9 that answers.
2. Send the handshake: op `0`, `{"v": 1, "client_id": "<ARIA app id>"}`.
   Discord answers with a `READY` dispatch.
3. Send `SET_ACTIVITY`: op `1`, as below.

   ```json
   {"cmd": "SET_ACTIVITY", "nonce": "<uuid>", "args": {"pid": <our pid>, "activity": {
     "type": 2,
     "status_display_type": 1,
     "details": "<title>",
     "state": "<artist>",
     "timestamps": {"start": <ms>, "end": <ms>},
     "assets": {"large_image": "<https artwork url>", "large_text": "<album>",
                "small_image": "aria", "small_text": "ARIA"},
     "buttons": [{"label": "Open in YouTube Music", "url": "https://music.youtube.com/watch?v=<id>"}]
   }}}
   ```

   - `type: 2` makes it *Listening to* instead of *Playing*.
   - `status_display_type: 1` makes the member list read *Listening to
     \<artist\>* instead of *Listening to ARIA*.
   - `start` and `end` draw the Spotify-style progress bar.
   - The artwork can be a plain https URL. Discord proxies it.
   - Buttons (at most 2) show only to other people, never to yourself.
4. To clear the presence, send `SET_ACTIVITY` with `"activity": null`.
   Closing the connection clears it too.
5. Op `3`/`4` are ping and pong. Answer pings. Op `2` (close) or a read
   error means reconnect.

Rules from Discord:
- About 5 activity updates per 20 seconds.
- Text fields must be 2–128 characters, so pad one-character titles and trim
  long ones.
- A button URL must be http(s).

### One-time setup (owner)

- Create an application named **ARIA** in the Discord Developer Portal.
  Its name is what shows in *Listening to ARIA*.
- Upload the app icon as the art asset `aria`.
- Put the **client ID** in the code. It is public, not a secret.
- Only the account owner can do this, so it blocks D1.

## 3. Design in this codebase

```
MusicSession.playback ──► DiscordPresence (lib/app/session/discord_presence.dart)
                              │  change detection: song, playing, seek (as WindowsIntegration)
                              │  debounce 1 s, rate limit 5 / 20 s, builds the activity
                              ▼
                          DiscordIpc (lib/data/datasources/discord_ipc.dart)
                              │  framing, handshake, reconnect with backoff
                              ▼
                          DiscordTransport: UnixSocketTransport (macOS, Linux)
                                            NamedPipeTransport (Windows)
```

### Transport

- **Pure Dart, in the app process. Not in the sidecar or the runners.**
- macOS and Linux use `Socket.connect(InternetAddress(path, type: unix), 0)`,
  which `dart:io` supports.
- Windows can open the pipe as a file (`File(r'\\.\pipe\discord-ipc-0').open
  (mode: FileMode.append)`). Reads run on the IO pool, so they don't block the
  UI. D0 has to confirm this on a real Windows install.
- If the Dart pipe proves flaky, the fallback is a small `discord` method on
  the `aria/desktop` host channel in the C++ runner. The JVM sidecar is
  also possible but not preferred: presence should not depend on the catalog
  process staying up.
- Why not a pub package: the Dart Discord RPC packages either wrap the old,
  deprecated `discord-rpc` C library or are unmaintained. The protocol is
  about 150 lines.

### What we show

| Playback state | Presence |
| --- | --- |
| Playing a song | Listening: title, artist, artwork, album tooltip, progress bar, *Open in YouTube Music* button (only for songs with a `videoId`) |
| Paused | No timestamps, small image `paused` with text "Paused". After 5 minutes paused, clear it. |
| Stopped, empty queue, app closed | Cleared |
| Explore preview clips | Not shown. They're 30-second samples, not listening. |
| Local or downloaded file without artwork | The ARIA icon as the large image |
| Hidden song or artist | Never shown |

- Updates happen only on song change, play/pause and seek. Seek is detected
  the way `WindowsIntegration._onPlayback` does it.
- Nothing runs on position ticks (AGENTS.md).
- Discord moves the progress bar itself from `start` and `end`.

### Settings and privacy

- Settings → Playback (desktop only): **Show what I'm listening to on
  Discord**, plus a line of status text: *Connected*, *Discord isn't running*
  or *Off*.
- **Off by default.** Presence publishes your listening to everyone who can
  see your profile, so the listener opts in.
- Optional: a *Hide song titles* toggle that shows only *Listening to
  ARIA*.
- The flag is persisted in `PreferencesViewModel` as a new snapshot field
  that defaults to false, so old snapshots stay valid.

### Platform flag

- Add `Feature.discordPresence` to `lib/core/platform/features.dart`.
  - `preview` on Windows, macOS and Linux first, then `stable` after D2.
  - Off on Android, iOS and web.
- Add it to `test/platform_features_test.dart` and `docs/PLATFORM_FEATURES.md`.
- No other file checks the platform.

## 4. Phases

### D0. Spike (small; the Windows transport is checked)

- The owner creates the Discord application and gives us the client ID.
- In a scratch Dart script, run handshake → `SET_ACTIVITY` → clear against
  real Discord on Windows (named pipe) and on macOS (socket).
- Check that `type: 2` and `status_display_type` render as *Listening to*,
  and that an i.ytimg.com or lh3.googleusercontent.com artwork URL shows up.
- Record the results here.

### D1. Presence on desktop (medium; done)

- Build `DiscordTransport`, both transports and `DiscordIpc`.
  - `DiscordIpc` handles framing, handshake and ping.
  - It reconnects with backoff from 5 s to 60 s, trying pipes 0–9, so it
    picks Discord up when it starts later.
- Build `DiscordPresence`, which listens to the session.
  - It does change detection, debounce and the rate limit, and builds the
    activity from the table above.
  - It is created and closed by `MusicSession` behind the flag and the
    setting.
- Add the setting and its status line, following docs/design.
- Clear the presence on `MusicSession.close()` and when the window closes.
  (A tray-hidden window keeps the presence while music plays.)
- Tests use a fake transport, with no Discord:
  - frame encoding and decoding;
  - the handshake and then the activity;
  - pause and clear;
  - no update on position ticks;
  - the rate limit holds back bursts and sends the last state;
  - reconnect after a dropped connection;
  - previews and hidden songs never published;
  - the setting off sends nothing and closes the connection.

### D2. Polish (small)

- Paused state and the 5-minute clear.
- The YouTube Music button.
- The *Hide song titles* option.
- Linux Flatpak and Snap socket paths.
- Field length rules.
- Docs: STREAMING or WINDOWS/MACOS notes, SCREEN_INVENTORY for the setting,
  CLAUDE.md link.
- Then move the flag to `stable`.

### D3. Optional extras

- A **Join** / *Listen along* button that opens a `aria://` link for
  someone who has ARIA. This needs deep links registered on desktop, so
  it is low priority.

### D4. Mobile research (spike, may end in "no")

- Check whether Discord's Social SDK can show a non-game app as *Listening*
  on Android and iOS.
- Find out what the account-linking OAuth flow costs the listener, whether
  presence survives with the app in the background, and the SDK size.
- If it fits, it becomes `Feature.discordPresence` on mobile with a
  *Connect Discord* button. If not, mobile stays without presence, and the
  doc says why.
- No token-based gateway hacks.

## 5. Risks

- **Discord not installed or not running.** Presence silently waits and
  retries, and the setting shows *Discord isn't running*.
- **Discord changes the RPC.** The protocol has been stable for years, and
  the code sits in one small transport and protocol file.
- **Artwork URLs expire or get blocked.** Fall back to the ARIA icon.
- **Browser Discord (web client).** It has no IPC, so nothing shows. This is
  expected; say so in the setting's help text.
