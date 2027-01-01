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
| `RevealScope` + `Reveal(index)` / `revealed(children)` | Opening cascade: fade + 14 dp rise, 180 ms after 28 ms × index (capped at 6, so ≤ 348 ms). Only items built within 420 ms of the scope opening (or of its `epoch` changing) play; rows scrolled into view later appear at once. The scope reads reduced motion where it sits |
| `ScrollParallax` | Scroll-linked header: drifts at 0.35× the scroll, shrinks to 94 % and fades to 35 % over 320 px. Follows the scroll position; off under reduced motion |
| `PressScale` | 0.98 scale while an `InkWell` is held (via `onHighlightChanged`); off on compact desktop |
| `MotionSwitcher` | Cross-fade keyed content (titles, results) |
| `TransportIcon` | Play/pause morph |
| `_PressMotion` | 0.965 scale on press (100 ms), release 180 ms; off on compact desktop |
| `AnimatedTabStack` | Tab switch, shared axis, 250 ms: pages travel 18 % of the width (12 % of the height on the vertical axis); the old page fades out by 40 %, the new one fades in from 15 % |
| `_DetailRoute` (`openScreen`) | Push: the page fades in (first 70 %) and slides 8 % from the trailing edge on a phone (2.5 % on desktop). The page underneath recedes 6 % toward the leading edge and dims to 60 % (phones only). The tab shell gets this through `delegatedTransition`; the player route leaves the page under it still |
| `_artworkHero` | Shared artwork between card, mini player and player |
| `WaveMark` | Brand mark; static unless playing |

## Mapping applied in the migration

Existing literals were mapped by ceiling: ≤120 ms → press, ≤200 → state,
≤280 → navigation, longer → player. `Curves.easeInOutCubic(Emphasized)` →
`standard`, `easeOutCubic` → `enter`, `easeInCubic` → `exit`. The theme
animation uses `player` + `standard`.

## Where the cascade runs

| Screen | Scope | Replays on |
| --- | --- | --- |
| Home | Above Home's `disableAnimations` override | Never (first open only) |
| Search | Results below the field and chips | New submitted results, category, back to idle; not typing or paging |
| Library | Collections below the toolbar, field and filters | Filter, layout, sort; not the query |
| Collection, album, artist | Rows under the header (the header uses `ScrollParallax`) | Tracks arriving from the provider |
| Settings | Its sections | Never |
| Player (phone) | Titles, lyrics preview, controls, Up next (the cover is a Hero) | First build |

Pages that cascade pass `animateEntrance: false` to `Page`, so the content
does not get two rises.

## Rules

- Animate opacity and transform; avoid animating layout of long lists.
- Playback progress, seek and lyrics follow the position stream, not
  animations.
- Do not loop animations except the playing indicator and loading.
- Reduced motion: no slides, scales or staggers; state changes are instant;
  progress still updates.
- Tests that settle must finish: avoid indefinite animations in demo mode
  unless they stop when the widget is idle.
