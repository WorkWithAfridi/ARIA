part of '../../app/app.dart';

/// The app theme. [compact] installs the compact desktop scale
/// (docs/DESKTOP_COMPACT.md); [touch] steps its rows and targets back up for a
/// finger on a desktop window. The phone theme is the default and does not
/// change.
ThemeData stillwaveTheme(Brightness brightness,
    {Color seedColor = defaultThemeSeedColor,
    bool pointer = false,
    bool compact = false,
    bool touch = false}) {
  final t = compact ? DesktopTokens.forInput(touch: touch) : DesktopTokens.phone;
  final scheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.expressive);
  final fg = scheme.onSurface;
  final secondary = scheme.onSurfaceVariant;
  final surface = scheme.surface;
  final container = scheme.surfaceContainerHigh;
  final accent = scheme.primary;
  final radius = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(t.controlRadius));
  // Buttons stay flat (no press ripple). With a mouse or keyboard they still
  // show where the pointer and the focus are.
  final overlay = pointer
      ? WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.focused)) {
            return accent.withValues(alpha: .22);
          }
          if (states.contains(WidgetState.hovered)) {
            return fg.withValues(alpha: .08);
          }
          return Colors.transparent;
        })
      : null;
  final textTheme = (compact
          ? TextTheme(
              displaySmall: TextStyle(
                  fontSize: 48,
                  height: 1,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -2,
                  color: fg),
              headlineLarge: TextStyle(
                  fontSize: t.pageTitle,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.4,
                  color: fg),
              titleLarge: TextStyle(
                  fontSize: 20,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                  color: fg),
              titleMedium: TextStyle(
                  fontSize: t.sectionTitle,
                  height: 1.25,
                  fontWeight: FontWeight.w700,
                  color: fg),
              titleSmall: TextStyle(
                  fontSize: t.rowTitle,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                  color: fg),
              bodyLarge: TextStyle(fontSize: 14, color: fg),
              bodyMedium: TextStyle(fontSize: t.body, height: 1.35, color: fg),
              bodySmall: TextStyle(fontSize: t.secondary, color: secondary),
              labelLarge: TextStyle(
                  fontSize: t.body, fontWeight: FontWeight.w600, color: fg),
              labelMedium: TextStyle(
                  fontSize: t.secondary,
                  fontWeight: FontWeight.w500,
                  color: secondary),
              labelSmall: TextStyle(
                  fontSize: t.meta,
                  fontWeight: FontWeight.w500,
                  fontFeatures: const [ui.FontFeature.tabularFigures()],
                  color: secondary))
          : TextTheme(
          headlineLarge: TextStyle(
              fontSize: 28,
              height: 1.15,
              fontWeight: FontWeight.w700,
              letterSpacing: -1,
              color: fg),
          titleLarge: TextStyle(
              fontSize: 20,
              height: 1.2,
              fontWeight: FontWeight.w700,
              color: fg),
          bodyLarge: TextStyle(fontSize: 16, color: fg),
          bodyMedium: TextStyle(fontSize: 14, height: 1.35, color: fg),
          bodySmall: TextStyle(fontSize: 12, color: secondary)))
      .apply(fontFamily: 'Manrope');
  return ThemeData(
      useMaterial3: true,
      extensions: compact ? [t] : null,
      visualDensity: compact ? VisualDensity.compact : null,
      iconTheme: compact ? IconThemeData(size: t.iconSize, color: secondary) : null,
      brightness: brightness,
      fontFamily: 'Manrope',
      colorScheme: scheme,
      shadowColor: Colors.transparent,
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      scaffoldBackgroundColor: surface,
      dividerColor: scheme.outline.withValues(alpha: .55),
      focusColor: accent.withValues(alpha: pointer ? .22 : .18),
      hoverColor: pointer ? fg.withValues(alpha: .06) : null,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
          backgroundColor: Colors.transparent,
          foregroundColor: fg,
          surfaceTintColor: Colors.transparent,
          toolbarHeight: t.topBarHeight,
          centerTitle: false,
          elevation: 0,
          scrolledUnderElevation: 0,
          shadowColor: Colors.transparent,
          titleTextStyle: TextStyle(
              fontFamily: 'Manrope',
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: fg)),
      listTileTheme: ListTileThemeData(
          iconColor: secondary,
          visualDensity: const VisualDensity(horizontal: -1, vertical: -1),
          dense: true,
          minTileHeight: compact ? t.rowHeight : 56,
          minVerticalPadding: 4,
          horizontalTitleGap: 12,
          textColor: fg,
          subtitleTextStyle:
              TextStyle(fontFamily: 'Manrope', fontSize: 13, color: secondary)),
      filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
              shape: radius,
              elevation: 0,
              shadowColor: Colors.transparent,
              overlayColor: Colors.transparent,
              minimumSize: Size(compact ? 32 : 48, t.buttonHeight),
              padding: EdgeInsets.symmetric(horizontal: compact ? 14 : 16),
              iconSize: compact ? t.iconSize : null,
              textStyle: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: compact ? t.body : 16,
                  fontWeight: compact ? FontWeight.w600 : FontWeight.w500)).copyWith(overlayColor: overlay)),
      elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
              elevation: 0,
              shadowColor: Colors.transparent,
              overlayColor: Colors.transparent).copyWith(overlayColor: overlay)),
      outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
              shadowColor: Colors.transparent,
              overlayColor: Colors.transparent).copyWith(overlayColor: overlay)),
      textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
              foregroundColor: fg,
              overlayColor: Colors.transparent,
              iconSize: compact ? t.iconSize : null,
              textStyle: compact
                  ? TextStyle(
                      fontFamily: 'Manrope',
                      fontSize: t.body,
                      fontWeight: FontWeight.w600)
                  : null,
              shape: compact ? radius : null,
              minimumSize: Size(compact ? 32 : 48, compact ? t.smallButtonHeight : 44)).copyWith(overlayColor: overlay)),
      iconButtonTheme: IconButtonThemeData(
          style: IconButton.styleFrom(
              overlayColor: Colors.transparent,
              iconSize: compact ? t.iconSize : null,
              shape: compact ? radius : null,
              minimumSize: Size.square(t.iconButton)).copyWith(overlayColor: overlay)),
      sliderTheme: SliderThemeData(
          activeTrackColor: accent,
          thumbColor: fg,
          inactiveTrackColor: scheme.outline,
          trackHeight: compact ? 4 : 3,
          thumbShape: compact
              ? const RoundSliderThumbShape(enabledThumbRadius: 6)
              : null,
          overlayShape: compact
              ? const RoundSliderOverlayShape(overlayRadius: 12)
              : null),
      inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: compact ? fg.withValues(alpha: .08) : container,
          contentPadding: compact
              ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
              : const EdgeInsets.all(12),
          isDense: compact,
          constraints: compact ? BoxConstraints(minHeight: t.inputHeight) : null,
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(compact ? t.controlRadius : 16),
              borderSide: BorderSide.none),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(compact ? t.controlRadius : 16),
              borderSide: BorderSide(color: accent, width: 2))),
      navigationBarTheme: NavigationBarThemeData(
          backgroundColor: surface,
          indicatorColor: Colors.transparent,
          iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
              color: states.contains(WidgetState.selected) ? accent : secondary,
              size: 24)),
          labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
              fontFamily: 'Manrope',
              fontSize: 12,
              fontWeight: states.contains(WidgetState.selected)
                  ? FontWeight.w700
                  : FontWeight.w400,
              color: states.contains(WidgetState.selected) ? fg : secondary))),
      navigationRailTheme: NavigationRailThemeData(
          backgroundColor: compact ? scheme.surfaceContainerLowest : surface,
          minWidth: t.railWidth,
          groupAlignment: -1,
          indicatorColor: container,
          selectedIconTheme: IconThemeData(color: accent),
          selectedLabelTextStyle: TextStyle(color: fg, fontFamily: 'Manrope'),
          unselectedLabelTextStyle:
              TextStyle(color: secondary, fontFamily: 'Manrope')),
      bottomSheetTheme: BottomSheetThemeData(
          backgroundColor: surface,
          showDragHandle: true,
          shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)))),
      chipTheme: ChipThemeData(
          side: BorderSide.none,
          backgroundColor: compact ? scheme.surfaceContainerHigh : container,
          selectedColor: compact ? fg : accent.withValues(alpha: .15),
          // Selected chips invert on desktop; the contrast change replaces
          // the check mark (docs/DESKTOP_COMPACT.md §3.5).
          showCheckmark: !compact,
          padding: compact
              ? const EdgeInsets.symmetric(horizontal: 4)
              : null,
          labelPadding: compact
              ? const EdgeInsets.symmetric(horizontal: 8)
              : null,
          labelStyle: compact
              ? TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: t.body,
                  fontWeight: FontWeight.w500,
                  color: WidgetStateColor.resolveWith((states) =>
                      states.contains(WidgetState.selected) ? surface : fg))
              : null,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(t.controlRadius))),
      tooltipTheme: compact
          ? TooltipThemeData(
              waitDuration: const Duration(milliseconds: 500),
              textStyle: TextStyle(
                  fontFamily: 'Manrope', fontSize: t.secondary, color: surface),
              decoration: BoxDecoration(
                  color: fg, borderRadius: BorderRadius.circular(6)),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4))
          : null,
      snackBarTheme: compact
          ? SnackBarThemeData(
              behavior: SnackBarBehavior.floating,
              width: 360,
              backgroundColor: scheme.surfaceContainerHighest,
              contentTextStyle:
                  TextStyle(color: scheme.onSurface, fontSize: 13),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)))
          : null,
      dialogTheme: compact
          ? DialogThemeData(
              backgroundColor: scheme.surfaceContainerHigh,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              titleTextStyle: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: fg),
              contentTextStyle: TextStyle(
                  fontFamily: 'Manrope', fontSize: t.body, color: secondary))
          : null,
      popupMenuTheme: compact
          ? PopupMenuThemeData(
              color: scheme.surfaceContainerHigh,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              textStyle: TextStyle(
                  fontFamily: 'Manrope', fontSize: t.body, color: fg),
              menuPadding: const EdgeInsets.symmetric(vertical: 4))
          : null,
      menuTheme: compact
          ? MenuThemeData(
              style: MenuStyle(
                  backgroundColor:
                      WidgetStatePropertyAll(scheme.surfaceContainerHigh),
                  shape: WidgetStatePropertyAll(RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)))))
          : null,
      menuButtonTheme: compact
          ? MenuButtonThemeData(
              style: ButtonStyle(
                  minimumSize: const WidgetStatePropertyAll(Size(0, 32)),
                  textStyle: WidgetStatePropertyAll(
                      TextStyle(fontFamily: 'Manrope', fontSize: t.body))))
          : null,
      scrollbarTheme: compact
          ? ScrollbarThemeData(
              thickness: const WidgetStatePropertyAll(6),
              radius: const Radius.circular(3),
              thumbColor:
                  WidgetStatePropertyAll(fg.withValues(alpha: .28)))
          : null,
      switchTheme: SwitchThemeData(
          materialTapTargetSize: compact ? MaterialTapTargetSize.shrinkWrap : null,
          thumbColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? scheme.onPrimary : scheme.surface), trackColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? accent : scheme.outline)));
}
