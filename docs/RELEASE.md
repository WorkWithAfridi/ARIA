# Release and signing

Application ID / bundle ID everywhere: `com.workwithafridi.stillwave`
(Android `applicationId` and `namespace`, iOS, macOS, Linux). Kotlin sources live
under `android/app/src/main/kotlin/com/workwithafridi/stillwave/`.

## Android signing

- Keystore: `android/signing/stillwave-release.jks` (PKCS12, RSA 4096, alias `stillwave`, valid ~100 years).
- Credentials: `android/key.properties` (read by `android/app/build.gradle.kts`).
- Certificate SHA-256: `88bbf5887250938ccbbd63e3b8b2f38e9707efb7c0589ec3c5cfd143624679b4`
  (read the SHA-1 with `keytool -list -v -keystore android/signing/stillwave-release.jks`).
- **Both files are git-ignored and must never be committed**, because the project
  may become open source. They exist only on the maintainer's machine: keep an
  offline backup (password manager or encrypted drive). Losing the key means
  installed apps can't be updated.
- `android/key.properties.example` shows the format. Without `key.properties`
  the release build falls back to debug signing so contributors can still build.
- Release builds use this key; debug builds use the debug key.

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
