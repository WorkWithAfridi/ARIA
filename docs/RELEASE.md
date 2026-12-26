# Release and signing

Application ID / bundle ID everywhere: `com.workwithafridi.aria`
(Android `applicationId` and `namespace`, iOS, macOS, Linux). Kotlin sources live
under `android/app/src/main/kotlin/com/workwithafridi/aria/`.

## Android signing

- Signing files live **outside the repo**, in `~/Desktop/aria-signing/` (override
  with the `ARIA_SIGNING_DIR` environment variable):
  - `aria-release.jks`: PKCS12, RSA 4096, alias `aria`, valid ~100 years (created 2026-12-24 for ARIA;
    Stillwave's key is not used).
  - `key.properties`: passwords and `storeFile` (relative to that folder).
  - `README.txt`.
- `android/app/build.gradle.kts` reads them from there. `android/key.properties.example` shows the format.
- Certificate SHA-256: `9f900ffd6d97f11c22d674d62c9ac9cec22f6e5240642636e90a4dc45bdd374c`
  (SHA-1: `keytool -list -v -keystore ~/Desktop/aria-signing/aria-release.jks`).
- **Never commit these files** (the project may become open source). Back the folder
  up (password manager or encrypted drive). Losing the key means installed apps
  can't be updated.
- Without the folder, release builds fall back to debug signing so contributors can still build.
- `android/key.properties` and `android/signing/` stay git-ignored as a safety net.

## CI and releases (GitHub Actions)

- **CI** (`.github/workflows/ci.yml`) runs on every push to `main` or `develop`
  and every PR:
  `flutter analyze` (blocking), a format report and `flutter test` (reported, not
  blocking yet because the suite has known failures). Its `tv` job builds the
  TV APK (debug-signed), checks that it is TV-only with `aapt2 dump badging`,
  keeps it for 14 days as the `aria-tv-apk` artifact and lists it in the run
  summary (docs/TV.md).
- **Platform checks** run on the same triggers and never sign or publish:
  `windows.yml` builds the Windows app, `macos.yml` builds the packaged macOS
  app and DMG on an Apple Silicon runner (pull requests and manual runs only;
  on pushes to `main` it runs just the Dart and sidecar checks). Both run the platform and desktop test
  suites (which must stay green) and the sidecar's Gradle tests, and keep the
  build as a 7-day artifact. `ios.yml` runs the platform and Explore tests and
  builds the Kotlin/Native core and the unsigned IPA (`tool/build_ios.sh`) on
  `macos-15`, also kept for 7 days; it runs only on pull requests that touch
  iOS code and by hand, never on pushes to `main`.
- **Automatic releases** (`.github/workflows/release.yml`) run on every push to `main`:
  1. Read the conventional commits since the last `v*` tag and pick the bump:
     breaking (`type!:` or `BREAKING CHANGE`) → major, `feat` → minor,
     `fix`/`perf`/`ui`/`style`/`refactor` → patch. Pushes with only
     `docs`/`ci`/`test`/`chore`/`build` commits are skipped.
  2. Prepare `pubspec.yaml` with the new version and build number +1. Generate
     `CHANGELOG.md` and release notes with git-cliff.
  3. Build the signed universal APK, per-ABI APKs and AAB on Linux. Build the
     Windows x64 installer and portable ZIP on Windows with JDK 21 and Inno Setup 6.
     Build the macOS Apple Silicon DMG and ZIP on `macos-15` with JDK 21
     (`tool/build_macos.sh`). All jobs use the same source revision and version
     files. The iOS IPA is not built here; it is added afterwards from a Mac
     (see [iOS](#ios)).
  4. Once all builds pass, generate `SHA256SUMS.txt` for all packages, commit
     `chore(release): vX.Y.Z` to `main` as `github-actions[bot]`, and push the commit
     and tag together. Publish one GitHub Release with the assets for every platform.
  5. The release is first a draft. It gets `update.json` (and `update.json.sig`) next to the
     packages and becomes public only when all are attached. Installed apps read
     `update.json` from `releases/latest/download` (docs/UPDATES.md).
  Bot commits never retrigger the workflow. If `main` moves during a run, its push
  fails and the newer run releases everything instead.
- **Manual control:** Actions → Release → *Run workflow* forces a `patch`/`minor`/`major`
  release. Pushing a `v*.*.*` tag (for example from `scripts/release.sh 2.0.0-beta.1`)
  releases exactly that version; tags with a suffix become pre-releases.
- **Changelog.** Commit subjects are the release notes, so write them for users.
  After an automatic release, run `git pull` before your next commit.

### Signing secrets (repository settings → Secrets and variables → Actions)

| Secret | Value |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | `base64 -i ~/Desktop/aria-signing/aria-release.jks` |
| `ANDROID_KEYSTORE_PASSWORD` | `storePassword` from `key.properties` |
| `ANDROID_KEY_ALIAS` | `aria` |
| `ANDROID_KEY_PASSWORD` | `keyPassword` from `key.properties` |
| `UPDATE_SIGNING_KEY` | PEM of the Ed25519 key that signs `update.json` (`~/Desktop/aria-signing/update-signing.pem`); see [UPDATES.md](UPDATES.md) |
| `MACOS_CERT_P12_BASE64` | Optional. `base64 -i DeveloperID.p12` (Developer ID Application certificate and key) |
| `MACOS_CERT_PASSWORD` | Optional. Password of that `.p12` |
| `MACOS_SIGN_IDENTITY` | Optional. `Developer ID Application: <name> (<team id>)` |
| `APPLE_ID`, `APPLE_TEAM_ID`, `APPLE_APP_PASSWORD` | Optional. Apple ID, team ID and app-specific password for `notarytool` |

The workflows write the Android keystore to a temporary `ARIA_SIGNING_DIR` and delete it after
the build. Without it, CI APKs are debug-signed and the release workflow fails on purpose.
The macOS secrets are optional: without them the macOS packages are ad-hoc signed and not
notarized, the release still publishes, and the release notes tell users how to allow the first
launch (System Settings → Privacy & Security → Open Anyway on macOS 15+, right-click → Open on
older versions). The certificate goes into a temporary keychain that the job deletes.

## Build

```sh
flutter build appbundle --release   # Play Store: build/app/outputs/bundle/release/app-release.aab
flutter build apk --release         # sideload:   build/app/outputs/flutter-apk/app-release.apk
```

The TV APK and bundle (docs/TV.md D2) come from the same project with the TV
manifest overlay and the TV define. They keep the application ID, signing key
and version code, and land at the same output paths, so copy each before the
next build:

```sh
flutter build apk --release --dart-define=ARIA_BUILD=tv --android-project-arg=aria.tv=true
flutter build appbundle --release --dart-define=ARIA_BUILD=tv --android-project-arg=aria.tv=true
```

The release workflow publishes them as `aria-vX.Y.Z-tv.apk` and
`aria-vX.Y.Z-tv.aab`, and checks with `aapt2 dump badging` that the TV APK has
only the leanback launcher.

Run without `--no-pub` for release builds: the generated plugin registrant must
be regenerated, otherwise the dev-only `integration_test` plugin breaks the build.

Bump `version:` in `pubspec.yaml` (`name+buildNumber`) for every upload.

Verify a signature:

```sh
apksigner verify --print-certs build/app/outputs/flutter-apk/app-release.apk
```

## Windows

Windows ships as an installer (Inno Setup, per-user by default) and a portable
ZIP. The release workflow uploads `ARIA-<version>-windows-x64-setup.exe`
and `ARIA-<version>-windows-x64.zip` alongside the Android assets under
the same tag. GitHub Actions packages Windows without code signing or bundled
FFmpeg. The app saves the source audio as `.m4a` or `.webm` when FFmpeg is absent.

```powershell
# JDK with jmods (Temurin 21) for the trimmed core runtime; Inno Setup 6 for the installer.
$env:JAVA_HOME = 'C:\path\to\jdk-21'
pwsh tool/build_windows.ps1 -Installer -Zip -Ffmpeg C:\path\to\ffmpeg.exe
# -> build\installer\ARIA-<version>-windows-x64-setup.exe and ...-windows-x64.zip
```

- The package version comes from `pubspec.yaml`. Build numbers are omitted and
  prerelease suffixes are kept (`1.2.0-beta.1+3` packages as `1.2.0-beta.1`).
- `ffmpeg.exe` is optional and **not in the repo** (127 MB LGPL build from
  BtbN is used locally). Supply FFmpeg to enable remuxing and MP3 conversion.
  Ship an LGPL build and keep its notices with the app.
- Signing is optional: set `ARIA_SIGN_PFX` and `ARIA_SIGN_PASSWORD`
  (environment only) and the script signs `aria.exe` and the setup with
  `signtool` (SHA-256, timestamped). Unsigned builds show SmartScreen.
- `AppId` in `installer/aria.iss` must never change; it is how upgrades
  find the installed copy. The application ID `com.workwithafridi.aria`
  is the single-instance mutex name.
- The WebView2 runtime is needed for PoToken fallback only; without it playback
  still works through the clients that need no token. The WebView2 SDK is
  downloaded at configure time from a pinned NuGet package (SHA-256 in
  `windows/runner/CMakeLists.txt`), so the first build needs network.
- User data (`%APPDATA%`, `Music\ARIA`, `%LOCALAPPDATA%\ARIA`) stays
  on uninstall except a rebuildable cache.
- Checks before a release: `flutter drive --driver=test_driver/integration_test.dart
  --target=integration_test/windows_playback_test.dart -d windows --profile`
  (and `windows_downloads_test`, `windows_output_test`, `windows_preview_test`),
  then a silent install to a scratch folder, launch and uninstall.

## macOS

macOS ships as a DMG (drag to Applications) and a ZIP of the app, for Apple
Silicon: `ARIA-<version>-macos-arm64.dmg` and `...-macos-arm64.zip`, under
the same tag. The app bundles the sidecar (`Contents/Resources/core`: a jlink
runtime and the jars), so users need no Java. Intel Macs are not supported
until an x86_64 build has been checked (docs/MACOS.md).

```sh
# JDK with jmods (Temurin 21) for the trimmed core runtime; CocoaPods for the app.
tool/build_macos.sh --dmg --zip
# -> build/installer/ARIA-<version>-macos-arm64.dmg and ...-macos-arm64.zip
```

- The runtime is jlinked from the JDK that runs the script, so the package is
  for that machine's architecture; the asset name says which.
- Signing is optional and only through the environment: `MACOS_SIGN_IDENTITY`
  (a keychain identity) signs inside-out with the hardened runtime and a
  timestamp (`macos/Runner/Distribution.entitlements` for the app,
  `Sidecar.entitlements` for `java`); `APPLE_ID`, `APPLE_TEAM_ID` and
  `APPLE_APP_PASSWORD` also notarize and staple the DMG and the app. Without an
  identity everything is ad-hoc signed and Gatekeeper blocks the first launch
  until the user clicks Open Anyway in System Settings → Privacy & Security
  (macOS 15+; right-click → Open on 14 and older).
- No App Sandbox (docs/MACOS.md D5). FFmpeg is not bundled: downloads are not
  a macOS feature yet.
- Check before a release: open the DMG on a Mac without Java or Homebrew,
  launch, search and play.

## iOS

iOS ships as one **unsigned** IPA for sideloading, `ARIA-<version>-ios.ipa`,
under the same tag. No App Store or TestFlight, and no signing secrets: the
installer's tool (AltStore, SideStore, Sideloadly, or Xcode's `devicectl`)
signs it with the user's own Apple ID. iPhone and iPad, arm64, iOS 15+.

```sh
# Xcode, CocoaPods and a JDK (17+) for the Kotlin/Native core.
tool/build_ios.sh
# -> build/installer/ARIA-<version>-ios.ipa
```

The Release workflow does not build the IPA: GitHub's arm64 macOS runners are
often unavailable, and a stuck iOS job would hold back every platform. After
the workflow publishes a release, add the IPA from a Mac:

```sh
git pull                 # the chore(release): vX.Y.Z commit
tool/release_ios.sh      # builds, uploads the IPA, updates SHA256SUMS.txt
```

`tool/release_ios.sh` refuses to run unless `HEAD` is the release tag, the
tree is clean and the release exists. `ios.yml` still builds the IPA on iOS
pull requests as a check.

- The script builds `AriaCore.xcframework` (`native/ios`), then
  `flutter build ios --release --no-codesign`, checks the version, the `audio`
  background mode, the embedded libmpv and an arm64-only binary, and zips
  `Payload/Runner.app`.
- iOS has no in-app updates: the IPA is not in `update.json`. Users reinstall
  the new IPA (AltStore/SideStore can refresh it).
- Free Apple IDs re-sign for 7 days and allow 3 sideloaded apps; paid
  accounts for a year. The app uses no entitlements beyond what re-signing
  keeps (background audio is an `Info.plist` mode, not an entitlement).
- Check before a release: sideload the IPA from the release on an iPhone,
  search, play, lock the phone through a track change, and open Explore.

## Notes

- Changing the application ID installs as a **separate app**. The old
  `com.example.aria` install and its data are not migrated or touched.
- The debug install command now targets the new ID; the same device keeps both apps.
- iOS release builds are unsigned (see [iOS](#ios)); local device builds use a
  personal, git-ignored `ios/Signing.xcconfig`. macOS signing is set up through
  the release secrets above.
