---
name: design-qa
description: Review Stillwave UI changes for Studio token use, theme parity, states, accessibility, motion, responsive layout and regressions, with evidence. Use before committing UI work or when asked to review UI.
---

# Design QA

Read `AGENTS.md`, `docs/design/DESIGN_SYSTEM.md` §7 checklist,
`docs/design/ACCESSIBILITY.md` and `docs/design/MIGRATION_STATUS.md`.

## Checks

1. Tokens only: `grep -nE "Colors\.|Color\(0x|fontSize:" ` on changed presentation files; justify any hit.
2. Both themes and artwork ambience on/off.
3. States: loading, empty, offline, error, disabled, selected, playing/current.
4. Sizes: small phone, phone, foldable, tablet, desktop, TV via `flutter test test/screen_audit_test.dart --dart-define=CAPTURE_UI=true`; review `build/ui-review/{dark,light}`.
5. Accessibility: contrast pairs, targets, tooltips, focus, 1.6× text, reduced motion.
6. Behaviour preserved: run the feature's tests; compare failures to `MIGRATION_STATUS.md` known failures.
7. Report findings with severity, file:line and evidence. Never call a screen device-verified without a device run; log checks in `MIGRATION_STATUS.md`.
