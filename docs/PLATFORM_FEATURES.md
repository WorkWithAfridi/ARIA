# Platform features: how one platform's changes stay out of another

Stillwave is one Flutter codebase on several platforms. Every place where
platforms differ goes through one table, so a change for Windows cannot alter
Android's behaviour or UI by accident.

## The rule

**Nothing in `lib/` reads the operating system except
`lib/core/platform/features.dart`.** Everything else asks:

```dart
if (Features.current.has(Feature.downloads)) { ... }
```

`test/platform_guard_test.dart` fails if any other file uses
`defaultTargetPlatform`, `TargetPlatform.x`, `kIsWeb`, `Platform.isX` or
imports `dart:io` (except the single `import 'dart:io' as io;` in `app.dart`,
used only to spawn the Windows sidecar).

## How it works

- `Feature` lists capabilities (`nativeProvider`, `providerSidecar`,
  `nativePlayback`, `equalizer`, `downloads`, `homeWidgets`, …).
- `_featureTable` maps each feature to a `FeatureStage` per platform:
  - `off`: not available; shared code uses its existing fallback.
  - `preview`: built but unproven. On in debug and profile builds only.
  - `stable`: shipped.
- `Features.current` resolves the table for the running platform. The browser
  never gets native features.
- Overrides, for testing a build: `--dart-define=STILLWAVE_FEATURES=+downloads,-homeWidgets`
  (`+name` forces on, `-name` forces off; unknown names are ignored).
- Tests pin a set with `Features.debugUse(Features.only({...}))`, or switch the
  platform with `debugDefaultTargetPlatformOverride`.

## Adding or changing platform behaviour

1. Add a `Feature` (or reuse one). Never branch on the platform name.
2. Give it `preview` on the one platform you are working on. Leave every
   other platform's row alone.
3. Put the code behind `Features.current.has(...)`. The shared path stays as
   it was.
4. Ship it with `stable` only when its phase checks pass (see
   [WINDOWS.md](WINDOWS.md)).
5. Update `_shipped` in `test/platform_features_test.dart` **in the same
   commit** and say why in the message. That test freezes each platform's
   shipped set, so an accidental change to Android fails CI.

Native code follows the same split:

- Shared Kotlin lives in `native/core` and must not import `android.*` or
  `io.flutter.*`. It is compiled into the Android app (extra source dir) and
  into the Windows sidecar (`native/desktop`). A change there ships to both, so
  re-check Android (`./gradlew :app:compileDebugKotlin`) and the sidecar.
- Android-only code stays under `android/`. Windows-only code stays under
  `native/desktop` and `windows/`.

## Windows rollout

All Windows desktop features are `stable` (`providerSidecar`, `mpvEngine`,
`desktopShell`, `systemMediaControls`, `trayPlayback`, `windowChrome`,
`jumpList`, `desktopDownloads`, `desktopBackup`, `pooledPreview`, `downloads`,
`desktopInput`, `desktopMenus`, `desktopExplore`, `desktopPlayer`,
`desktopLayouts`).
They are in Windows' shipped set in `test/platform_features_test.dart`, and the
same test fails if any of them turns on for another platform. To roll one
back for a build: `--dart-define=STILLWAVE_FEATURES=-mpvEngine` (or any name).
