# Motion system

Motion explains change: what appeared, where it came from, what state a
control is in. It never decorates idle screens.

## Tokens (`StudioMotion`, `lib/core/theme/studio_tokens.dart`)

| Token | Duration | Use |
| --- | --- | --- |
| `press` | 100 ms | Press scale/veil, chip select, small toggles |
| `state` | 180 ms | Hover, focus, selection, cross-fades, list stagger base |
| `navigation` | 250 ms | Tab switches, page push, Hero, sheet |
| `player` | 350 ms | Player expand/collapse, theme change (maximum) |

| Curve | Cubic | Use |
| --- | --- | --- |
| `enter` | (0, 0, .2, 1) | Things arriving |
| `exit` | (.4, 0, 1, 1) | Things leaving |
| `standard` | (.4, 0, .2, 1) | Moving/resizing on screen |

Nothing runs longer than 350 ms. Use `motionDuration(context, d)`, which
returns `Duration.zero` when the platform asks for reduced motion
(`MediaQuery.disableAnimations`).

## Primitives (`lib/core/motion/app_motion.dart`)

| Primitive | Behaviour |
| --- | --- |
| `Entrance(order)` | Fade + 8 dp rise, 180 ms + 20 ms × (order mod 5); first build only |
| `MotionSwitcher` | Cross-fade keyed content (titles, results) |
| `TransportIcon` | Play/pause morph |
| `_PressMotion` | 0.965 scale on press (100 ms), release 180 ms; off on compact desktop |
| `AnimatedTabStack` | Tab switch: pages slide across (horizontal) or up (vertical axis), 250 ms |
| `_artworkHero` | Shared artwork between card, mini player and player |
| `WaveMark` | Brand mark; static unless playing |

## Mapping applied in the migration

Existing literals were mapped by ceiling: ≤120 ms → press, ≤200 → state,
≤280 → navigation, longer → player. `Curves.easeInOutCubic(Emphasized)` →
`standard`, `easeOutCubic` → `enter`, `easeInCubic` → `exit`. The theme
animation uses `player` + `standard`.

## Rules

- Animate opacity and transform; avoid animating layout of long lists.
- Playback progress, seek and lyrics follow the position stream, not
  animations.
- Do not loop animations except the playing indicator and loading.
- Reduced motion: no slides, scales or staggers; state changes are instant;
  progress still updates.
- Tests that settle must finish: avoid indefinite animations in demo mode
  unless they stop when the widget is idle.
