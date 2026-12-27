# Development guide for coding agents

## Project map

- `lib/domain/domain.dart` exposes music entities, repository contracts, and playback contracts. Keep the domain independent of Flutter and platform APIs.
- `lib/data/` implements discovery, persistence, repositories, and audio engines.
- `lib/app/` composes repositories and view models into the application session and playback orchestration.
- `lib/presentation/` contains ViewModels, screens, and reusable widgets. Standalone ViewModels import contracts and application use cases. Existing shared-library files keep their `part` structure until their dependencies are extracted.
- `android/app/src/main/kotlin/com/workwithafridi/aria/` contains the Android platform bridge, Media3 service, and SABR data source. `provider/` contains the proof-of-origin token helpers.
- `native/core` is the shared Kotlin catalog and DSP; `native/desktop` runs it as the JVM sidecar for Windows and macOS. `windows/runner` (C++) and `macos/Runner` (Swift) implement the shared `aria/desktop` host channel.
- `native/ios` compiles `native/core` with Kotlin/Native into `AriaCore.xcframework`; `ios/AriaIOS` (a local pod) bridges it to `aria/catalog` and implements Now Playing and the audio session. JVM-only runtime pieces live in `native/core/src/jvm`, their iOS twins in `native/core/src/ios` (see `docs/IOS.md`).
- `docs/STREAMING.md` and `docs/ARCHITECTURE.md` describe the streaming integration and layer boundaries. `docs/WINDOWS.md` and `docs/MACOS.md` cover the desktop platforms.
- `.claude/skills/` holds task guides for macOS (`macos-platform`, `macos-release`) and shared desktop work (`desktop-sidecar`, `desktop-audio`).

## Working rules

- Read the relevant repository contract and its implementation before changing discovery or playback behavior. Keep platform-specific code behind the existing contracts and platform bridge.
- Preserve the app's current design tokens, shared widgets, responsive layouts, and accessibility behavior when changing screens.
- Keep state updates scoped. Playback position updates are frequent; do not attach expensive catalog, recommendation, or persistence work to every progress event.
- Platform differences go through `Features.current.has(Feature.x)` (`lib/core/platform/features.dart`, see `docs/PLATFORM_FEATURES.md`). Do not read `defaultTargetPlatform`, `Platform` or `kIsWeb` anywhere else; a test fails if you do. New platform work starts at `preview` for that platform only.
- Shared Kotlin in `native/core` must not import `android.*` or `io.flutter.*`.
- Preserve cancellation, disposal, timeout, and error reporting across async and native playback flows.
- Treat provider data as incomplete. Handle missing artwork, IDs, artist metadata, durations, and network results without crashing or fabricating data.
- Make focused edits in the existing architecture. Do not duplicate a screen, repository, playback engine, or shared widget to avoid understanding the established implementation.
- Keep generated output (`build/`, `.dart_tool/`, Gradle caches, and platform build products) out of commits. Do not commit credentials, tokens, or local machine configuration.
- Update the relevant documentation when a provider contract, platform requirement, or supported feature changes.

## Design

- The UI follows ZORA Studio, the ZORA design system adapted for ARIA. Read `docs/design/DESIGN_SYSTEM.md` before any UI change and keep `docs/design/` (catalog, inventory, decisions, migration status) current.
- Use theme roles (`context.studio`, `colorScheme`, `textTheme`) and tokens (`Space`, `Radii`, `StudioMotion`); no raw colours, font sizes or durations in screens. Artwork colour appears only on Now Playing, album/playlist/mix headers and Explore. ARIA is black and white: there is no brand hue.
- Design skills: `.agents/skills/{zora-studio,design-system,flutter-ui,motion-design,accessibility,design-qa}`.

## Useful commands

```sh
dart format lib test integration_test
flutter analyze
flutter test
```

For Android native changes, run `cd android && ./gradlew :app:assembleDebug`. For the desktop sidecar, run `./android/gradlew -p native/desktop test installDist`. For macOS, run `flutter build macos --debug` (needs CocoaPods). Device streaming checks require a connected Android device and network access; see `README.md` for the explicit command.

## Change workflow

1. Trace the user-visible flow from screen or view model through the repository contract to its implementation.
2. Make the smallest coherent change and keep platform-specific behavior isolated.
3. Format and run the most relevant available checks; report checks that could not be run.
4. Review `git diff` and `git status` before committing. Group commits by behavior (for example discovery, playback, UI, or build configuration), and do not include unrelated user changes.
