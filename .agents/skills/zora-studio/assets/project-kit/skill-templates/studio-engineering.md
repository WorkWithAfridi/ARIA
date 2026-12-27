---
name: studio-engineering
description: Deliver feature changes in verified vertical slices while preserving project contracts and architecture.
---

# Studio engineering

1. Read project instructions and trace the normal entry point through the changed modules. Identify the callers, persistence or data contracts, and existing tests that define behavior.
2. Implement a complete, small slice using existing boundaries. When relevant, preserve legacy data, prevent duplicate submissions, handle partial failure, and prevent late async results from overwriting a newer state.
3. Run the narrowest tests and builds that exercise the changed behavior, then exercise the integrated entry point if a runtime is available. Record the command, result, and any blocking data or environment dependency. Update project decisions only for durable contract changes.
