# Release and signing

Application ID / bundle ID everywhere: `com.workwithafridi.stillwave`
(Android `applicationId` and `namespace`, iOS, macOS, Linux). Kotlin sources live
under `android/app/src/main/kotlin/com/workwithafridi/stillwave/`.

## Android signing

- Signing files live **outside the repo**, in `~/Desktop/stillwave-signing/` (override
  with the `STILLWAVE_SIGNING_DIR` environment variable):
  - `stillwave-release.jks`: PKCS12, RSA 4096, alias `stillwave`, valid ~100 years.
  - `key.properties`: passwords and `storeFile` (relative to that folder).
  - `README.txt`.
- `android/app/build.gradle.kts` reads them from there. `android/key.properties.example` shows the format.
- Certificate SHA-256: `88bbf5887250938ccbbd63e3b8b2f38e9707efb7c0589ec3c5cfd143624679b4`
  (SHA-1: `keytool -list -v -keystore ~/Desktop/stillwave-signing/stillwave-release.jks`).
- **Never commit these files** (the project may become open source). Back the folder
  up (password manager or encrypted drive). Losing the key means installed apps
  can't be updated.
- Without the folder, release builds fall back to debug signing so contributors can still build.
- `android/key.properties` and `android/signing/` stay git-ignored as a safety net.

## CI and releases (GitHub Actions)

- **CI** (`.github/workflows/ci.yml`) runs on every push to `main` and every PR:
  `flutter analyze` (blocking), a format report and `flutter test` (reported, not
  blocking yet because the suite has known failures).
- **Automatic releases** (`.github/workflows/release.yml`) run on every push to `main`:
  1. Read the conventional commits since the last `v*` tag and pick the bump:
     breaking (`type!:` or `BREAKING CHANGE`) → major, `feat` → minor,
     `fix`/`perf`/`ui`/`style`/`refactor` → patch. Pushes with only
     `docs`/`ci`/`test`/`chore`/`build` commits are skipped.
  2. Prepare `pubspec.yaml` with the new version and build number +1. Generate
     `CHANGELOG.md` and release notes with git-cliff.
  3. Build the signed universal APK, per-ABI APKs and AAB on Linux. Build the
     Windows x64 installer and portable ZIP on Windows with JDK 21 and Inno Setup 6.
     Both jobs use the same source revision and version files.
  4. Once both builds pass, generate `SHA256SUMS.txt` for all packages, commit
     `chore(release): vX.Y.Z` to `main` as `github-actions[bot]`, and push the commit
     and tag together. Publish one GitHub Release with the assets for both platforms.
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
| `ANDROID_KEYSTORE_BASE64` | `base64 -i ~/Desktop/stillwave-signing/stillwave-release.jks` |
| `ANDROID_KEYSTORE_PASSWORD` | `storePassword` from `key.properties` |
| `ANDROID_KEY_ALIAS` | `stillwave` |
| `ANDROID_KEY_PASSWORD` | `keyPassword` from `key.properties` |
| `UPDATE_SIGNING_KEY` | PEM of the Ed25519 key that signs `update.json` (`~/Desktop/stillwave-signing/update-signing.pem`); see [UPDATES.md](UPDATES.md) |

The workflows write these to a temporary `STILLWAVE_SIGNING_DIR` and delete it after
the build. Without them, CI APKs are debug-signed and the release workflow fails on purpose.

## Build

```sh
flutter build appbundle --release   # Play Store: build/app/outputs/bundle/release/app-release.aab
flutter build apk --release         # sideload:   build/app/outputs/flutter-apk/app-release.apk
```

Run without `--no-pub` for release builds: the generated plugin registrant must
be regenerated, otherwise the dev-only `integration_test` plugin breaks the build.

Bump `version:` in `pubspec.yaml` (`name+buildNumber`) for every upload.

Verify a signature:

```sh
apksigner verify --print-certs build/app/outputs/flutter-apk/app-release.apk
```

## Windows

Windows ships as an installer (Inno Setup, per-user by default) and a portable
ZIP. The release workflow uploads `Stillwave-<version>-windows-x64-setup.exe`
and `Stillwave-<version>-windows-x64.zip` alongside the Android assets under
the same tag. GitHub Actions packages Windows without code signing or bundled
FFmpeg. The app saves the source audio as `.m4a` or `.webm` when FFmpeg is absent.

```powershell
# JDK with jmods (Temurin 21) for the trimmed core runtime; Inno Setup 6 for the installer.
$env:JAVA_HOME = 'C:\path\to\jdk-21'
pwsh tool/build_windows.ps1 -Installer -Zip -Ffmpeg C:\path\to\ffmpeg.exe
# -> build\installer\Stillwave-<version>-windows-x64-setup.exe and ...-windows-x64.zip
```

- The package version comes from `pubspec.yaml`. Build numbers are omitted and
  prerelease suffixes are kept (`1.2.0-beta.1+3` packages as `1.2.0-beta.1`).
- `ffmpeg.exe` is optional and **not in the repo** (127 MB LGPL build from
  BtbN is used locally). Supply FFmpeg to enable remuxing and MP3 conversion.
  Ship an LGPL build and keep its notices with the app.
- Signing is optional: set `STILLWAVE_SIGN_PFX` and `STILLWAVE_SIGN_PASSWORD`
  (environment only) and the script signs `stillwave.exe` and the setup with
  `signtool` (SHA-256, timestamped). Unsigned builds show SmartScreen.
- `AppId` in `installer/stillwave.iss` must never change; it is how upgrades
  find the installed copy. The application ID `com.workwithafridi.stillwave`
  is the single-instance mutex name.
- The WebView2 runtime is needed for PoToken fallback only; without it playback
  still works through the clients that need no token. The WebView2 SDK is
  downloaded at configure time from a pinned NuGet package (SHA-256 in
  `windows/runner/CMakeLists.txt`), so the first build needs network.
- User data (`%APPDATA%`, `Music\Stillwave`, `%LOCALAPPDATA%\Stillwave`) stays
  on uninstall except a rebuildable cache.
- Checks before a release: `flutter drive --driver=test_driver/integration_test.dart
  --target=integration_test/windows_playback_test.dart -d windows --profile`
  (and `windows_downloads_test`, `windows_output_test`, `windows_preview_test`),
  then a silent install to a scratch folder, launch and uninstall.

## Notes

- Changing the application ID installs as a **separate app**. The old
  `com.example.stillwave` install and its data are not migrated or touched.
- The debug install command now targets the new ID; the same device keeps both apps.
- iOS and macOS only had their bundle IDs changed; no signing team is configured.
