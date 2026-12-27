---
name: studio-qa
description: Review or verify ZORA UI for behavior, monochrome theme, accessibility, layout, and regressions.
---

# Studio QA

1. Read the project instructions, design source, and task scope. Find the changed screens and their normal entry points. Use existing fixtures for reachable states when real conditions are hard to reproduce.
2. Exercise the primary flow and applicable loading, empty, error, pending and recovery states. Review both supported themes, the narrowest relevant width, focus and keyboard or remote input, text scaling, and reduced motion. Check actual contrast over artwork and overlays.
3. Report issues in severity order with screen, runtime, theme, viewport, steps, expected result, and observed impact. Label checks as rendered, automated, or blocked. Apply fixes if requested and rerun the affected checks.

If installed, read `.agents/skills/zora-studio/references/qa.md` for the full audit checklist.
