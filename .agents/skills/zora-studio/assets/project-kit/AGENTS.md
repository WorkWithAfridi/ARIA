# Project agent contract — ZORA Design Skill

Follow higher-priority instructions and explicit project constraints. Before modifying this repository, inspect existing documentation, architecture, worktree state, tests and outstanding changes. Preserve user work, public contracts, content and behavior. Never overwrite existing instructions; merge this starter into them.

## Design
For UI work, read docs/design/DESIGN_SYSTEM.md and docs/design/tokens.json plus applicable screen specs. ZORA Design Skill is the default: Manrope headings + Inter body/UI, black, white and grayscale surfaces and controls, shared semantic tokens, modular composition, purposeful native motion, responsive and accessible states. Use copy, iconography and geometry to communicate state. Keep product token overrides grayscale when applying ZORA. Keep all screen types consistent through shared components, not feature-local themes. Never claim design verification without actual inspection.

## Implementation
Prefer the repository's conventions and platform-native APIs. Keep domain logic separate from UI and infrastructure according to existing architecture; no gratuitous framework changes or dependencies. Use typed boundaries, robust async/error/cancellation behavior, and secure defaults. Document assumptions and avoid exposing secrets. Work in small reviewable slices; verify affected tests, lint/type checks, builds and relevant UI; record evidence and limitations. Never fabricate tool results. Commit only when authorized by the user or established repository workflow.

## Agent workflow
Use repository skills under .agents/skills/ where supported, or read their SKILL.md directly. Use role briefs under docs/agents/ if actual delegation is authorized and available. Assign non-overlapping ownership, define contracts and acceptance checks, integrate and verify changes centrally. In a single-agent environment, perform the same roles sequentially.
Maintain docs/agents/DECISIONS.md and STATUS.md for durable project-specific changes. Treat generated plans as proposals until accepted; pause for consequential decisions rather than silently changing scope.
