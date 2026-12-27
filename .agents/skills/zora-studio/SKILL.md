---
name: zora-studio
description: Apply or review ZORA's black-and-white design system for web, mobile, and desktop UI. Use for projects adopting ZORA, screen or component work with ZORA tokens, and design QA across themes, layout, states, and accessibility.
---

# ZORA Design Skill

Use black, white, and equal-channel grays for UI, including focus, status, and charts. Keep original artwork and photography inside their content regions. Use Manrope for headings and Inter for body and controls by default. Convey status, selection, and chart direction through wording, glyphs, shapes, or patterns.

| If the task is | Read |
| --- | --- |
| Install or seed | [Setup](references/setup.md) |
| Adopt or replace a theme | [Design system](references/design-system.md), [upgrade workflow](references/workflows.md#upgrade), and relevant [platform mapping](references/platforms.md) |
| Build or change a screen or component | [Component contracts](references/components.md) and [design workflow](references/workflows.md#design-and-implementation) |
| Review UI or prepare a handoff | [Design QA](references/qa.md) and [handoff](references/workflows.md#handoff) |

1. **Find the authority.** Read project instructions, its actual token source, adapter, shared components, and affected routes or native entry points. For a new project use the [baseline tokens](tokens/tokens.json). Use existing product contracts for behavior and keep adoption scoped to the requested surfaces.
2. **Plan the slice.** Identify the primary action, entry and exit behavior, reachable states, and relevant input modes. Locate existing primitives before adding a variant. For changes to flow or state, record the contract using the [screen template](assets/project-kit/docs/design/SCREEN_SPEC_TEMPLATE.md).
3. **Implement through the theme.** Change the source and regenerate derived files when tokens change. Map roles centrally and use local component styling only for component behavior. Keep route, a11y, and data contracts intact within the requested scope.
4. **Verify and hand off.** Exercise the normal workflow and its relevant alternate states. Check both supported themes and affected widths or input modes. Separate rendered evidence, automated results, and checks blocked by the environment. Record any observed issue with the state, steps, and expected behavior.

A single agent can perform the workflow end to end. If the user authorizes delegation, assign explicit file ownership and have one agent verify the integrated workflow.
