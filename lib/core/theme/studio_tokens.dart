part of '../../app/app.dart';

/// ZORA Studio: the ZORA design tokens adapted for ARIA
/// (docs/design/DESIGN_TOKENS.json, docs/design/DESIGN_SYSTEM.md).
///
/// Raw colour, size and duration values live here and in
/// `app_theme.dart` only. Widgets read the semantic roles through
/// `Theme.of(context).colorScheme`, `context.studio` and the constants below.

/// The raw palette. Use the semantic roles on [StudioColors] in widgets.
abstract final class StudioPalette {
  /// Existing demo cover colours used while the curated card samples artwork.
  static const _demoCoverSeeds = {
    'glass': Color(0xFFBED9D2),
    'after': Color(0xFFE9A079),
    'lunar': Color(0xFF24243E),
    'soft': Color(0xFFB86C4C),
    'high': Color(0xFF173C44),
    'paper': Color(0xFFB5AA86),
    'blue': Color(0xFF315479),
    'ember': Color(0xFF61372D),
    'quiet': Color(0xFF423B51),
    'salt': Color(0xFF9DB8B2),
    'distant': Color(0xFF595B40),
    'slow': Color(0xFF454041),
  };

  static Color coverSeedFallback(Song song) =>
      (song.hasBundledArtwork ? _demoCoverSeeds[song.artworkId] : null) ??
      const Color(0xFF24373B);

  // Studio Obsidian (dark).
  static const obsidianCanvas = Color(0xFF080808);
  static const obsidianSurface = Color(0xFF121212);
  static const obsidianElevated = Color(0xFF181818);
  static const obsidianInteractive = Color(0xFF242424);
  static const obsidianInteractiveHigh = Color(0xFF2E2E2E);
  static const obsidianForeground = Color(0xFFF5F5F5);
  static const obsidianSecondary = Color(0xFFA3A3A3);
  static const obsidianMuted = Color(0xFF8A8A8A);
  static const obsidianBorder = Color(0xFF292929);
  static const obsidianBorderStrong = Color(0xFF737373);

  // Studio Ivory (light).
  static const ivoryCanvas = Color(0xFFF3F4F2);
  static const ivorySurface = Color(0xFFFFFFFF);
  static const ivoryElevated = Color(0xFFFAFAFA);
  static const ivoryInteractive = Color(0xFFE9EBE8);
  static const ivoryInteractiveHigh = Color(0xFFDDE0DC);
  static const ivoryForeground = Color(0xFF161616);
  static const ivorySecondary = Color(0xFF545B55);
  static const ivoryMuted = Color(0xFF616760);
  static const ivoryBorder = Color(0xFFD8DBD6);
  static const ivoryBorderStrong = Color(0xFF828981);

  // Semantic hues. `*Text` values meet 4.5:1 on their canvas; the base hues
  // are for graphics (dots, icons, bars) only.
  // ARIA is black and white: success reads through the glyph and copy, not a
  // green, so positive is the foreground.
  static const positiveDark = Color(0xFFF5F5F5);
  static const positiveLight = Color(0xFF161616);
  static const negativeDark = Color(0xFFF08A82);
  static const negativeLight = Color(0xFFB8352E);
  static const warningDark = Color(0xFFE8B04F);
  static const warningLight = Color(0xFF8A5B00);
  static const infoDark = Color(0xFF8FB3D9);
  static const infoLight = Color(0xFF3B5B7E);

  /// The ARIA brand ink. ARIA has no brand hue: the logo is paper on ink.
  /// Also the Android widget's fallback seed, so widgets stay neutral.
  static const brand = Color(0xFF080808);

  /// The progress line of the embedded mini player, and nothing else
  /// (DESIGN_DECISIONS D17). It belongs to the page that embeds ARIA.
  static const embedProgress = Color(0xFFFF4F00);

  /// Artwork placeholder fills: a neutral tile with the wave mark on it.
  static const placeholderDark = Color(0xFF1E1E1E);
  static const placeholderLight = Color(0xFFDDE0DC);
}

/// Font families. Manrope sets editorial headings, Inter everything else,
/// Space Grotesk is the wordmark only.
abstract final class StudioFonts {
  static const display = 'Manrope';
  static const body = 'Inter';
  static const wordmark = 'SpaceGrotesk';

  /// Fallbacks for scripts the bundled faces do not cover (Bengali, CJK,
  /// Arabic…): the platform's own fonts take over glyph by glyph.
  static const fallback = <String>[
    'Noto Sans',
    'Noto Sans Bengali',
    'Roboto',
    'SF Pro Text',
    'Segoe UI',
  ];

  /// Times, durations, counts: anything aligned or updating.
  static const tabular = <ui.FontFeature>[ui.FontFeature.tabularFigures()];
}

/// The four-unit spacing rhythm.
abstract final class Space {
  static const s4 = 4.0;
  static const s8 = 8.0;
  static const s12 = 12.0;
  static const s16 = 16.0;
  static const s20 = 20.0;
  static const s24 = 24.0;
  static const s32 = 32.0;
  static const s40 = 40.0;
  static const s48 = 48.0;
  static const s64 = 64.0;
  static const s80 = 80.0;
  static const s96 = 96.0;
}

/// Corner radii.
abstract final class Radii {
  /// Tags, small art in dense rows, tooltips.
  static const compact = 8.0;

  /// Buttons, inputs, chips, menus, row press areas.
  static const control = 12.0;

  /// Cards and artwork.
  static const card = 16.0;

  /// Dialogs and expanded sheets.
  static const sheet = 24.0;
}

/// Minimum touch target.
const studioMinTarget = 48.0;

/// Studio motion durations in milliseconds. Pass them to [motionDuration],
/// which collapses them to zero under reduced motion.
abstract final class StudioMotion {
  /// Press and hover feedback.
  static const press = 100;

  /// Component state changes: toggles, switchers, selection.
  static const state = 180;

  /// Navigation: tab and route moves, sheets.
  static const navigation = 250;

  /// The larger player transitions (mini player to full player, artwork).
  static const player = 350;

  /// Elements arriving (tokens.json motion.enter).
  static const enter = Cubic(0, 0, .2, 1);

  /// Elements leaving (motion.exit).
  static const exit = Cubic(.4, 0, 1, 1);

  /// Relocation and resizing (motion.standard).
  static const standard = Cubic(.4, 0, .2, 1);
}

/// Semantic colours the Material [ColorScheme] has no slot for.
@immutable
class StudioColors extends ThemeExtension<StudioColors> {
  const StudioColors({
    required this.canvas,
    required this.surface,
    required this.surfaceElevated,
    required this.surfaceInteractive,
    required this.foreground,
    required this.foregroundSecondary,
    required this.foregroundMuted,
    required this.border,
    required this.borderStrong,
    required this.action,
    required this.onAction,
    required this.positive,
    required this.negative,
    required this.warning,
    required this.info,
    required this.scrim,
    required this.placeholder,
    this.ambient,
    this.artworkAmbience = true,
  });

  final Color canvas,
      surface,
      surfaceElevated,
      surfaceInteractive,
      foreground,
      foregroundSecondary,
      foregroundMuted,
      border,
      borderStrong,
      action,
      onAction,
      positive,
      negative,
      warning,
      info,
      scrim,
      placeholder;

  /// The colour drawn from the current artwork, or null when artwork
  /// ambience is off. Ambient surfaces only (player, collection headers);
  /// never text or the app shell.
  final Color? ambient;

  /// Whether artwork may tint ambient surfaces (the "Track colours"
  /// preference). Off, every surface is the monochrome canvas.
  final bool artworkAmbience;

  static const obsidian = StudioColors(
    canvas: StudioPalette.obsidianCanvas,
    surface: StudioPalette.obsidianSurface,
    surfaceElevated: StudioPalette.obsidianElevated,
    surfaceInteractive: StudioPalette.obsidianInteractive,
    foreground: StudioPalette.obsidianForeground,
    foregroundSecondary: StudioPalette.obsidianSecondary,
    foregroundMuted: StudioPalette.obsidianMuted,
    border: StudioPalette.obsidianBorder,
    borderStrong: StudioPalette.obsidianBorderStrong,
    action: StudioPalette.obsidianForeground,
    onAction: StudioPalette.obsidianCanvas,
    positive: StudioPalette.positiveDark,
    negative: StudioPalette.negativeDark,
    warning: StudioPalette.warningDark,
    info: StudioPalette.infoDark,
    scrim: Color(0x9E000000),
    placeholder: StudioPalette.placeholderDark,
  );

  static const ivory = StudioColors(
    canvas: StudioPalette.ivoryCanvas,
    surface: StudioPalette.ivorySurface,
    surfaceElevated: StudioPalette.ivoryElevated,
    surfaceInteractive: StudioPalette.ivoryInteractive,
    foreground: StudioPalette.ivoryForeground,
    foregroundSecondary: StudioPalette.ivorySecondary,
    foregroundMuted: StudioPalette.ivoryMuted,
    border: StudioPalette.ivoryBorder,
    borderStrong: StudioPalette.ivoryBorderStrong,
    action: StudioPalette.ivoryForeground,
    onAction: StudioPalette.ivorySurface,
    positive: StudioPalette.positiveLight,
    negative: StudioPalette.negativeLight,
    warning: StudioPalette.warningLight,
    info: StudioPalette.infoLight,
    scrim: Color(0x66161616),
    placeholder: StudioPalette.placeholderLight,
  );

  static StudioColors of(BuildContext context) =>
      Theme.of(context).extension<StudioColors>() ??
      (Theme.of(context).brightness == Brightness.dark ? obsidian : ivory);

  @override
  StudioColors copyWith({Color? ambient, bool? artworkAmbience}) =>
      StudioColors(
        canvas: canvas,
        surface: surface,
        surfaceElevated: surfaceElevated,
        surfaceInteractive: surfaceInteractive,
        foreground: foreground,
        foregroundSecondary: foregroundSecondary,
        foregroundMuted: foregroundMuted,
        border: border,
        borderStrong: borderStrong,
        action: action,
        onAction: onAction,
        positive: positive,
        negative: negative,
        warning: warning,
        info: info,
        scrim: scrim,
        placeholder: placeholder,
        ambient: ambient ?? this.ambient,
        artworkAmbience: artworkAmbience ?? this.artworkAmbience,
      );

  @override
  StudioColors lerp(StudioColors? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return StudioColors(
      canvas: l(canvas, other.canvas),
      surface: l(surface, other.surface),
      surfaceElevated: l(surfaceElevated, other.surfaceElevated),
      surfaceInteractive: l(surfaceInteractive, other.surfaceInteractive),
      foreground: l(foreground, other.foreground),
      foregroundSecondary: l(foregroundSecondary, other.foregroundSecondary),
      foregroundMuted: l(foregroundMuted, other.foregroundMuted),
      border: l(border, other.border),
      borderStrong: l(borderStrong, other.borderStrong),
      action: l(action, other.action),
      onAction: l(onAction, other.onAction),
      positive: l(positive, other.positive),
      negative: l(negative, other.negative),
      warning: l(warning, other.warning),
      info: l(info, other.info),
      scrim: l(scrim, other.scrim),
      placeholder: l(placeholder, other.placeholder),
      ambient: Color.lerp(ambient, other.ambient, t),
      artworkAmbience: t < .5 ? artworkAmbience : other.artworkAmbience,
    );
  }
}

extension StudioThemeContext on BuildContext {
  /// The Studio semantic colours of the current theme.
  StudioColors get studio => StudioColors.of(this);
}

/// The Material scheme for a Studio palette: monochrome actions, tonal
/// surfaces, semantic error. Artwork never changes it.
ColorScheme studioColorScheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final c = dark ? StudioColors.obsidian : StudioColors.ivory;
  return ColorScheme(
    brightness: brightness,
    primary: c.action,
    onPrimary: c.onAction,
    primaryContainer: c.surfaceInteractive,
    onPrimaryContainer: c.foreground,
    secondary: c.foregroundSecondary,
    onSecondary: c.canvas,
    secondaryContainer: c.surfaceInteractive,
    onSecondaryContainer: c.foreground,
    tertiary: c.foregroundSecondary,
    onTertiary: c.canvas,
    tertiaryContainer: c.surfaceInteractive,
    onTertiaryContainer: c.foreground,
    error: c.negative,
    onError: c.canvas,
    errorContainer: dark ? const Color(0xFF3A1714) : const Color(0xFFF7DEDB),
    onErrorContainer: dark ? const Color(0xFFFFD9D5) : const Color(0xFF5C1712),
    surface: c.canvas,
    onSurface: c.foreground,
    onSurfaceVariant: c.foregroundSecondary,
    surfaceDim: c.canvas,
    surfaceBright: c.surfaceInteractive,
    surfaceContainerLowest: dark ? c.canvas : c.surface,
    surfaceContainerLow: c.surface,
    surfaceContainer: c.surfaceElevated,
    surfaceContainerHigh: c.surfaceInteractive,
    surfaceContainerHighest: dark
        ? StudioPalette.obsidianInteractiveHigh
        : StudioPalette.ivoryInteractiveHigh,
    outline: c.borderStrong,
    outlineVariant: c.border,
    shadow: const Color(0xFF000000),
    scrim: c.scrim,
    inverseSurface: c.foreground,
    onInverseSurface: c.canvas,
    inversePrimary: c.canvas,
    surfaceTint: Colors.transparent,
  );
}

/// Status and navigation bar styling for the current theme: transparent
/// bars with icons that contrast with the canvas.
SystemUiOverlayStyle studioOverlayStyle(BuildContext context) =>
    (Theme.of(context).brightness == Brightness.dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark)
        .copyWith(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarContrastEnforced: false,
    );
