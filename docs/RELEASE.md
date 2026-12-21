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
zip. Nothing signs by default and no certificate lives in the repo.

```powershell
# JDK with jmods (Temurin 21) for the trimmed core runtime; Inno Setup 6 for the installer.
$env:JAVA_HOME = 'C:\path\to\jdk-21'
pwsh tool/build_windows.ps1 -Installer -Zip -Ffmpeg C:\path\to\ffmpeg.exe
# -> build\installer\Stillwave-<version>-windows-x64-setup.exe and ...-windows-x64.zip
```

- The version comes from `pubspec.yaml` (`1.0.0+1` installs as `1.0.0`).
- `ffmpeg.exe` is optional and **not in the repo** (127 MB LGPL build from
  BtbN is used for now). Without it, downloads keep the original m4a instead of
  converting to MP3. Ship an LGPL build only, and keep its notices with the app.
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
