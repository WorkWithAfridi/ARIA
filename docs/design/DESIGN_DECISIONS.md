# Design decisions

Product-level choices layered on the ZORA baseline
(`.agents/skills/zora-studio`, the `zora-studio` skill). Each records what, why and
the consequence. New overrides get the next number and a line in
[DESIGN_TOKENS.json](DESIGN_TOKENS.json) `overrides`.

## D1 — Adopt ZORA as the design system (2026-12)

ARIA moves from the expressive "monochrome glass" style (artwork-seeded
Material colour, neon green accent, blur, expressive silhouettes) to Studio:
monochrome semantic tokens, Manrope + Inter, 4-unit spacing, 8/12/16/24
radii, 100–350 ms motion. **Why:** consistency across screens and platforms,
predictable contrast, quieter shell that lets artwork lead. **Consequence:**
one theme adapter (`ariaTheme`) and `StudioColors`; screens use roles,
never raw colours.

## D2 — Studio Obsidian / Studio Ivory palettes

Dark canvas #080808 (true near-black for OLED and artwork contrast) and light
canvas #F3F4F2 with a surface ladder per [DESIGN_SYSTEM.md](DESIGN_SYSTEM.md)
§2. Dark `borderStrong` lifted to #737373 so it reaches 3:1 on interactive
surfaces. **Why:** music listening is dark-first; Ivory keeps the warm
neutral of the canonical light theme.

## D3 — Focus colour is foreground, not forest

The Afridi Studio 1.0 baseline used a forest green focus. ARIA uses the
theme's foreground with a 2 dp ring, which ZORA 2.x has since adopted as its
baseline, so this is no longer an override. **Why:** the shell is strictly monochrome and
artwork supplies colour; foreground reaches ≥14:1 everywhere.

## D4 — Artwork never reseeds the colour scheme; "Artwork ambience" preference

The `ColorScheme` is always monochrome. The artwork palette only feeds
`StudioColors.ambient` and `TrackBackdrop`, shown in Now Playing,
album/playlist/mix headers (from the collection's own cover) and Explore. The
setting formerly called "Dynamic track colors" is now **Artwork ambience**; it
keeps the persisted `dynamicTheme` key so old snapshots still load. When off,
these surfaces render on canvas. **Why:** controls keep stable, predictable
colour and contrast; artwork stays the hero.

## D5 — Shell is monochrome; backdrop policy

Tabs (Home, Search, Library, Settings) render on canvas, not on a blurred
artwork backdrop. The Home curated card blends 20 % artwork colour into the
surface. Quick picks and genre tiles are neutral surfaces (genre tiles keep a
4 dp provider-colour marker for recognition). **Why:** artwork-tinted shells
made contrast unpredictable and every screen look like the player.

## D6 — ARIA is black and white

The app was renamed from Stillwave to ARIA (2026-12-24) and the neon green
(#C4F000) was retired. The logo is a geometric lowercase *a* (a ring and a
stem), paper #F5F5F5 on ink #080808, or ink on paper in the light theme
(`assets/brand/aria-icon*.png`, drawn by `tool/brand_icons.py`).
`StudioPalette.brand` is the ink and is only the Android widget's fallback
seed (`defaultThemeSeedColor`), so widgets stay neutral. The semantic
*positive* role is the foreground: success reads through glyphs and copy.
Primary actions are ink (foreground fill, canvas label). **Why:** one
monochrome identity across the logo, the shell and the widgets.

## D7 — Retire expressive silhouettes

Collection artwork uses rounded squares (8/12/16 by size) and circles for
artists. The previous scalloped/blob clippers are removed.

## D8 — Mini player floats as frosted glass (revised 2026-12-26)

On phones the mini player floats 8 dp above the bottom bar, over the page:
the page scrolls under it and its lists pad by `DockClearance` so the last
row clears it. The surface is the elevated role at 72 % opacity on a 24σ
backdrop blur, with the subtle border, 16 radius and the app's one soft
shadow. The cover turns as a record (`SpinningRecordIcon`) while it plays.
It is 64 dp tall and clamps text to 1.3× like the bar. **Why:** the product
wants the player back on every phone screen as a floating, translucent
surface instead of a record slot in the bar. The blur is limited to this one
64 dp strip; the earlier objection (cost, legibility) is handled by keeping
the 72 % fill under the text. Wide and desktop layouts are unchanged: the
rail record and the desktop now playing bar.

## D9 — Pressed veil only on touch

Pointer platforms get hover/focus overlays and no pressed veil (a click flash
reads as lag); touch keeps a 10 % pressed veil and press scale.

## D10 — Filled selected navigation glyphs

Phosphor light is the base set; selected navigation and toggled states use the
fill variant (`house-fill`, `music-notes-fill`, `bookmark-simple-fill`,
`sparkle-fill`) or bold (`magnifying-glass-bold`) so selection is not colour
alone. SVGs are Phosphor core 2.1.1 in `assets/icons/phosphor/light/`.

## D11 — Tab transitions at navigation speed

`AnimatedTabStack` uses 250 ms (navigation), not the 350 ms player duration,
to keep tab switches responsive.

## D12 — Desktop compact scale stays

The `desktopCompact` scale (DESKTOP_COMPACT.md) keeps its sizes and radii;
Studio supplies its colours, fonts and states. **Why:** a density change on
desktop is a separate product decision.

## D13 — Monochrome demo covers; onboarding wall on the welcome only

The 12 bundled covers (`assets/artwork`, drawn by `tool/demo_covers.py`)
are ink, paper and neutral greys with one geometric motif each, full-bleed
and without text. They replace the first Stillwave set (flat colour
shapes with baked-in titles). Onboarding shows the cover wall behind the
welcome step only; the artist picker and the building state sit on the
canvas. **Why:** a blurred colour wall tinted a black-and-white app (D5,
D6) and lowered the contrast of the artist names. Demo song `color`
values stay as data.

## D14 — Sideways rows run edge to edge

Shelves, carousels and chip rows span the whole page width; the 16 dp
gutter is padding inside their scroll view, so it scrolls away with the
cards. Before, every page padded its whole scroll view, so a row was a
window inset by the gutter and cards were sliced at an invisible line 16 dp
from each edge. Pages now pad only top and bottom, provide the gutter with
`PageGutter`, and run their children through `guttered`; ordinary blocks
take it as padding and `EdgeToEdge` widgets take it inside the scroll
(`lib/presentation/widgets/page_gutter.dart`). **Why:** the owner flagged
the cut cards on Home. The row cannot simply overflow a padded page,
because Flutter delivers a touch only inside every ancestor's box, so a
swipe starting in the gutter would be lost.

## D15 — One Studio dialog; destructive is a glyph, not a red button

Every dialog is `AppDialog` (`lib/presentation/widgets/app_dialog.dart`):
badge, Manrope title, message, content, actions, on the elevated surface
with a border. `AlertDialog` and the compact-only `DesktopDialog` are gone.
On a phone the actions are equal-width buttons side by side (Cancel tonal,
the action ink), stacked when large text no longer fits them; the compact
desktop keeps them right-aligned. A destructive confirm keeps the ink
button and marks danger with the `negative` glyph in the badge and a label
that names the action. **Why:** the owner asked for dialogs that follow the
studio system instead of generic Material ones. ARIA has no brand hue, and
a red filled button would be the loudest colour in the app; text buttons
under a left-aligned title were small targets on phones.

## D16 — The notch player is always black, in both themes (2026-12)

The macOS notch player (docs/MACOS_NOTCH.md) is drawn natively, outside the
Flutter theme. Its shape is pure `#000000` with the Obsidian roles inside,
whichever theme the app uses. Controls follow the usual rules: one ink play
circle, Phosphor light glyphs, a dot under shuffle, repeat and like when on,
32 pt targets from the compact desktop scale. **Why:** the shape has to
blend into the camera housing, which is black; an Ivory island would look
like a hole cut around it. **Consequence:** `macos/Runner/Notch/StudioStyle.swift`
copies the Obsidian, spacing, radius and motion tokens, and
`test/notch_tokens_test.dart` fails if the copy drifts.

## D17 — The embedded mini player has an orange progress line (2027-01)

Inside the owner's portfolio (docs/WEB_EMBED.md) ARIA draws a 72 px strip:
square edges, no shadow, black, white and grey, with a 2 px progress line in
`StudioPalette.embedProgress` (`#FF4F00`). **Why:** the strip belongs to the
page around it, whose accent is that orange; the page also adds the corners and
shadow. **Consequence:** the colour is used in `EmbedMiniPlayer` and nowhere
else. Artwork keeps its own colours.
