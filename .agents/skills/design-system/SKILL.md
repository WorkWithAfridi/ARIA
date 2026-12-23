---
name: design-system
description: Apply Stillwave Studio (Afridi Studio) tokens, colour roles, typography, spacing, shape and iconography to any Stillwave UI change. Use before adding or restyling a screen, component, colour, font size, radius or icon.
---

# Stillwave Studio design system

Read first: `docs/design/DESIGN_SYSTEM.md`, `docs/design/DESIGN_TOKENS.json`,
`docs/design/DESIGN_DECISIONS.md`, and `docs/design/COMPONENT_CATALOG.md`.
Canonical baseline: `/Users/afridi/Developer/StudioDesignSkill` (overrides are
listed in DESIGN_DECISIONS.md and the tokens file).

## Rules

- Colours come from `context.studio` (`StudioColors`) or `Theme.of(context).colorScheme`; never `Colors.*` or hex in screens. The scheme is monochrome; artwork colour only through `StudioColors.ambient` / `TrackBackdrop` on Now Playing, album/playlist/mix headers and Explore (D4, D5).
- Primary action = ink `FilledButton` / `IconButton.filled` (one per group); secondary = tonal; tertiary = `TextButton`. No neon green outside brand assets (D6).
- Type from `Theme.of(context).textTheme` (Manrope headings via `displaySmall…titleLarge`, Inter UI). No raw `fontSize` in screens.
- Spacing `Space.s4…s96`; radii `Radii` (8 compact, 12 control, 16 card, 24 sheet) and `artworkRadius(size)`; artists are circles.
- Icons: Phosphor light through `PhosphorAssetIcon`; selected states use the fill/bold variant (`ToggleGlyph` for on/off).
- Reuse catalog components; extend with a parameter before creating a sibling. New Dart files are `part`s of `lib/app/app.dart`.
- Platform differences only through `Features.current.has(...)`; desktop sizes from `DesktopTokens` when `desktopCompact`.
- Record any new product override as the next D-number in DESIGN_DECISIONS.md and in the tokens `overrides` list.

## Done when

Both themes, all states, 48 dp targets, reduced motion, large text, and the
`design-qa` checklist pass; docs updated if a component or screen changed.
