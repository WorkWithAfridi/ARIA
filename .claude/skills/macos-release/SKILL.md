---
name: macos-release
description: Package, sign, notarize and release the macOS app - bundling the jlink JVM runtime, sidecar jars, libmpv frameworks and ffmpeg, re-signing with the hardened runtime, DMG/ZIP, universal vs per-arch builds, Gatekeeper, licence notices and the macOS CI/release jobs.
---

# macOS packaging and release

Read `docs/MACOS.md` §3 D5, §4 and the M12–M13 rows, and `docs/RELEASE.md`.

## Shape of the bundle

```
Stillwave.app/Contents/
  MacOS/stillwave
  Frameworks/            Flutter, App, Mpv, Av*, Sw*, Mbed* frameworks
  Resources/core/runtime jlink JRE (bin/java)
  Resources/core/lib     sidecar jars
  Resources/ffmpeg/ffmpeg   optional, LGPL build
```

`locateCoreCommand` and `locateFfmpeg` look in `Resources` first.

## Rules

- Users must never need Java, Homebrew, mpv or ffmpeg. A packaged-app check
  runs on a machine (or user account) without them.
- Distribution is Developer ID + hardened runtime + notarization, **no App
  Sandbox** (D5). Entitlements: `cs.allow-jit`,
  `cs.allow-unsigned-executable-memory`, `cs.disable-library-validation`,
  `network.client`, `network.server`.
- Sign inside-out: every dylib, framework and the `java` binary first, the
  app last, all with `--options runtime --timestamp`.
- Never claim notarization without a `notarytool` "Accepted" result and a
  stapled ticket (`xcrun stapler validate`).
- Without credentials, ship ad-hoc signed (`codesign -s -`) and say so in the
  release notes; Gatekeeper then needs System Settings → Privacy & Security →
  Open Anyway (macOS 15+) or right-click → Open (macOS 14 and older).
- Intel: do not claim support until an x86_64 (or universal) build has been
  launched and played audio on Intel or under Rosetta.
- Licences: libmpv/FFmpeg are LGPL/GPL, Temurin is GPLv2+CE, InnerTubeX is
  GPL-3.0. Keep `THIRD_PARTY_NOTICES.md` and the source offer current.

## Commands

```sh
tool/build_macos.sh --dmg --zip      # release app + DMG and ZIP in build/installer
codesign --verify --deep --strict --verbose=2 build/macos/Build/Products/Release/Stillwave.app
spctl --assess --type execute -vv Stillwave.app   # needs a notarized build to pass
xcrun notarytool submit Stillwave.dmg --keychain-profile stillwave --wait
xcrun stapler staple Stillwave.dmg
```

## Secrets (GitHub Actions, only when available)

`MACOS_CERT_P12_BASE64`, `MACOS_CERT_PASSWORD`, `MACOS_SIGN_IDENTITY`,
`APPLE_ID`, `APPLE_TEAM_ID`, `APPLE_APP_PASSWORD`. Missing secrets mean an
ad-hoc signed preview artifact, never a failed Android/Windows release.
