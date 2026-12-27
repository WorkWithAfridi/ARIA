# Platform mappings

Generate the relevant representation with the [setup guide](setup.md). These outputs are token definitions. Integrate them through the application's existing theme and component primitives.

| Stack | Generated file | Integration |
| --- | --- | --- |
| Web | `studio.css` | Import once. Consume `--color-canvas`, `--color-text`, `--space-4`, `--radius-control` and other roles from shared styles. Set root `data-theme="light"` or `"dark"` for explicit preference and remove it for system mode. Use rem-based type variables, native labels and `:focus-visible`. Motion that uses the duration variables respects reduced motion. |
| Tailwind v4 | `studio.tailwind.css` | Import after Tailwind. Use semantic utilities such as `bg-canvas text-text-secondary rounded-card`. The explicit dark variant uses `data-theme="dark"`. Semantic color utilities also follow the system preference. |
| Flutter | `studio_tokens.dart` | Map the palette to `ThemeData` / `ColorScheme`, place supplemental roles in a `ThemeExtension`, and adapt the type scale into `TextTheme`. Register licensed fonts in `pubspec.yaml`. Use system text scaling and `MediaQuery.disableAnimationsOf(context)` in animated primitives. |
| Compose / KMP | `StudioTokens.kt` | Map colors and shapes into Material 3 and provide custom roles through composition locals. Bundle the licensed font resources and apply the scale in sp. Respect platform animation preferences in app-defined transitions. |
| SwiftUI on iOS or macOS | `StudioTokens.swift` | Use dynamic semantic colors and font roles with Dynamic Type relative styles. Use the system accessibility reduce-motion environment for custom animations and test keyboard focus on macOS. |
| Design tools and other stacks | `tokens.dtcg.json` or `tokens.json` | Map the two theme groups and shared roles into the destination. Check the importing tool's supported token format and verify units, aliases, alpha and type scale after import. |

For all targets keep semantic role names stable, preserve font license notices, and document additional roles in the project decision log. Generate from the canonical product JSON whenever values change.

## Keep native components monochrome

- **Web and Tailwind:** Map text, boundaries, state surfaces, and focus outlines to ZORA tokens. Set the document accent for native form controls from `primary` and check the resulting checked and focus states. Honor OS forced-color settings for accessibility.
- **Flutter:** Provide explicit error, container, selection, and focus roles. Check the Material defaults that remain after mapping and keep artwork out of color scheme generation.
- **Compose:** Map error/on-error, inverse, outline, and all surface-container roles. Use ZORA palettes for app appearance and make system bars and widget fallback roles follow the same theme when the app owns them.
- **SwiftUI:** Apply a monochrome tint to app-owned controls, supply explicit semantic status roles, and check UIKit/AppKit-backed controls in both appearances. Preserve system accessibility appearance overrides.
- **Design tools:** Keep grayscale roles in both modes. Pair state variants with visible labels, filled or outlined glyphs, and patterns as appropriate.

Interchange specification: [DTCG Format Module 2025.10](https://www.designtokens.org/tr/2025.10/format/).
