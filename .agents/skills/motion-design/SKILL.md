---
name: motion-design
description: Choose durations, curves and transitions for Stillwave UI with StudioMotion tokens and reduced-motion support. Use when adding or changing any animation, transition, Hero or AnimatedX widget.
---

# Motion in Stillwave

Read `docs/design/MOTION_SYSTEM.md`.

- Durations: `StudioMotion.press` 100, `state` 180, `navigation` 250, `player` 350 (maximum). Curves: `enter`, `exit`, `standard`.
- Always wrap with `motionDuration(context, ms)` so reduced motion returns zero.
- Prefer existing primitives: `Entrance`, `MotionSwitcher`, `TransportIcon`, `_PressMotion`, `AnimatedTabStack`, `_artworkHero`.
- Animate opacity/transform, not list layout. No idle loops except playing/loading indicators.
- Position-driven UI (seek, lyrics) follows the stream, not tweens.
- Tests settle: indefinite animations must stop when idle in demo mode; tab tests assume 250 ms.
