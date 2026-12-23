# Accessibility

Target: WCAG 2.2 AA on every screen, both themes, phone and desktop.

## Contrast (computed, WCAG relative luminance)

Text needs 4.5:1 (3:1 at ≥24 px or ≥19 px bold); non-text UI (borders of
inputs, focus rings, icons that carry meaning, progress) needs 3:1.

### Studio Obsidian (dark)

| Foreground | on canvas #080808 | on surface #121212 | on elevated #181818 | on interactive #242424 |
| --- | --- | --- | --- | --- |
| foreground #F5F5F5 | 18.4 | 17.2 | 16.3 | 14.2 |
| secondary #A3A3A3 | 7.9 | 7.4 | 7.0 | 6.2 |
| muted #8A8A8A | 5.8 | 5.4 | 5.1 | 4.5 |
| borderStrong #737373 (non-text) | 4.2 | 4.0 | 3.7 | 3.3 |

### Studio Ivory (light)

| Foreground | on canvas #F3F4F2 | on surface #FFFFFF | on elevated #FAFAFA | on interactive #E9EBE8 |
| --- | --- | --- | --- | --- |
| foreground #161616 | 16.4 | 18.1 | 17.3 | 15.1 |
| secondary #545B55 | 6.3 | 7.0 | 6.7 | 5.8 |
| muted #616760 | 5.3 | 5.8 | 5.6 | 4.8 |
| borderStrong #828981 (non-text) | 3.3 | 3.6 | 3.4 | 3.0 |

Action buttons are foreground-on-canvas inverted (ink #F5F5F5 with #080808
label, or #161616 with white label): ≥16:1.

| Semantic (dark / light) | canvas | surface | elevated | interactive |
| --- | --- | --- | --- | --- |
| positive #70D991 / #1A7F45 | 11.5 / 4.6 | 10.7 / 5.0 | 10.2 / 4.8 | 8.9 / **4.2** |
| negative #F08A82 / #B8352E | 8.3 / 5.3 | 7.7 / 5.9 | 7.3 / 5.6 | 6.4 / 4.9 |
| warning #E8B04F / #8A5B00 | 10.3 / 5.3 | 9.6 / 5.9 | 9.1 / 5.6 | 7.9 / 4.9 |
| info #8FB3D9 / #3B5B7E | 9.2 / 6.4 | 8.6 / 7.0 | 8.1 / 6.7 | 7.1 / 5.9 |

Semantic hues are used for text only where they pass on the surface they sit
on; light positive measured 4.2:1 on interactive, so positive text never sits
on the interactive surface (use an icon + foreground text there). Error
subtitles in rows use `negative` on canvas/surface, which passes in both themes.

`borderSubtle` (#292929 / #D8DBD6) is decorative only (card outlines,
dividers); controls that need a visible boundary use `borderStrong` or a fill.

Artwork-coloured surfaces (player backdrop, collection headers, curated card)
are always under a canvas gradient or blended ≥80 % with the surface, and text
on them uses `foreground`/`foregroundSecondary`. Album art itself is content,
not text background.

## Focus and keyboard

- Pointer platforms: 2 dp foreground focus ring (`FocusThemeData` through
  component themes), hover 8 %, focus 16 % overlays.
- Focus colour is `foreground` instead of the canonical forest green (D3),
  keeping the shell monochrome; it measures ≥14:1 on every surface.
- Keyboard shortcuts and focus traversal: [DESKTOP_UI.md](../DESKTOP_UI.md);
  covered by `accessibility_test` and `desktop_*` tests.
- TV/D-pad: focus ring is the only selection cue, never hover.

## Targets

48 dp minimum on touch (`studioMinTarget`), including row play buttons and
header icons. Compact desktop uses 32 dp pointer targets per
[DESKTOP_COMPACT.md](../DESKTOP_COMPACT.md).

## Screen readers

- Icon buttons have tooltips (which become labels): "Play <title>", "Pause",
  "Like", "More options", "Shuffle", "Repeat".
- Selected states use `isSelected`/`selected` semantics plus a visual change
  that is not colour alone (filled glyph, dot, weight, check).
- Current track in a list: waveform glyph + weight + surface fill.
- Images: artwork is decorative when the title is adjacent; placeholders are
  excluded from semantics.

## Text scaling

Layouts are tested at 1.6× text (`playback_dock_test`) and large-text sizes
(`accessibility_test` at 320×568 and 1200×800). Titles wrap to two lines;
metadata ellipsizes; nothing essential is clipped.

## Reduced motion

`motionDuration` returns zero when `MediaQuery.disableAnimations` is set; see
[MOTION_SYSTEM.md](MOTION_SYSTEM.md).

## Known gaps

- No automated contrast test yet; values above are computed from the token
  table.
- Screen reader behaviour was checked through semantics in widget tests,
  not with TalkBack/VoiceOver on a device.
