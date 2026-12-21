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
  2. Set `version:` in `pubspec.yaml` to the new version with build number +1,
     regenerate `CHANGELOG.md` (git-cliff, `cliff.toml`), commit
     `chore(release): vX.Y.Z` to `main` as `github-actions[bot]` and tag it.
  3. Build the signed universal APK, per-ABI APKs, the AAB and `SHA256SUMS.txt`, and
     publish a GitHub Release with notes generated from those commits.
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

## Notes

- Changing the application ID installs as a **separate app**. The old
  `com.example.stillwave` install and its data are not migrated or touched.
- The debug install command now targets the new ID; the same device keeps both apps.
- iOS and macOS only had their bundle IDs changed; no signing team is configured.
