---
name: accessibility
description: Keep Stillwave UI at WCAG 2.2 AA - contrast, focus, targets, semantics, text scaling and reduced motion. Use when adding colours, controls, icon buttons, custom painters or layouts.
---

# Accessibility in Stillwave

Read `docs/design/ACCESSIBILITY.md` (contrast tables and rules).

- Text pairs ≥4.5:1, non-text UI ≥3:1; use only token pairs listed as passing. Light positive text never on the interactive surface.
- `borderSubtle` is decorative; boundaries that matter use `borderStrong` or a fill.
- 48 dp touch targets (`studioMinTarget`); compact desktop 32 dp pointer.
- Every icon button has a tooltip; selection uses `isSelected`/`selected` plus a non-colour cue (fill glyph, dot, weight, check).
- Desktop/TV: visible 2 dp foreground focus ring; keyboard reachable.
- Test 1.6× text and small phone 320×568; titles wrap to two lines, metadata ellipsizes.
- Respect `MediaQuery.disableAnimations` via `motionDuration`.
