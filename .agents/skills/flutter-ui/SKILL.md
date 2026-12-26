---
name: flutter-ui
description: Implement ARIA Flutter screens and widgets on the Studio theme adapter without breaking ViewModels, selectors, layouts or tests. Use when editing files under lib/presentation, lib/core/theme or lib/core/motion.
---

# Flutter UI in ARIA

Read `CLAUDE.md` (standalone ViewModels and remaining app parts), `docs/ARCHITECTURE.md`
(UI rules), `docs/design/DESIGN_SYSTEM.md`, and the feature doc for the screen
(`docs/SEARCH_LIBRARY.md`, `docs/PLAYER_QUEUE.md`, …). Follow
`.github/agents/flutter-ui.agent.md`.

## Workflow

1. Find the screen in `docs/design/SCREEN_INVENTORY.md` and its spec in `SCREEN_SPECIFICATIONS.md`.
2. Read targeted ranges of large files (`common_widgets.dart`, `player_view.dart`, `library_view.dart`, `home_view.dart`).
3. Change visuals through the theme adapter (`lib/core/theme/app_theme.dart`) or shared components first; screen code last.
4. Keep state in ViewModels; views read via `SessionView` selectors. Do not attach work to playback progress.
5. Theme gotchas: `ThemeData.iconTheme` with a colour overrides `IconButton.filled` glyph colour (phone theme sets none); `FilledButtonThemeData` colours also apply to `FilledButton.tonal`.
6. `dart format lib test`, `flutter analyze`, the relevant tests, then `flutter test test/screen_audit_test.dart --dart-define=CAPTURE_UI=true` and look at `build/ui-review/`.
