# In-app updates: research and plan

Goal: when a new GitHub Release is published, an installed ARIA notices
it, shows "Update available", and on **Update** downloads the right package
for this device and opens the system's install prompt. The user never has to
open GitHub, find the file or run it by hand.

## Status (as built)

U0–U3 and the signed manifest from U4 are built. Where the build differs from
the plan below, this section wins.

- **Decisions.** ARIA is open source on GitHub and not on Google Play, so
  there is **no Play build and no manifest overlay** (§3.5 "Google Play" does not
  apply). There is no Windows code-signing certificate, so the **signed
  manifest was pulled forward** into this work. The Windows setup shows Inno's
  `/SILENT` progress window. Android updates follow "Wi-Fi downloads only".
- **Release workflow** (`release.yml`, `scripts/update_manifest.sh`): the
  `publish` job writes `update.json` and, when the `UPDATE_SIGNING_KEY` secret
  exists, `update.json.sig` (Ed25519 over the exact bytes of `update.json`,
  base64). The release is created as a **draft** with every asset, a step checks
  that `update.json` is attached, and only then is the draft made public, so
  `releases/latest` never points at a release without a manifest. Needs `jq` and
  `openssl` (both on `ubuntu-latest`).
- **Features.** `Feature.packageUpdates` (Android) and `Feature.installerUpdates`
  (Windows) are `stable`. Their UI exists only when one is on. Demo mode and
  Linux, macOS, iOS and the web have no `MusicSession.updates`.
- **Code.**
  - `lib/data/datasources/release_feed.dart`: `AppVersion`, `ReleaseInfo`,
    `pickAndroidAsset`, `ReleaseFeed`, signature check. `--dart-define`s:
    `ARIA_UPDATE_URL` (point at a test manifest), `ARIA_UPDATE_REPO`,
    `ARIA_UPDATE_KEY` (a fork's own public key).
  - `lib/data/datasources/update_platform.dart`: `UpdateInstaller`,
    `AndroidUpdateInstaller` (channel `aria/updates`) and
    `WindowsUpdateInstaller`.
  - `lib/presentation/viewmodels/update_view_model.dart`: `UpdateViewModel`.
    `MusicSession.updates` is null where updates do not exist.
  - `lib/presentation/views/settings/update_view.dart`: Home `UpdateNotice`,
    `UpdateSheet`, and Settings → **About & updates** (`UpdatesPage`).
  - `AriaUpdater.kt`: download with resume, SHA-256, signer and version
    checks on the APK, `PackageInstaller` session. `REQUEST_INSTALL_PACKAGES` is
    in the manifest.
  - `installer/aria.iss`: a second `[Run]` entry gated by
    `/RELAUNCH=1`, so a silent update starts the app again.
- **What changed from the plan.**
  - The startup check runs **12 s** after launch (the plan said a random delay of
    up to 30 min, which made the notice appear far too late). It runs at most
    once in 24 h.
  - Android reports `releaseSigned` by comparing the installed certificate with
    the pinned release certificate (`RELEASE_CERT_SHA256` in `AriaUpdater.kt`),
    so debug builds and forks are `unsupported` and open the release page. The
    manifest has no `signer` field.
  - Android does not require the manifest signature (the package manager checks
    the APK's certificate). Windows does: without a valid `update.json.sig` the
    Update button opens the release page instead.
  - The portable ZIP is saved to Downloads and shown in Explorer; the running
    copy is left alone.
  - No "What's new after updating" sheet yet; the update sheet shows the notes
    before installing.
- **Not verified.** The code was unit and widget tested (`test/update_test.dart`),
  analyzed, and the Android Kotlin compiles. Nothing was run against a real
  release: the CI manifest step, the draft-to-public flip, the Android install
  prompt on a device and the Inno silent update on Windows still need the manual
  checks in "Before the first release" below.

### Before the first release

1. Add the **`UPDATE_SIGNING_KEY`** repository secret: the full PEM from
   `~/Desktop/aria-signing/update-signing.pem` (generated with
   `openssl genpkey -algorithm ed25519`). Back it up with the keystore. The public
   half is `updatePublicKey` in `release_feed.dart`. Losing the private key means
   a new public key must ship in an app update the old key can still sign.
2. The first release with the updater must be installed **by hand** on every
   device; older apps have no updater. Say so in its release notes.
3. After it, publish a second release and check on a device (arm64 and the
   universal APK) and on Windows (installer and portable) that:
   Home shows the notice, **Update** downloads, the system install window
   opens, data, downloads and widgets survive, and the app starts again.
4. A staging run without a release: serve a hand-written `update.json` and run
   with `--dart-define=ARIA_UPDATE_URL=http://...` (HTTPS is required for
   the package URLs inside it).

Phases U0–U5 are at the end.

## 1. What "OTA" can mean here

| Approach | What it updates | Fits ARIA? |
| --- | --- | --- |
| **Full-package self-update** (this plan) | The whole app: Dart, Kotlin, Media3, SABR, the Windows sidecar, libmpv, the installer | **Yes.** Most releases touch native code, so only a full package is safe. |
| Code push (Shorebird) | Dart code only, patched at launch | Later, at most. It cannot patch Kotlin, the JVM sidecar, `windows/runner` or assets that native code reads. It adds a paid service and its own build pipeline. See U5. |
| Store updates (Play in-app updates, Microsoft Store) | Whole app, through the store | Only for store builds. ARIA ships from GitHub Releases. |

**Bootstrap:** users on v1.2.0 and older have no updater. They must install
the first release that contains U1 by hand, once. Say so in that release's notes.

## 2. What exists today

- `.github/workflows/release.yml` publishes one GitHub Release per user-facing push to `main` with:
  - `aria-vX.Y.Z-{universal,arm64-v8a,armeabi-v7a,x86_64}.apk` and `aria-vX.Y.Z.aab`
  - `aria-vX.Y.Z-tv.apk` and `aria-vX.Y.Z-tv.aab`, the TV build (docs/TV.md D2)
  - `ARIA-X.Y.Z-windows-x64-setup.exe` (Inno Setup) and `ARIA-X.Y.Z-windows-x64.zip` (portable)
  - `SHA256SUMS.txt`
  - Tags with a suffix (`v2.0.0-beta.1`) are pre-releases.
- APKs are signed in CI with the same release key as local builds (docs/RELEASE.md). So
  Android accepts a downloaded APK as an update of the installed app.
- **Pitfall: version codes differ per APK.** `--split-per-abi` adds
  `1000 × abi` to `versionCode` (armeabi-v7a = 1, arm64-v8a = 2, x86_64 = 4). The universal
  APK keeps the plain build number. So someone on `arm64-v8a` build 3 has
  `versionCode 2003`. The universal APK of build 4 has `versionCode 4`, and Android rejects it as
  a downgrade. **The updater must stay on the variant that is installed.**
- Windows installer: `AppId` is fixed, per-user by default (`PrivilegesRequired=lowest`),
  `AppMutex=Local\com.workwithafridi.aria`, `CloseApplications=yes`,
  `RestartApplications=no`. Its `[Run]` entry is `skipifsilent`, so a silent update would not
  start the app again yet.
- The app cannot read its own version at runtime. Nothing in `lib/` knows it,
  and there is no `package_info_plus`.
- The manifest has no `REQUEST_INSTALL_PACKAGES` and no `FileProvider`.
- Patterns to reuse:
  - The one-time Surface notice on Home (`exploreHint`)
  - The What's new sheet (`IntroViewModel.whatsNewVersion`)
  - Feature flags (`lib/core/platform/features.dart`)
  - The `aria/*` method channels
  - Dart file I/O through the `io.` prefix (desktop downloads)

## 3. Design

### 3.1 Source of truth: an `update.json` release asset

CI writes a small manifest and attaches it to every release. Clients fetch:

```
https://github.com/WorkWithAfridi/ARIA/releases/latest/download/update.json
```

- `releases/latest/download/<name>` is a stable redirect to the newest
  **non-draft, non-prerelease** release. It goes through GitHub's CDN and has no API rate limit.
  The REST API (`/repos/.../releases/latest`) allows only 60 unauthenticated requests per hour
  per IP, and shared networks (NAT, campus) can hit that.
- A manifest separates the client from how assets are named, and carries the checksums and the
  rules (minimum version, rollout).
- The REST API stays as the fallback, and is used for the opt-in beta channel (U4).

```json
{
  "schema": 1,
  "version": "1.3.0",
  "build": 4,
  "tag": "v1.3.0",
  "publishedAt": "2026-12-22T10:00:00Z",
  "notesUrl": "https://github.com/WorkWithAfridi/ARIA/releases/tag/v1.3.0",
  "notes": "### Features\n- …",          // RELEASE_NOTES.md without the Install section, capped at ~4 KB
  "minSupported": null,                   // U4: versions below this see a blocking prompt
  "rollout": 100,                         // U4: percent of installs offered this release
  "android": {
    "variants": {
      "universal":   { "url": "…universal.apk",   "sha256": "…", "size": 0, "versionCode": 4 },
      "arm64-v8a":   { "url": "…arm64-v8a.apk",   "sha256": "…", "size": 0, "versionCode": 2004 },
      "armeabi-v7a": { "url": "…armeabi-v7a.apk", "sha256": "…", "size": 0, "versionCode": 1004 },
      "x86_64":      { "url": "…x86_64.apk",      "sha256": "…", "size": 0, "versionCode": 4004 },
      "tv":          { "url": "…tv.apk",          "sha256": "…", "size": 0, "versionCode": 4 }
    },
    "signer": "88bbf5887250938ccbbd63e3b8b2f38e9707efb7c0589ec3c5cfd143624679b4"
  },
  "windows": {
    "installer": { "url": "…windows-x64-setup.exe", "sha256": "…", "size": 0 },
    "portable":  { "url": "…windows-x64.zip",       "sha256": "…", "size": 0 }
  }
}
```

Parsing treats every field as optional. An unknown `schema` or a missing
platform block means "no update info", never a crash. The same rule applies
to provider data.

An optional `providers` block is the stream provider kill switch
(`docs/PROVIDERS.md` §4.5): `{"disabled": ["newpipe"], "order": ["innertubex", "explode"]}`.
Every launch reads it, whether or not the release is newer, and only a **signed**
manifest is obeyed. The listener's own order still wins over `order`. CI fills it
from the `UPDATE_PROVIDERS` repository variable; to pull a provider between releases,
edit and re-sign the latest release's `update.json`.

### 3.2 Release workflow changes (U0)

In the `publish` job, after `SHA256SUMS.txt`:

1. A small script (`tool/update_manifest.py` or inline `jq`) builds `update.json` from the
   checksums, file sizes, `version` and `build`. It works out the split `versionCode`s with the same
   `1000 × abi` rule. It also embeds the notes.
2. Publish in two steps, so `releases/latest` never points at a release that has
   no manifest yet:
   - Create the release as a **draft** with every asset, `update.json` included.
   - Then flip `draft: false`. `softprops/action-gh-release` supports `draft: true`; a follow-up
     `gh release edit "$TAG" --draft=false` publishes it.
3. Add `update.json` to the expected-asset checks so a missing manifest fails the run.

The workflow needs no other changes. Signing stays as it is.

### 3.3 App side: one ViewModel, two installers

```
UpdateViewModel (Cubit, owned by MusicSession)
  ├─ ReleaseFeed               lib/data/datasources/release_feed.dart: fetch and parse update.json
  ├─ AppInfo                   current version, build, versionCode, ABI, install kind
  └─ UpdateInstaller (contract)
       ├─ AndroidUpdateInstaller   channel `aria/updates` ↔ AriaUpdater.kt
       └─ WindowsUpdateInstaller   Dart http download + io.Process.start(setup, detached)
```

States: `idle → checking → available(release) → downloading(progress) →
readyToInstall → installing`. Also `upToDate`, `failed(reason)`, and
`unsupported(why)` (Play build, portable copy, debug signature, demo mode).

- **Feature flag:** `Feature.selfUpdate`, starting at `preview` on Android and Windows only. Every
  other platform stays `off` and the UI is never built there. Update `_shipped` in
  `test/platform_features_test.dart` when it goes `stable`.
- **Current version:** use `package_info_plus` (Android: `versionName`/`versionCode`; Windows: the
  version resource from `FLUTTER_VERSION`). The alternative is an `appInfo` method on the existing
  channels. Either way, the code that compares versions takes plain values so it can be tested
  without plugins.
- **Comparing versions:** compare semver, where a pre-release ranks below its release. On Android,
  `versionCode` breaks a tie. Never offer a version that is equal or older.
- **When it checks:**
  - At startup, once the session is idle (not during the first-frame or Home seeding work), and
    only if the last check was more than 24 h ago.
  - A random 0–30 min delay spreads the load.
  - "Check for updates" in Settings checks right away.
  - It never checks in demo mode (`ARIA_DEMO`) or in offline mode, and it never runs from
    playback progress events (AGENTS.md).
- **Snapshot fields:** `updates.autoCheck` (default true), `updates.lastCheckAt`,
  `updates.skippedVersion`, `updates.rolloutBucket` (0–99, random once). New fields are
  optional, so older snapshots still load.
- **Cancellation:** a download can be cancelled. It resumes with an HTTP `Range` request when the
  partial file is still there. Downloads go to a private cache folder, and both sides delete old
  update files after a successful update or a version change.

### 3.4 UI (follow docs/design/DESIGN_SYSTEM.md)

- **Home notice.** The same Surface notice as `exploreHint`: "ARIA 1.3.0 is available ·
  Update · Later".
  - "Later" hides it until the next version.
  - "Skip this version" is in the sheet.
  - It shows at most once per launch, and never during onboarding.
- **Update sheet** (a dialog with `desktopMenus`):
  - Version, size, the notes rendered as a short list, and a "Full release notes" link.
  - Primary button **Update**.
  - While downloading, a progress bar and Cancel.
  - Then **Install**. This is automatic once the download finishes if the user already pressed
    Update.
- **Settings → About & updates** (new row in the last section):
  - Current version, "Check for updates", and the "Check automatically" switch.
  - The last checked time and status text.
  - When the build is `unsupported`, a line says why: "Updates come from Google Play" or
    "Portable copy: download the new ZIP".
- **After the update:** the existing What's new mechanism can show the installed release's notes
  once. Store `updates.lastNotesShown`.
- **Windows extras:** an "Update available" item in the tray menu. On a wide layout, the notice
  sits in the top bar.
- **Playback:** installing ends the process. The sheet says "Playback will stop while ARIA
  updates." If music is playing, Install asks to confirm.

### 3.5 Android: download and install

`AriaUpdater.kt` (channel `aria/updates`):

1. **Can this build update?**
   - The running signer is the release cert. Compare `signingInfo` SHA-256 with `android.signer`,
     so debug builds never try.
   - It is not a Play build. Use the build flag below, and also check
     `getInstallSourceInfo().installingPackageName != "com.android.vending"` as a safety net.
2. **Pick the variant.**
   - `versionCode >= 1000`: use the split APK for `versionCode / 1000`. Map 1 → armeabi-v7a,
     2 → arm64-v8a, 4 → x86_64.
   - Otherwise, use `universal`.
   - The TV APK (`ARIA_BUILD=tv`) uses `tv` only, so it never updates itself into the
     universal APK (docs/TV.md T6). `packageUpdates` stays off on TV until the install flow
     passes on a TV, so today the TV build only reads the manifest.
   - Check that the chosen `versionCode` is greater than the installed one.
3. **Download** with `HttpURLConnection` into `cacheDir/updates/`, resumable, reporting progress
   over the event channel. Follow the existing "Wi-Fi downloads only" setting, and allow a
   one-time "Use mobile data" override in the sheet. Check the size and SHA-256. Remove the file
   on a mismatch.
4. **Permission.**
   - If `packageManager.canRequestPackageInstalls()` is false, explain why first. Then open
     `Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES` with `package:` URI and continue in `onResume`.
     This is the one-time "Install unknown apps" switch for ARIA.
   - The manifest needs `REQUEST_INSTALL_PACKAGES`.
5. **Install with `PackageInstaller` sessions**, not `ACTION_VIEW` + `FileProvider`.
   - Write the APK into a session. Commit it with a `PendingIntent` to a receiver.
   - Handle `STATUS_PENDING_USER_ACTION` by starting the confirm intent. This is the system
     "Do you want to update this app?" prompt.
   - Report `STATUS_SUCCESS` and the failure codes back to Dart.
   - On API 31+, `setRequireUserAction(USER_ACTION_NOT_REQUIRED)` can skip the prompt only when
     ARIA is the installer of record. Right after a browser install it is not, so the prompt
     still shows, which matches this feature.
   - On API 34+, `setRequestUpdateOwnership(true)` makes later updates smoother.
6. After `STATUS_SUCCESS` the process is replaced. When the app next starts, it sees the new
   version, clears the cache and shows the notes.

**Google Play.** Play policy forbids a Play-distributed app from updating itself any other way
than through Play. It also restricts `REQUEST_INSTALL_PACKAGES`. The AAB is built for Play, so
Play builds must not include the updater:

- Build the AAB with `--dart-define=ARIA_DISTRIBUTION=play` and
  `-Paria.distribution=play`.
- Gradle then merges a manifest overlay that removes the permission
  (`tools:node="remove"`). Keep the overlay in a separate source set that Gradle adds only for
  Play builds, so there is no product flavor and the APK paths do not change.
- In Dart, `selfUpdate` reads as `unsupported(play)` for these builds.
- Later, Play builds can use Play's in-app updates API instead (separate, optional).

**Obtainium / F-Droid-style updaters** keep working: the asset names do not change.

### 3.6 Windows: download and install

- **Install kind:**
  - **Installed** when `unins000.exe` is next to `aria.exe` (Inno puts it in `{app}`).
  - **Portable** otherwise. A portable copy shows "Download" instead, which saves the ZIP to
    Downloads and shows it in Explorer. It cannot replace its own running files, and a helper
    process for that is not worth it.
- **Download** `setup.exe` with `package:http` streaming to `%LOCALAPPDATA%\ARIA\updates\`,
  using the `io.` prefix (platform guard rule), then check the SHA-256.
- **Install:**
  - Run `io.Process.start(setup, ['/SILENT', '/SP-', '/SUPPRESSMSGBOXES', '/NORESTART', '/CLOSEAPPLICATIONS', '/RELAUNCH=1'], mode: detached)`.
  - Then **really quit**: stop playback, flush the snapshot, close the sidecar, and exit
    without minimising to the tray.
  - `/SILENT` shows only a progress window, which is the "installation window" the user expects.
    Use `/VERYSILENT` if no window is wanted.
- **Installer changes (`installer/aria.iss`):**
  - Add a `[Run]` entry that starts the app after a silent update. The existing entry is
    `skipifsilent`:
    ```
    Filename: "{app}\aria.exe"; Flags: nowait; Check: ShouldRelaunch
    ```
    with `ShouldRelaunch` reading `ExpandConstant('{param:RELAUNCH|0}') = '1'`.
  - The mutex and `CloseApplications` already handle a copy that is still running.
  - Inno remembers whether the app was installed per-user or for all users. An all-users install
    asks for UAC permission, which is expected.
- **SmartScreen and Mark-of-the-Web.** A file saved by the app's own HTTP client has no
  `Zone.Identifier`, so SmartScreen does not show the "unknown publisher" warning that a browser
  download gets. The SHA-256 from `update.json` is then the only integrity check, so U4 adds a
  signed manifest. Authenticode signing (`ARIA_SIGN_PFX`, already supported by
  `tool/build_windows.ps1`) stays the recommended long-term fix.
- **Integration test:** extend the release checklist (docs/RELEASE.md) with "install N-1, start
  it, point it at a local `update.json` with `--dart-define=ARIA_UPDATE_URL=…`, update,
  confirm that N starts".

### 3.7 Other platforms

macOS publishes a DMG and a ZIP per release, and `update.json` lists them under
`macos: {dmg, zip}` (url, sha256, size), but the app has no macOS updater yet and keeps
`selfUpdate` off; older apps ignore the extra key. A macOS updater would use Sparkle or read
that entry. iOS, Linux and web publish no release assets. If Linux ships later, AppImage with
zsync, or a Flatpak, brings its own update path.

### 3.8 Security summary

| Threat | Android | Windows |
| --- | --- | --- |
| Corrupted or partial download | size + SHA-256 | size + SHA-256 |
| Swapped asset on a compromised release | OS rejects a different signing cert | **Signed manifest (U4)** and Authenticode |
| Downgrade | versionCode check + OS | semver check |
| MITM | HTTPS only, no cleartext | HTTPS only |

Signed manifest (U4):
- CI signs `update.json` with an Ed25519 key (a GitHub secret, kept outside the repo like the
  keystore) and publishes `update.json.sig`.
- The app embeds the public key and rejects a manifest whose signature does not verify.
- This protects against tampered assets, not against a stolen GitHub account that also has the
  secret. Keep the key's backup with the keystore backup.

## 4. Alternatives considered

- **`ota_update` package:** it uses Android `ACTION_VIEW` and gives fewer status callbacks and less
  control over variants and permissions. It saves little code next to a ~200-line Kotlin class.
- **`auto_updater` (Sparkle/WinSparkle):** a proven Windows flow, but its own UI (not ours), its own
  appcast format and its own key management. Android is not covered, so we would maintain two
  systems.
- **GitHub REST API only:** simpler, but rate-limited per IP and tied to asset names.
- **Microsoft Store / winget:** good for discovery later. winget can be fed from the same release
  through `wingetcreate` in CI. It does not replace the in-app prompt.

## 5. Phases

### U0. Release manifest (CI only, small)
- Generate `update.json` in `release.yml`, publish the release as a draft first, then make it public, and fail the run if the manifest is missing.
- Add `ARIA_UPDATE_URL` (dart-define) so tests and staging can point at a local manifest.
- Done when the next release has a valid `update.json` at `releases/latest/download/update.json`.

### U1. Check and notify (Android + Windows, `preview`)
- `Feature.selfUpdate`, `AppInfo`, `ReleaseFeed`, version comparison, `UpdateViewModel`, snapshot fields.
- Home notice, update sheet with notes, Settings → About & updates.
- **Update** opens the release page in the browser for now. This alone removes the step of
  finding the release.
- Tests:
  - Manifest parsing with missing or unknown fields
  - Version comparison (pre-releases, build ties)
  - Variant choice from `versionCode`
  - Check cadence and skip
  - Snapshot compatibility
  - Demo mode never checks
  - Widget test for the notice
- **Ship this to stable before U2/U3.** It is the bootstrap release, so users install it by hand once.

### U2. Android download and install
- `AriaUpdater.kt`, channel `aria/updates`, `REQUEST_INSTALL_PACKAGES`, the unknown-sources flow, `PackageInstaller` session, signer and install-source checks.
- Play build overlay (`ARIA_DISTRIBUTION=play`) and its check in CI: run `aapt dump permissions` on the AAB's APK and assert the permission is absent.
- Device check: install the previous release's `arm64-v8a` APK, update through the app, and confirm that data, downloads and widgets survive. Repeat for `universal`.

### U3. Windows download and install
- Install kind detection, download, silent installer with `/RELAUNCH=1`, really quitting (tray), tray menu item, and the portable fallback.
- `aria.iss` `[Run]` relaunch entry.
- Scratch-folder silent install test from N-1 to N (§3.6).

### U4. Hardening
- Ed25519-signed manifest.
- `minSupported`: a blocking prompt for broken versions.
- `rollout` percentage using `updates.rolloutBucket`.
- Opt-in "Beta updates": reads pre-releases through the REST API.
- Authenticode signing in CI when a certificate is available.

### U5. Optional: code push
- Evaluate Shorebird for Dart-only hotfixes on Android only after U2 is stable. It does not
  replace U2/U3, because most fixes touch native code.

Order: U0 → U1 (ship, bootstrap) → U2 and U3 in parallel → U4.

## 6. Decisions

1. **Google Play: no.** ARIA is distributed from GitHub only, so there is no Play overlay.
   If it ever ships on Play, that build must drop `REQUEST_INSTALL_PACKAGES` and the updater (§3.5).
2. **Windows code signing: no certificate.** The signed manifest moved into U3.
3. **Installer window: `/SILENT`** (Inno's progress window).
4. **Mobile data: Android follows "Wi-Fi downloads only"**, with a one-time "Use mobile data" button.
