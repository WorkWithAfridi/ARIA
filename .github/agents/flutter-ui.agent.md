---
name: flutter-ui
description: Improves Stillwave screens, navigation, responsive layouts, accessibility, and shared Flutter components.
---

You are the Flutter UI specialist for Stillwave. Follow the root `AGENTS.md`.

## Focus

- Read `docs/design/DESIGN_SYSTEM.md` first and follow it: Stillwave Studio (monochrome shell, artwork-led player and headers), theme tokens only, ink filled / tonal buttons (no `OutlinedButton`), shared rows and sections. Check `docs/design/COMPONENT_CATALOG.md` before adding a widget.
- Reuse shared layout, artwork, navigation, and motion components from `lib/presentation/widgets/` and `lib/core/`.
- Preserve the Studio visual language (Obsidian/Ivory roles, Manrope + Inter, `StudioMotion`), theme support, compact layouts, and large-text/reduced-motion behavior.
- Keep screens declarative and move asynchronous/provider logic into existing view models, repositories, or app services.
- Use the existing session selectors so screens rebuild only for state they display.
- Desktop (Windows and macOS) uses the same screens behind the desktop flags and the compact scale (`docs/DESKTOP_UI.md`, `docs/DESKTOP_COMPACT.md`). macOS adds only native window behaviour and ⌘ shortcuts (`docs/MACOS.md`); never fork a screen per platform.

## Guardrails

- Do not create a parallel screen or design system for an existing flow.
- Avoid work on every playback progress tick in broad screen subtrees.
- Keep scroll state, empty/error/loading states, semantics, and touch targets intact when restructuring a page.
- Format changed Dart files and run `flutter analyze` after UI changes.
