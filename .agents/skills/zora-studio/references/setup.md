# Setup

Use Python 3.10 or later. The tools use the standard library and work offline. Run commands from the skill source folder unless a different working directory is shown.

```sh
python scripts/studio.py doctor
python scripts/studio.py install /path/to/project --agents all --dry-run
python scripts/studio.py install /path/to/project --agents codex,claude
python scripts/studio.py init /path/to/project --dry-run
python scripts/studio.py init /path/to/project
```

Install makes the skill discoverable. Init supplies project documentation, a local token source, a screen spec template, and optional project skills. Existing repos can use install alone and keep their own design docs. Install reports conflicts before writing new payload files. Init adds missing project files and reports conflicts with existing files. Both return a nonzero exit code when conflicts need review. Use `--stage-conflicts` to place incoming copies beside existing files with the `.studio-new` suffix.

## Discovery

| Agent | Project entry point supplied by install |
| --- | --- |
| Codex and agents using Agent Skills | `.agents/skills/zora-studio/SKILL.md` |
| Claude Code | `.claude/skills/zora-studio/SKILL.md`, or the canonical copy if the skills folders are already linked |
| Cursor | `.cursor/rules/zora-studio.mdc` |
| GitHub Copilot | `.github/instructions/zora-studio.instructions.md` |
| Gemini CLI | `GEMINI.md` |
| Windsurf | `.windsurf/rules/zora-studio.md` |
| Cline | `.clinerules/zora-studio.md` |
| Any agent with file access | Point the prompt to the canonical `SKILL.md` and ask it to follow the linked references |

Client discovery can vary by version and environment. Open a new session if needed and ask the agent to identify the ZORA skill and the project's token source. The explicit file prompt works independently of automatic discovery.

For user-wide installation use `python scripts/studio.py install --global --agents codex,claude`. Use project installs for the other adapters. From the source distribution, the single-file installer uses the same options with the `install` subcommand omitted.

## Token setup

From the target project root:

```sh
python .agents/skills/zora-studio/scripts/studio.py contrast --tokens docs/design/tokens.json
python .agents/skills/zora-studio/scripts/studio.py tokens --tokens docs/design/tokens.json --out path/to/generated --format css
```

A ZORA project token source declares `"palette": "grayscale"`. Leave the declaration in place so the CLI checks app-owned role values, including translucent colors. Use the [upgrade workflow](workflows.md#upgrade) when converting older projects.

The format filter accepts `css` (plain CSS), `tailwind`, `dart`, `kotlin`, `swift`, and `dtcg`. Omit it to generate all targets. Set `--out` to a generated-file directory. See the [platform mapping](platforms.md) for integration.
