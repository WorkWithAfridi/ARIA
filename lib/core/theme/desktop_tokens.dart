part of '../../app/app.dart';

/// The size and shape values of the compact desktop scale
/// (docs/DESKTOP_COMPACT.md §3).
///
/// There are three sets: [phone] (what Android ships; every shared widget
/// falls back to it), [compact] (the Windows shell with a mouse) and
/// [comfortable] (the same shell when the last input was a finger, which
/// restores touch-sized rows and targets).
///
/// Shared widgets read `DesktopTokens.of(context)`. With the
/// [Feature.desktopCompact] flag off it always returns [phone], so one code
/// path serves both layouts.
@immutable
class DesktopTokens extends ThemeExtension<DesktopTokens> {
  const DesktopTokens({
    required this.gutter,
    required this.sectionGap,
    required this.headingGap,
    required this.gridGap,
    required this.topBarHeight,
    required this.barHeight,
    required this.railWidth,
    required this.panelWidth,
    required this.rowHeight,
    required this.rowArt,
    required this.iconSize,
    required this.navIconSize,
    required this.iconButton,
    required this.buttonHeight,
    required this.smallButtonHeight,
    required this.chipHeight,
    required this.inputHeight,
    required this.controlRadius,
    required this.rowRadius,
    required this.smallArtRadius,
    required this.cardArtRadius,
    required this.heroArtRadius,
    required this.pageTitle,
    required this.sectionTitle,
    required this.rowTitle,
    required this.body,
    required this.secondary,
    required this.meta,
  });

  /// Page gutter, section rhythm and grid gap.
  final double gutter, sectionGap, headingGap, gridGap;

  /// Shell chrome.
  final double topBarHeight, barHeight, railWidth, panelWidth;

  /// Song row height and its artwork size.
  final double rowHeight, rowArt;

  /// Icons inside buttons and rows, rail and transport icons, and the icon
  /// button target.
  final double iconSize, navIconSize, iconButton;

  /// Primary button, secondary and text button, chip and input heights.
  final double buttonHeight, smallButtonHeight, chipHeight, inputHeight;

  /// Corner radii: controls, row hover fill, small art (rows), card art and
  /// hero art.
  final double controlRadius,
      rowRadius,
      smallArtRadius,
      cardArtRadius,
      heroArtRadius;

  /// Font sizes: page title, section heading, row title, body, secondary
  /// text and meta (times, axis labels, table headers).
  final double pageTitle, sectionTitle, rowTitle, body, secondary, meta;

  /// What a phone gets: the values the app has always used.
  static const phone = DesktopTokens(
    gutter: 16,
    sectionGap: 16,
    headingGap: 8,
    gridGap: 12,
    topBarHeight: 52,
    barHeight: 88,
    railWidth: 80,
    panelWidth: 360,
    rowHeight: 82,
    rowArt: 64,
    iconSize: 20,
    navIconSize: 24,
    iconButton: 48,
    buttonHeight: 44,
    smallButtonHeight: 44,
    chipHeight: 36,
    inputHeight: 48,
    controlRadius: 12,
    rowRadius: 16,
    smallArtRadius: artworkCornerRadius,
    cardArtRadius: artworkCornerRadius,
    heroArtRadius: artworkCornerRadius,
    pageTitle: 28,
    sectionTitle: 18,
    rowTitle: 15,
    body: 14,
    secondary: 12,
    meta: 12,
  );

  /// The Windows shell with a mouse or keyboard.
  static const compact = DesktopTokens(
    gutter: 24,
    sectionGap: 24,
    headingGap: 10,
    gridGap: 16,
    topBarHeight: 48,
    barHeight: 72,
    railWidth: 64,
    panelWidth: 320,
    rowHeight: 52,
    rowArt: 40,
    iconSize: 16,
    navIconSize: 20,
    iconButton: 32,
    buttonHeight: 36,
    smallButtonHeight: 32,
    chipHeight: 28,
    inputHeight: 36,
    controlRadius: 8,
    rowRadius: 6,
    smallArtRadius: 4,
    cardArtRadius: 6,
    heroArtRadius: 8,
    pageTitle: 24,
    sectionTitle: 16,
    rowTitle: 14,
    body: 13,
    secondary: 12,
    meta: 11,
  );

  /// Compact type with touch-sized rows and targets (a finger on a Windows
  /// touch screen).
  static final comfortable = compact.copyWith(
    rowHeight: 64,
    rowArt: 48,
    iconButton: 44,
    buttonHeight: 44,
    smallButtonHeight: 40,
    chipHeight: 36,
    inputHeight: 44,
  );

  /// Whether the compact scale is on for this platform.
  static bool get enabled => Features.current.has(Feature.desktopCompact);

  /// The tokens to use under [context]: the theme's, or the set that matches
  /// the flag when a test builds a bare theme.
  static DesktopTokens of(BuildContext context) {
    if (!enabled) return phone;
    return Theme.of(context).extension<DesktopTokens>() ??
        (InputModality.instance.touchOnDesktop ? comfortable : compact);
  }

  /// The set a theme should install for the current input.
  static DesktopTokens forInput({required bool touch}) =>
      touch ? comfortable : compact;

  /// Card columns for a grid of [width] px: at least two, each at least
  /// [minCard] wide, stretched to fill (docs/DESKTOP_COMPACT.md §3.2).
  int gridColumns(double width, {double minCard = 176}) =>
      max(2, ((width + gridGap) / (minCard + gridGap)).floor());

  @override
  DesktopTokens copyWith({
    double? gutter,
    double? sectionGap,
    double? headingGap,
    double? gridGap,
    double? topBarHeight,
    double? barHeight,
    double? railWidth,
    double? panelWidth,
    double? rowHeight,
    double? rowArt,
    double? iconSize,
    double? navIconSize,
    double? iconButton,
    double? buttonHeight,
    double? smallButtonHeight,
    double? chipHeight,
    double? inputHeight,
    double? controlRadius,
    double? rowRadius,
    double? smallArtRadius,
    double? cardArtRadius,
    double? heroArtRadius,
    double? pageTitle,
    double? sectionTitle,
    double? rowTitle,
    double? body,
    double? secondary,
    double? meta,
  }) =>
      DesktopTokens(
        gutter: gutter ?? this.gutter,
        sectionGap: sectionGap ?? this.sectionGap,
        headingGap: headingGap ?? this.headingGap,
        gridGap: gridGap ?? this.gridGap,
        topBarHeight: topBarHeight ?? this.topBarHeight,
        barHeight: barHeight ?? this.barHeight,
        railWidth: railWidth ?? this.railWidth,
        panelWidth: panelWidth ?? this.panelWidth,
        rowHeight: rowHeight ?? this.rowHeight,
        rowArt: rowArt ?? this.rowArt,
        iconSize: iconSize ?? this.iconSize,
        navIconSize: navIconSize ?? this.navIconSize,
        iconButton: iconButton ?? this.iconButton,
        buttonHeight: buttonHeight ?? this.buttonHeight,
        smallButtonHeight: smallButtonHeight ?? this.smallButtonHeight,
        chipHeight: chipHeight ?? this.chipHeight,
        inputHeight: inputHeight ?? this.inputHeight,
        controlRadius: controlRadius ?? this.controlRadius,
        rowRadius: rowRadius ?? this.rowRadius,
        smallArtRadius: smallArtRadius ?? this.smallArtRadius,
        cardArtRadius: cardArtRadius ?? this.cardArtRadius,
        heroArtRadius: heroArtRadius ?? this.heroArtRadius,
        pageTitle: pageTitle ?? this.pageTitle,
        sectionTitle: sectionTitle ?? this.sectionTitle,
        rowTitle: rowTitle ?? this.rowTitle,
        body: body ?? this.body,
        secondary: secondary ?? this.secondary,
        meta: meta ?? this.meta,
      );

  @override
  DesktopTokens lerp(ThemeExtension<DesktopTokens>? other, double t) =>
      t < .5 || other is! DesktopTokens ? this : other;
}
