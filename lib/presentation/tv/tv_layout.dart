import 'package:flutter/widgets.dart';

import '../../core/platform/features.dart';

/// The listener's choice in Settings ▸ Appearance ▸ Interface (docs/TV.md
/// D1). [automatic] shows the TV shell on a TV device.
enum InterfaceMode { automatic, tv, phone }

/// Whether the TV shell shows now (docs/TV.md D1): the build has it, the
/// device is a TV or the listener asked for it, and the window is landscape.
/// Pure, so every combination is tested.
bool showsTvShell({
  required bool tvInterface,
  required FormFactor formFactor,
  required InterfaceMode mode,
  required Size size,
}) {
  if (!tvInterface) return false;
  // Portrait always gets the phone shell: a vertical monitor, a phone.
  if (size.width <= size.height) return false;
  return switch (mode) {
    InterfaceMode.tv => true,
    InterfaceMode.phone => false,
    InterfaceMode.automatic => formFactor == FormFactor.tv,
  };
}

/// Answers "TV shell now?" below the app root. Screens ask this, never the
/// form factor or `MediaQuery` directly.
class TvLayout extends InheritedWidget {
  const TvLayout({super.key, required this.active, required super.child});

  /// True while the TV shell, scale and focus visuals apply.
  final bool active;

  /// Builds a [TvLayout] from the current features, [mode] and the window.
  static Widget scope(
      {required BuildContext context,
      required InterfaceMode mode,
      required Widget child}) {
    final features = Features.current;
    return TvLayout(
        active: showsTvShell(
            tvInterface: features.has(Feature.tvInterface),
            formFactor: features.formFactor,
            mode: mode,
            size: MediaQuery.sizeOf(context)),
        child: child);
  }

  /// False when there is no [TvLayout] above [context] (tests, demo pages).
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TvLayout>()?.active ?? false;

  @override
  bool updateShouldNotify(TvLayout oldWidget) => active != oldWidget.active;
}
