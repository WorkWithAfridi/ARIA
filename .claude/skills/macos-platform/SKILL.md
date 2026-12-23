---
name: macos-platform
description: Build, run, debug and verify Stillwave on macOS. Use for any change to macos/Runner (Swift, AppKit, entitlements, Xcode project), the stillwave/desktop host channel on macOS, macOS feature flags, desktop UI checks on a Mac, or Apple Silicon/Intel questions.
---

# Stillwave on macOS

Read `docs/MACOS.md` first (status table, parity matrix, decisions D1–D6,
verification log). `docs/WINDOWS.md` is the reference desktop
implementation; macOS reuses it wherever it is not Windows-specific.

## Rules

- Platform differences go through `Features.current.has(Feature.x)`
  (`lib/core/platform/features.dart`). Never read `Platform`,
  `defaultTargetPlatform` or `kIsWeb` elsewhere; `test/platform_guard_test.dart`
  fails if you do.
- A new macOS flag starts at `preview` on `TargetPlatform.macOS` only. Change
  `_shipped` in `test/platform_features_test.dart` in the same commit when a
  flag becomes `stable`.
- The host channel is `stillwave/desktop` (shared with Windows). Dart client:
  `DesktopPlatform` (`lib/data/datasources/desktop_platform.dart`). Swift
  side: `macos/Runner/StillwaveHost.swift`. Keep the method names and JSON
  identical to `windows/runner/stillwave_host.cpp`.
- Do not fork screens or view models for macOS. Desktop layout comes from
  the existing desktop flags (`desktopShell`, `desktopCompact`, …).

## Commands

```sh
export PATH=/opt/homebrew/bin:$PATH          # if an old pod shim shadows Homebrew
./android/gradlew -p native/desktop installDist   # sidecar for debug runs
flutter build macos --debug
flutter run -d macos
flutter test integration_test/macos_playback_test.dart -d macos   # real streaming
flutter analyze && flutter test
```

The debug app finds the sidecar by walking up from
`build/macos/Build/Products/Debug/stillwave.app` to
`native/desktop/build/install/stillwave-core/bin/stillwave-core`, or uses
`STILLWAVE_CORE`.

## Debugging

- App logs: `log stream --process stillwave` or run with `flutter run -d macos`.
- Sidecar alone: pipe JSON lines into `stillwave-core --data-dir=/tmp/x`
  (`{"id":1,"method":"search","args":{"query":"x"}}`).
- Orphan check: `pgrep -fl stillwave-core` after quitting must print nothing.
- Libraries in the bundle: `otool -L`, `lipo -info`, `vtool -show-build`.
- Debug builds are arm64 only (`ONLY_ACTIVE_ARCH`); check universal output on
  a Release build.

## Verifying UI

The agent usually lacks Screen Recording permission, so `screencapture`
fails. Capture Flutter content from an integration test (render the root
`RenderView` layer to an image) and ask a human to look at native chrome
(traffic lights, title bar, menus, Now Playing).

## Status words

Implemented, Build verified, Runtime verified, Device verified, Release
verified, Blocked. Record every check in `docs/MACOS.md` section 7.
