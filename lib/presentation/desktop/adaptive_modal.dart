part of '../../app/app.dart';

/// A bottom sheet on touch and a centred dialog for a mouse.
///
/// Takes the arguments the app's sheets already pass to
/// [showModalBottomSheet], so a call site only changes its name. The dialog
/// has the same content, closes with Esc or a click outside, and keeps focus
/// inside; the sheet path is exactly what it was.
Future<T?> showAdaptiveSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool showDragHandle = false,
}) {
  // TV: a side panel; focus stays inside and Back closes it (docs/TV.md §5.6).
  if (TvLayout.of(context)) {
    return showTvPanel<T>(context,
        builder: (c) => SingleChildScrollView(child: Builder(builder: builder)));
  }
  final size = MediaQuery.sizeOf(context);
  final dialog = Features.current.has(Feature.desktopMenus) &&
      InputModality.pointerFirst &&
      size.width >= 600;
  if (!dialog) {
    return showModalBottomSheet<T>(
        context: context,
        showDragHandle: showDragHandle,
        isScrollControlled: isScrollControlled,
        builder: builder);
  }
  // The sheet's content in the Studio dialog frame (AppDialog's surface,
  // border and radius), opened with the dialog motion.
  return showAppDialog<T>(
      context: context,
      builder: (c) => Dialog(
          backgroundColor: c.studio.surfaceElevated,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          clipBehavior: Clip.antiAlias,
          insetPadding: const EdgeInsets.all(Space.s24),
          shape: RoundedRectangleBorder(
              borderRadius:
                  BorderRadius.circular(_compact ? Radii.control : Radii.sheet),
              side: BorderSide(color: c.studio.border)),
          child: ConstrainedBox(
              constraints: BoxConstraints(
                  maxWidth: 480, maxHeight: size.height * .8),
              child: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Builder(builder: builder)))));
}
