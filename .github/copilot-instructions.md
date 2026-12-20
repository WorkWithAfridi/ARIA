# Stillwave instructions for GitHub Copilot

Follow the repository-wide guidance in [`AGENTS.md`](../AGENTS.md) for architecture, code style, platform boundaries, and verification.

Stillwave is a Flutter music app. Keep music models and contracts in `lib/domain`, provider and engine implementations in `lib/data`, orchestration in `lib/app`, and UI/state presentation in `lib/presentation`. Android SABR and Media3 implementation belongs under `android/app/src/main/kotlin/com/workwithafridi/stillwave/` and should remain behind the existing Dart platform bridge.

Before changing playback, inspect `docs/STREAMING.md`, the relevant audio contract, and the selected engine. Before changing search or recommendations, trace the view model through the repository and discovery source. Avoid heavyweight work on frequent playback progress updates and handle missing provider metadata safely.
