part of '../../app/app.dart';

ThemeData stillwaveTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final fg = dark ? const Color(0xFFF4F4EF) : ink;
  final secondary = dark ? const Color(0xFFB6B7AF) : const Color(0xFF686868);
  final surface = dark ? const Color(0xFF171717) : paper;
  final container = dark ? const Color(0xFF292A27) : const Color(0xFFF0F0EE);
  final accent = dark ? lime : const Color(0xFF526800);
  final scheme = ColorScheme(
      brightness: brightness,
      primary: fg,
      onPrimary: surface,
      secondary: accent,
      onSecondary: dark ? ink : Colors.white,
      secondaryContainer: container,
      onSecondaryContainer: fg,
      error: const Color(0xFFA72331),
      onError: Colors.white,
      surface: surface,
      onSurface: fg,
      onSurfaceVariant: secondary,
      surfaceContainerHighest: container,
      outline: dark ? const Color(0xFF555650) : const Color(0xFFD8D8D4));
  final radius =
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: 'Inter',
      colorScheme: scheme,
      scaffoldBackgroundColor: surface,
      dividerColor: scheme.outline.withValues(alpha: .55),
      focusColor: accent.withValues(alpha: .18),
      textTheme: TextTheme(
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
          bodySmall: TextStyle(fontSize: 12, color: secondary)),
      appBarTheme: AppBarTheme(
          backgroundColor: surface,
          foregroundColor: fg,
          surfaceTintColor: Colors.transparent,
          toolbarHeight: 52,
          centerTitle: false,
          elevation: 0,
          titleTextStyle: TextStyle(
              fontFamily: 'Inter',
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
              TextStyle(fontFamily: 'Inter', fontSize: 13, color: secondary)),
      filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
              shape: radius,
              minimumSize: const Size(48, 44),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              textStyle: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 16,
                  fontWeight: FontWeight.w500))),
      textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
              foregroundColor: fg, minimumSize: const Size(48, 44))),
      iconButtonTheme: IconButtonThemeData(
          style: IconButton.styleFrom(minimumSize: const Size(48, 48))),
      sliderTheme: SliderThemeData(
          activeTrackColor: lime,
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
              fontFamily: 'Inter',
              fontSize: 12,
              fontWeight: states.contains(WidgetState.selected)
                  ? FontWeight.w700
                  : FontWeight.w400,
              color: states.contains(WidgetState.selected) ? fg : secondary))),
      navigationRailTheme: NavigationRailThemeData(
          backgroundColor: surface,
          indicatorColor: container,
          selectedIconTheme: IconThemeData(color: accent),
          selectedLabelTextStyle: TextStyle(color: fg, fontFamily: 'Inter'),
          unselectedLabelTextStyle:
              TextStyle(color: secondary, fontFamily: 'Inter')),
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
      switchTheme: SwitchThemeData(thumbColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? ink : Colors.white), trackColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? lime : scheme.outline)));
}
