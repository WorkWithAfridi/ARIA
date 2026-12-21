part of '../../app/app.dart';

/// What the person last used to drive the app.
enum InputKind { touch, mouse, keyboard }

/// Tracks whether the last input came from a finger, a mouse or the
/// keyboard, so one build can carry both the touch gestures and the pointer
/// affordances and show each only when it helps.
///
/// Touch is the default everywhere. Desktop hosts attach it (see
/// [DesktopInputHost]) and start in [InputKind.mouse]; a touch screen on a
/// desktop flips it back to touch on the first tap.
class InputModality extends ChangeNotifier {
  InputModality._();

  static final InputModality instance = InputModality._();

  InputKind _kind = InputKind.touch;
  int _attachments = 0;

  InputKind get kind => _kind;

  /// A mouse or the keyboard drove the app last: show hover and focus
  /// affordances.
  bool get hasPointer => _kind != InputKind.touch;

  /// Keyboard focus rings only show while the keyboard is in use.
  bool get keyboard => _kind == InputKind.keyboard;

  /// True when pointer affordances should show: the feature is on for this
  /// platform and the last input was not a finger.
  static bool get pointerFirst =>
      Features.current.has(Feature.desktopInput) && instance.hasPointer;

  void _set(InputKind kind) {
    if (_kind == kind) return;
    _kind = kind;
    notifyListeners();
  }

  /// Starts listening to pointer and key events. Calls nest.
  void attach() {
    if (_attachments++ > 0) return;
    _set(InputKind.mouse);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  void detach() {
    if (_attachments == 0 || --_attachments > 0) return;
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    HardwareKeyboard.instance.removeHandler(_onKey);
    _set(InputKind.touch);
  }

  void _onPointer(PointerEvent event) {
    if (event is! PointerDownEvent && event is! PointerHoverEvent) return;
    switch (event.kind) {
      case PointerDeviceKind.mouse:
      case PointerDeviceKind.trackpad:
        _set(InputKind.mouse);
      case PointerDeviceKind.touch:
      case PointerDeviceKind.stylus:
      case PointerDeviceKind.invertedStylus:
        _set(InputKind.touch);
      case PointerDeviceKind.unknown:
        break;
    }
  }

  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    final key = event.logicalKey;
    final modifier = key == LogicalKeyboardKey.shiftLeft ||
        key == LogicalKeyboardKey.shiftRight ||
        key == LogicalKeyboardKey.controlLeft ||
        key == LogicalKeyboardKey.controlRight ||
        key == LogicalKeyboardKey.altLeft ||
        key == LogicalKeyboardKey.altRight ||
        key == LogicalKeyboardKey.metaLeft ||
        key == LogicalKeyboardKey.metaRight;
    if (!modifier) _set(InputKind.keyboard);
    return false;
  }

  @visibleForTesting
  void debugSet(InputKind kind) => _set(kind);
}

/// Attaches [InputModality] for the life of the app on desktop builds.
class DesktopInputHost extends StatefulWidget {
  const DesktopInputHost({super.key, required this.child});
  final Widget child;
  @override
  State<DesktopInputHost> createState() => _DesktopInputHostState();
}

class _DesktopInputHostState extends State<DesktopInputHost> {
  @override
  void initState() {
    super.initState();
    InputModality.instance.attach();
  }

  @override
  void dispose() {
    InputModality.instance.detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Mouse can drag horizontal shelves; the default scroll behaviour leaves
/// mouse out so a drag still selects text elsewhere.
class ShelfScrollBehavior extends MaterialScrollBehavior {
  const ShelfScrollBehavior();
  @override
  Set<PointerDeviceKind> get dragDevices => {
        ...super.dragDevices,
        PointerDeviceKind.mouse,
      };
}

/// Rebuilds [builder] when the input kind changes. Cheap to scatter: it
/// only reads one notifier.
class InputModalityBuilder extends StatelessWidget {
  const InputModalityBuilder({super.key, required this.builder});
  final Widget Function(BuildContext context, bool pointerFirst) builder;

  @override
  Widget build(BuildContext context) {
    if (!Features.current.has(Feature.desktopInput)) {
      return builder(context, false);
    }
    return ListenableBuilder(
        listenable: InputModality.instance,
        builder: (context, _) =>
            builder(context, InputModality.instance.hasPointer));
  }
}

/// Wording for text that names a gesture: [touch] on phones, [desktop] where
/// the mouse and keyboard are the way in.
String touchOrDesktop(String touch, String desktop) =>
    Features.current.has(Feature.desktopInput) ? desktop : touch;
