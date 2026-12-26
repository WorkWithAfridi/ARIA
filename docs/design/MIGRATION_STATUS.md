# Studio migration status

Status of the move to ARIA Studio (Afridi Studio baseline). Update this
file when a screen changes state or a check is run.

Last updated: 2026-12-23, branch `feat/macos`.

## Summary

| Area | Status |
| --- | --- |
| Tokens, theme adapter, fonts (Inter bundled) | Done |
| Shared components | Done (see [COMPONENT_CATALOG.md](COMPONENT_CATALOG.md)) |
| Screens | All inventoried screens migrated or inheriting the theme (see [SCREEN_INVENTORY.md](SCREEN_INVENTORY.md)) |
| Motion tokens | Done; all literals mapped |
| Desktop compact | Colours/fonts/states migrated; sizes unchanged (D12) |
| Governance docs | Done (this folder, `.agents/skills/`) |
| Device runtime verification | **Not done** (see below) |

## Verification log (2026-12-23)

| Check | Result |
| --- | --- |
| `flutter analyze lib` | No issues |
| `dart format` on changed files | Clean |
| `flutter test` (full suite) | 459 pass, 3 skipped, 57 fail. 41 failures are identical to the pre-migration baseline at `8779326`; the other 16 are `screen_audit_test.dart`, which failed at baseline in `setUpAll` (Inter asset missing) and now runs but trips the same "Timer still pending after dispose" invariant it hits on the baseline commit once fonts are registered. No new overflow or exception was reported. |
| Screen audit captures (`--dart-define=CAPTURE_UI=true`) | Generated for six sizes × two themes; phone and desktop captures reviewed against before captures from the baseline commit |
| Contrast | Computed for every token pair ([ACCESSIBILITY.md](ACCESSIBILITY.md)) |
| Android build / device | Not run |
| macOS / Windows build or runtime | Not run |
| Integration tests (`integration_test/`) | Not run (need a device) |

### Pre-existing failures (unchanged by the migration)

At baseline `8779326` and now: `accessibility_test` (3), `collection_design_test`
(3), `cubit_motion_test` (1), `eq_pipeline_test` automatic headroom (1),
`equalizer_test` (1), `home_browse_test` (2), `home_personalization_test` (2),
`library_test` (2), `mini_player_gestures_test` (6), `playback_dock_test` (12),
`quick_picks_test` (2), `remote_artwork_test` (2), `state_test` (2),
`widget_test` (2). Most share the pending-timer invariant in demo mode.

## Onboarding revision (2026-12-26)

| Check | Result |
| --- | --- |
| Demo covers | Redrawn in ink, paper and greys by `tool/demo_covers.py` (D13) |
| Welcome capture (`--dart-define=CAPTURE_UI=true`, phone, both themes) | Reviewed: monochrome wall, three current lines |
| Taste step (temporary capture with a fake chart, both themes) | Reviewed: plain canvas, Trending worldwide / Top in ‹country› chips, initials for missing portraits, footer side by side at 390 dp and stacked at 320 dp with 1.6× text |
| `onboarding_test`, `cubit_motion_test` intro tests | Pass |
| Device | Not run |

## Floating mini player (2026-12-26)

| Check | Result |
| --- | --- |
| Phone capture, Home scrolled, both themes (temporary widget-test capture) | Reviewed: 4-tab bar, glass player 8 dp above it with the page showing through, record cover, title beside the record |
| `playback_dock_test`, `mini_player_gestures_test` tab-bar cases | Pass (were failing since the record slot replaced the mini player) |
| Full `flutter test` | No new failures against the baseline |
| Device | Not run |

## Edge-to-edge rows (2026-12-26, D14)

| Check | Result |
| --- | --- |
| `edge_to_edge_test`: Home, Search, Library as Android and iOS (320, 390, 673 dp) and Windows and macOS (1440 × 900, 1000 × 700); the Equalizer on a phone | Pass: every sideways row spans the content area, the frame's gutter (16, or 24 on the compact desktop) inside it, section titles on the gutter |
| Compact desktop capture, Home (Windows features, 1440 × 900) | Reviewed: titles and the Made for you row on the 24 dp gutter, no extra frame padding |
| Phone captures, Home at rest and scrolled, Search, Library (dark) | Reviewed: first card on the gutter, next one peeking at the right edge, scrolled cards leave at the screen edge |
| Full `flutter test` | No new failures against the baseline |
| Device | Not run |

## Studio dialogs (2026-12-26, D15)

| Check | Result |
| --- | --- |
| `app_dialog_test`: confirm returns true/false, frame and route semantics, phone actions side by side, stacking at 1.6× text, long list without overflow | Pass |
| `equalizer_test` small screen with large text (320 × 700): Save preset dialog | Pass: header and field scroll, actions stay pinned |
| `desktop_compact_test`, `library_test`, `artist_picker_test` | Pass, apart from the existing baseline failures |
| Captures of the confirm, name and picker dialogs, both themes | Reviewed |
| `grep` for `showDialog`, `AlertDialog`, `SimpleDialog` outside `app_dialog.dart` | None |
| Full `flutter test` | No new failures against the baseline |
| Device | Not run |

## TV interface (2026-12-26, docs/TV.md T1–T7)

| Check | Result |
| --- | --- |
| `tv_shell_test` (21 tests at 1920 × 1080, 2×): shell choice, rail, Back chain, shelves, collections, player, panels, settings, Explore, EQ, onboarding, Send from phone | Pass |
| Reachability (breadth-first over arrow keys) on Home, Search, Library, Settings, a collection and the player | Pass: every activatable control is reachable |
| `tv_focus_test`, `tv_form_factor_test`, `phone_relay_test` | Pass |
| Raw colours | Only the QR code and its plate (scanners need black on white) |
| Device | Not run: Google TV emulator and a low-end box are pending (TV.md §10) |

## Runtime verification

"Audit" in the inventory means rendered by the widget-test harness at
device sizes, which uses the real widgets, theme and fonts but test image
loading (remote artwork may appear as placeholders in captures). It is not a
device run. No screen is marked as verified on a real device.

## Deferred

- Fix the demo-mode pending-timer invariant so the screen audit and the
  baseline failures pass.
- Run on an Android device (both themes, TalkBack, 200 % text, reduced
  motion) and record results here.
- macOS/Windows runtime check of the compact desktop with Studio colours.
- Automated contrast test over `StudioColors`.
- Explore and the equalizer painters use theme roles but were not redesigned.
- Android home screen widget layouts (native XML) still use their own
  colours.
- `UpdatesPage` is not in the screen audit (needs an update service).
