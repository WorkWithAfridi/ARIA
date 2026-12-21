part of '../../app/app.dart';

ThemeData stillwaveTheme(Brightness brightness,
    {Color seedColor = defaultThemeSeedColor, bool pointer = false}) {
  final scheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.expressive);
  final fg = scheme.onSurface;
  final secondary = scheme.onSurfaceVariant;
  final surface = scheme.surface;
  final container = scheme.surfaceContainerHigh;
  final accent = scheme.primary;
  final radius =
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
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
  final textTheme = TextTheme(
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
          bodySmall: TextStyle(fontSize: 12, color: secondary))
      .apply(fontFamily: 'Manrope');
  return ThemeData(
      useMaterial3: true,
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
          toolbarHeight: 52,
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
          minTileHeight: 56,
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
              minimumSize: const Size(48, 44),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              textStyle: const TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 16,
                  fontWeight: FontWeight.w500)).copyWith(overlayColor: overlay)),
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
              minimumSize: const Size(48, 44)).copyWith(overlayColor: overlay)),
      iconButtonTheme: IconButtonThemeData(
          style: IconButton.styleFrom(
              overlayColor: Colors.transparent,
              minimumSize: const Size(48, 48)).copyWith(overlayColor: overlay)),
      sliderTheme: SliderThemeData(
          activeTrackColor: accent,
          thumbColor: fg,
          inactiveTrackColor: scheme.outline,
          trackHeight: 3),
      inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: container,
          contentPadding: const EdgeInsets.all(12),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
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
          backgroundColor: surface,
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
          backgroundColor: container,
          selectedColor: accent.withValues(alpha: .15),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
      switchTheme: SwitchThemeData(thumbColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? scheme.onPrimary : scheme.surface), trackColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? accent : scheme.outline)));
}
