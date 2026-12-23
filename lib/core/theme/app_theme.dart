part of '../../app/app.dart';

/// The Stillwave Studio theme (docs/design/DESIGN_SYSTEM.md).
///
/// The palette is monochrome and never follows the artwork: [seedColor] only
/// sets [StudioColors.ambient], which the player and collection headers use
/// for their artwork-led backdrop, and [ambience] (the Track colours
/// preference) turns that backdrop off entirely. [compact] installs the compact desktop
/// scale (docs/DESKTOP_COMPACT.md); [touch] steps its rows and targets back
/// up for a finger on a desktop window. [pointer] adds hover and focus
/// overlays for a mouse and keyboard.
ThemeData stillwaveTheme(Brightness brightness,
    {Color? seedColor,
    bool ambience = true,
    bool pointer = false,
    bool compact = false,
    bool touch = false}) {
  final t =
      compact ? DesktopTokens.forInput(touch: touch) : DesktopTokens.phone;
  final dark = brightness == Brightness.dark;
  final scheme = studioColorScheme(brightness);
  final studio = (dark ? StudioColors.obsidian : StudioColors.ivory)
      .copyWith(ambient: seedColor, artworkAmbience: ambience);
  final fg = studio.foreground;
  final secondary = studio.foregroundSecondary;
  final canvas = studio.canvas;
  final interactive = studio.surfaceInteractive;
  final controlRadius = compact ? t.controlRadius : Radii.control;
  final radius = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(controlRadius));
  // Hovered and focused states are tonal: a light veil of the foreground
  // colour. Focus also gets a visible ring on pointer platforms.
  // Touch gets a pressed veil; a mouse click stays flat (hover and focus
  // already show where the pointer is).
  final overlay = WidgetStateProperty.resolveWith<Color?>((states) {
    if (!pointer && states.contains(WidgetState.pressed)) {
      return fg.withValues(alpha: .10);
    }
    if (pointer && states.contains(WidgetState.focused)) {
      return fg.withValues(alpha: .16);
    }
    if (pointer && states.contains(WidgetState.hovered)) {
      return fg.withValues(alpha: .08);
    }
    return Colors.transparent;
  });
  final focusSide = WidgetStateProperty.resolveWith<BorderSide?>((states) =>
      pointer && states.contains(WidgetState.focused)
          ? BorderSide(color: fg, width: 2)
          : null);
  TextStyle inter(double size, double height,
          {FontWeight weight = FontWeight.w400,
          Color? color,
          double letterSpacing = 0,
          bool tabular = false}) =>
      TextStyle(
          fontFamily: StudioFonts.body,
          fontFamilyFallback: StudioFonts.fallback,
          fontSize: size,
          height: height / size,
          fontWeight: weight,
          letterSpacing: letterSpacing,
          fontFeatures: tabular ? StudioFonts.tabular : null,
          color: color ?? fg);
  TextStyle display(double size, double height,
          {FontWeight weight = FontWeight.w700, double? letterSpacing}) =>
      TextStyle(
          fontFamily: StudioFonts.display,
          fontFamilyFallback: StudioFonts.fallback,
          fontSize: size,
          height: height / size,
          fontWeight: weight,
          letterSpacing: letterSpacing ?? -size * .02,
          color: fg);
  final textTheme = compact
      ? TextTheme(
          displayLarge: display(48, 52, weight: FontWeight.w800),
          displayMedium: display(36, 42),
          displaySmall: display(48, 48, weight: FontWeight.w800),
          headlineLarge: display(t.pageTitle, t.pageTitle * 1.25),
          headlineMedium: display(22, 28),
          headlineSmall: display(18, 24),
          titleLarge: display(20, 26),
          titleMedium: display(t.sectionTitle, t.sectionTitle * 1.3),
          titleSmall:
              inter(t.rowTitle, t.rowTitle * 1.35, weight: FontWeight.w600),
          bodyLarge: inter(14, 20),
          bodyMedium: inter(t.body, t.body * 1.4),
          bodySmall: inter(t.secondary, t.secondary * 1.35, color: secondary),
          labelLarge: inter(t.body, t.body * 1.4, weight: FontWeight.w600),
          labelMedium:
              inter(t.secondary, 16, weight: FontWeight.w500, color: secondary),
          labelSmall: inter(t.meta, 14,
              weight: FontWeight.w500, color: secondary, tabular: true))
      // The Studio scale: Display 48/56, H1 36/44, H2 28/36, H3 22/30,
      // Title 18/26, Body 16/24, Secondary 14/20, Label 12/16.
      : TextTheme(
          displayLarge: display(48, 56, letterSpacing: -1.6),
          displayMedium: display(36, 44, letterSpacing: -1.1),
          displaySmall: display(28, 36, letterSpacing: -.7),
          headlineLarge: display(28, 36, letterSpacing: -.7),
          headlineMedium: display(22, 30, letterSpacing: -.45),
          headlineSmall: display(22, 30, letterSpacing: -.45),
          titleLarge: display(18, 26, letterSpacing: -.25),
          titleMedium: inter(16, 24, weight: FontWeight.w600),
          titleSmall: inter(14, 20, weight: FontWeight.w600),
          bodyLarge: inter(16, 24),
          bodyMedium: inter(14, 20),
          bodySmall: inter(12, 16, color: secondary),
          labelLarge: inter(14, 20, weight: FontWeight.w600),
          labelMedium: inter(12, 16, weight: FontWeight.w500, color: secondary),
          labelSmall: inter(12, 16,
              weight: FontWeight.w500, color: secondary, tabular: true));
  final buttonText = inter(compact ? t.body : 14, compact ? t.body * 1.4 : 20,
      weight: FontWeight.w600);
  final buttonPadding =
      EdgeInsets.symmetric(horizontal: compact ? 14 : Space.s20);
  return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      extensions: [studio, if (compact) t],
      visualDensity: compact ? VisualDensity.compact : null,
      // No global icon colour on phones: IconButton adopts a non-default
      // ambient icon colour as its foreground, which would hide the glyph
      // of every filled (ink) button.
      iconTheme:
          compact ? IconThemeData(size: t.iconSize, color: secondary) : null,
      fontFamily: StudioFonts.body,
      fontFamilyFallback: StudioFonts.fallback,
      colorScheme: scheme,
      shadowColor: Colors.transparent,
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      scaffoldBackgroundColor: canvas,
      canvasColor: canvas,
      dividerColor: studio.border,
      dividerTheme:
          DividerThemeData(color: studio.border, thickness: 1, space: 1),
      focusColor: fg.withValues(alpha: pointer ? .16 : .12),
      hoverColor: pointer ? fg.withValues(alpha: .06) : null,
      textTheme: textTheme,
      textSelectionTheme: TextSelectionThemeData(
          cursorColor: fg,
          selectionColor: fg.withValues(alpha: .22),
          selectionHandleColor: fg),
      appBarTheme: AppBarTheme(
          backgroundColor: Colors.transparent,
          foregroundColor: fg,
          surfaceTintColor: Colors.transparent,
          toolbarHeight: t.topBarHeight,
          centerTitle: false,
          elevation: 0,
          scrolledUnderElevation: 0,
          shadowColor: Colors.transparent,
          titleTextStyle: display(18, 26)),
      listTileTheme: ListTileThemeData(
          iconColor: secondary,
          visualDensity: const VisualDensity(horizontal: -1, vertical: -1),
          dense: true,
          minTileHeight: compact ? t.rowHeight : 56,
          minVerticalPadding: 4,
          horizontalTitleGap: Space.s12,
          textColor: fg,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(controlRadius)),
          titleTextStyle: inter(compact ? t.rowTitle : 15, compact ? 20 : 22,
              weight: FontWeight.w500),
          subtitleTextStyle: inter(
              compact ? t.secondary : 13, compact ? 16 : 18, color: secondary)),
      // Primary: the inverse foreground (ink on ivory, paper on obsidian).
      filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
                  shape: radius,
                  elevation: 0,
                  backgroundColor: studio.action,
                  foregroundColor: studio.onAction,
                  disabledBackgroundColor: interactive,
                  disabledForegroundColor: studio.foregroundMuted,
                  shadowColor: Colors.transparent,
                  minimumSize: Size(compact ? 32 : 48, t.buttonHeight),
                  padding: buttonPadding,
                  iconSize: compact ? t.iconSize : 20,
                  textStyle: buttonText)
              .copyWith(
                  overlayColor: WidgetStateProperty.resolveWith((states) {
                    if (!pointer && states.contains(WidgetState.pressed)) {
                      return studio.onAction.withValues(alpha: .14);
                    }
                    if (pointer && states.contains(WidgetState.hovered)) {
                      return studio.onAction.withValues(alpha: .08);
                    }
                    if (pointer && states.contains(WidgetState.focused)) {
                      return studio.onAction.withValues(alpha: .18);
                    }
                    return Colors.transparent;
                  }),
                  side: WidgetStateProperty.resolveWith((states) => pointer && states.contains(WidgetState.focused)
                      ? BorderSide(color: studio.canvas, width: 2)
                      : null))),
      elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
                  elevation: 0,
                  shape: radius,
                  backgroundColor: interactive,
                  foregroundColor: fg,
                  shadowColor: Colors.transparent,
                  textStyle: buttonText)
              .copyWith(overlayColor: overlay, side: focusSide)),
      // Outlined buttons are not part of Studio; if one appears it reads as a
      // quiet tonal-bordered control instead of a stadium outline.
      outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(shape: radius, foregroundColor: fg, side: BorderSide(color: studio.borderStrong), shadowColor: Colors.transparent, textStyle: buttonText).copyWith(overlayColor: overlay)),
      textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: fg, disabledForegroundColor: studio.foregroundMuted, iconSize: compact ? t.iconSize : 20, textStyle: buttonText, shape: radius, padding: EdgeInsets.symmetric(horizontal: compact ? 10 : Space.s12), minimumSize: Size(compact ? 32 : 48, compact ? t.smallButtonHeight : 44)).copyWith(overlayColor: overlay, side: focusSide)),
      iconButtonTheme: IconButtonThemeData(
          // No foreground here: it would override the on-primary glyph of
          // IconButton.filled. Standard icon buttons use onSurfaceVariant,
          // selected ones the primary (ink/paper).
          style: IconButton.styleFrom(iconSize: compact ? t.iconSize : null, shape: compact ? radius : const CircleBorder(), minimumSize: Size.square(t.iconButton)).copyWith(overlayColor: overlay, side: focusSide)),
      segmentedButtonTheme: SegmentedButtonThemeData(style: SegmentedButton.styleFrom(backgroundColor: Colors.transparent, foregroundColor: secondary, selectedBackgroundColor: studio.action, selectedForegroundColor: studio.onAction, side: BorderSide(color: studio.border), shape: radius, textStyle: buttonText)),
      sliderTheme: SliderThemeData(activeTrackColor: fg, thumbColor: fg, inactiveTrackColor: fg.withValues(alpha: .18), overlayColor: fg.withValues(alpha: .10), valueIndicatorColor: fg, valueIndicatorTextStyle: inter(12, 16, weight: FontWeight.w600, color: canvas, tabular: true), trackHeight: compact ? 4 : 3, thumbShape: RoundSliderThumbShape(enabledThumbRadius: compact ? 6 : 7), overlayShape: RoundSliderOverlayShape(overlayRadius: compact ? 12 : 18)),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: fg, linearTrackColor: fg.withValues(alpha: .14), circularTrackColor: Colors.transparent, refreshBackgroundColor: studio.surfaceElevated),
      inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: compact ? fg.withValues(alpha: .08) : interactive, hintStyle: inter(compact ? t.body : 16, compact ? 20 : 24, color: studio.foregroundMuted), prefixIconColor: secondary, suffixIconColor: secondary, contentPadding: compact ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8) : const EdgeInsets.symmetric(horizontal: Space.s16, vertical: 14), isDense: compact, constraints: compact ? BoxConstraints(minHeight: t.inputHeight) : null, border: OutlineInputBorder(borderRadius: BorderRadius.circular(controlRadius), borderSide: BorderSide.none), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(controlRadius), borderSide: BorderSide.none), focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(controlRadius), borderSide: BorderSide(color: fg, width: 1.5)), errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(controlRadius), borderSide: BorderSide(color: studio.negative, width: 1.5))),
      navigationBarTheme: NavigationBarThemeData(
          backgroundColor: canvas,
          surfaceTintColor: Colors.transparent,
          indicatorColor: Colors.transparent,
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
              color: states.contains(WidgetState.selected)
                  ? fg
                  : states.contains(WidgetState.disabled)
                      ? studio.foregroundMuted.withValues(alpha: .6)
                      : studio.foregroundMuted,
              size: 24)),
          labelTextStyle: WidgetStateProperty.resolveWith((states) => inter(12, 16, weight: states.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w500, color: states.contains(WidgetState.selected) ? fg : studio.foregroundMuted))),
      navigationRailTheme: NavigationRailThemeData(backgroundColor: compact ? scheme.surfaceContainerLowest : canvas, minWidth: t.railWidth, groupAlignment: -1, indicatorColor: interactive, indicatorShape: radius, selectedIconTheme: IconThemeData(color: fg), unselectedIconTheme: IconThemeData(color: studio.foregroundMuted), selectedLabelTextStyle: inter(12, 16, weight: FontWeight.w600), unselectedLabelTextStyle: inter(12, 16, weight: FontWeight.w500, color: studio.foregroundMuted)),
      tabBarTheme: TabBarThemeData(labelColor: fg, unselectedLabelColor: secondary, indicatorColor: fg, dividerColor: Colors.transparent, labelStyle: inter(14, 20, weight: FontWeight.w600), unselectedLabelStyle: inter(14, 20, weight: FontWeight.w500)),
      bottomSheetTheme: BottomSheetThemeData(backgroundColor: studio.surfaceElevated, modalBackgroundColor: studio.surfaceElevated, surfaceTintColor: Colors.transparent, modalBarrierColor: studio.scrim, dragHandleColor: studio.borderStrong, dragHandleSize: const Size(36, 4), showDragHandle: true, shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet)))),
      chipTheme: ChipThemeData(
          side: BorderSide.none,
          backgroundColor: interactive,
          selectedColor: studio.action,
          disabledColor: interactive.withValues(alpha: .5),
          checkmarkColor: studio.onAction,
          // A selected chip inverts (paper on obsidian, ink on ivory): the
          // contrast change and the check mark both carry the state.
          showCheckmark: !compact,
          padding: compact ? const EdgeInsets.symmetric(horizontal: 4) : null,
          labelPadding: compact ? const EdgeInsets.symmetric(horizontal: 8) : null,
          labelStyle: inter(compact ? t.body : 14, 20, weight: FontWeight.w500, color: WidgetStateColor.resolveWith((states) => states.contains(WidgetState.selected) ? studio.onAction : fg)),
          iconTheme: IconThemeData(color: fg, size: 18),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(controlRadius))),
      tooltipTheme: TooltipThemeData(waitDuration: const Duration(milliseconds: 500), textStyle: inter(compact ? t.secondary : 12, 16, weight: FontWeight.w500, color: canvas), decoration: BoxDecoration(color: fg, borderRadius: BorderRadius.circular(Radii.compact)), padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4)),
      snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, width: compact ? 360 : null, elevation: 0, backgroundColor: fg, actionTextColor: canvas, closeIconColor: canvas, contentTextStyle: inter(14, 20, weight: FontWeight.w500, color: canvas), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.control))),
      dialogTheme: DialogThemeData(backgroundColor: studio.surfaceElevated, surfaceTintColor: Colors.transparent, barrierColor: studio.scrim, elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(compact ? Radii.control : Radii.sheet)), titleTextStyle: display(compact ? 20 : 22, compact ? 26 : 30), contentTextStyle: inter(compact ? t.body : 14, compact ? 18 : 20, color: secondary)),
      popupMenuTheme: PopupMenuThemeData(color: studio.surfaceElevated, surfaceTintColor: Colors.transparent, elevation: 0, shape: RoundedRectangleBorder(side: BorderSide(color: studio.border), borderRadius: BorderRadius.circular(Radii.control)), textStyle: inter(compact ? t.body : 14, 20), menuPadding: const EdgeInsets.symmetric(vertical: 4)),
      menuTheme: MenuThemeData(style: MenuStyle(backgroundColor: WidgetStatePropertyAll(studio.surfaceElevated), surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent), elevation: const WidgetStatePropertyAll(0), side: WidgetStatePropertyAll(BorderSide(color: studio.border)), shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.control))))),
      menuButtonTheme: MenuButtonThemeData(style: ButtonStyle(minimumSize: WidgetStatePropertyAll(Size(0, compact ? 32 : 44)), overlayColor: overlay, textStyle: WidgetStatePropertyAll(inter(compact ? t.body : 14, 20)))),
      dropdownMenuTheme: DropdownMenuThemeData(textStyle: inter(compact ? t.body : 14, 20), menuStyle: MenuStyle(backgroundColor: WidgetStatePropertyAll(studio.surfaceElevated), surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent), elevation: const WidgetStatePropertyAll(0), shape: WidgetStatePropertyAll(RoundedRectangleBorder(side: BorderSide(color: studio.border), borderRadius: BorderRadius.circular(Radii.control))))),
      scrollbarTheme: ScrollbarThemeData(thickness: WidgetStatePropertyAll(compact ? 6 : 4), radius: const Radius.circular(3), thumbColor: WidgetStatePropertyAll(fg.withValues(alpha: .28))),
      checkboxTheme: CheckboxThemeData(fillColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? studio.action : null), checkColor: WidgetStatePropertyAll(studio.onAction), side: BorderSide(color: studio.borderStrong, width: 1.5), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4))),
      radioTheme: RadioThemeData(fillColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? fg : studio.borderStrong)),
      switchTheme: SwitchThemeData(materialTapTargetSize: compact ? MaterialTapTargetSize.shrinkWrap : null, trackOutlineColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? Colors.transparent : studio.borderStrong), thumbColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? studio.onAction : secondary), trackColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? studio.action : interactive)));
}
