---
name: studio-design
description: Implement or modernize this project's UI with ZORA tokens and shared, accessible component behavior.
---

# Studio design

1. Read the project's agent instructions, design source, existing theme adapter, and affected user flow. In the starter kit the design source is under `docs/design/`. Check any existing component before adding a variant.
2. Define what stays stable across the redesign, including navigation, saved values, keyboard interactions, and recovery. Pick the relevant density, theme roles, and component states for each target.
3. Implement through existing primitives. Keep app controls grayscale and communicate state through text, glyphs, shape, or patterns. Keep content media scoped to its own region. Publish generated tokens from the source when token values change.
4. Check the screen in its normal entry point, both supported themes, and the narrowest relevant viewport or input mode. Exercise failure and recovery where the action can fail. Record what ran and any remaining evidence gap.

If installed, use the ZORA skill's component contracts and platform mappings from `.agents/skills/zora-studio/`.
