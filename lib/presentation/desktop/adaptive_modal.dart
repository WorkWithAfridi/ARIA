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
  return showDialog<T>(
      context: context,
      builder: (c) => Dialog(
          clipBehavior: Clip.antiAlias,
          insetPadding: const EdgeInsets.all(24),
          child: ConstrainedBox(
              constraints: BoxConstraints(
                  maxWidth: 480, maxHeight: size.height * .8),
              child: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Builder(builder: builder)))));
}
