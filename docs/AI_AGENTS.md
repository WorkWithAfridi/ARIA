# AI agent setup

Stillwave keeps one shared codebase guide and a few narrow agent profiles so assistants can work in parallel without each inventing a different architecture.

## Files

- [`AGENTS.md`](../AGENTS.md) is the repository-wide source of truth for project structure and change workflow.
- [`.github/copilot-instructions.md`](../.github/copilot-instructions.md) gives GitHub Copilot repository context.
- [`.github/agents/`](../.github/agents/) contains focused GitHub Copilot agent profiles for playback, discovery/catalog, and Flutter UI work. Each covers Android, Windows and macOS for its area; there is no per-platform agent.
- [`.claude/skills/`](../.claude/skills/) contains task guides: `macos-platform` (build, debug, verify on macOS), `macos-release` (bundle, sign, notarize), `desktop-sidecar` (the shared JVM provider) and `desktop-audio` (libmpv engine and EQ on Windows and macOS). They point at the docs instead of repeating them.

## Choosing a profile

Use `playback-engineer` for audio engines, stream resolution, Media3, SABR, seek/retry behavior, and playback lifecycle issues. Use `discovery-catalog` for home, search, recommendations, artist/album/playlist metadata, and provider mapping. Use `flutter-ui` for screen layout, navigation, accessibility, and reusable Flutter components.

For changes spanning multiple areas, assign one agent to own the cross-layer implementation and use the other profile as a focused reviewer. Have agents report files changed, assumptions, verification performed, and unresolved risks. Avoid concurrent edits to the same files; if ownership overlaps, review findings and integrate serially.

## Keep the setup current

Update the root guide when architecture boundaries or required workflows change. Update a profile only when its domain responsibilities or guardrails change. Keep feature-specific implementation detail in `docs/ARCHITECTURE.md` or `docs/STREAMING.md` rather than duplicating it across agent prompts.
