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

  /// A finger drove a desktop window last (a Windows touch screen). The
  /// compact scale steps back up to touch-sized rows and targets.
  bool get touchOnDesktop => _attachments > 0 && _kind == InputKind.touch;

  /// Changes only when [touchOnDesktop] does, so the app theme does not
  /// rebuild on every mouse-to-keyboard switch.
  final ValueNotifier<bool> touchDriven = ValueNotifier(false);

  void _set(InputKind kind) {
    if (_kind == kind) return;
    _kind = kind;
    touchDriven.value = touchOnDesktop;
    notifyListeners();
  }

  /// Starts listening to pointer and key events. Calls nest.
  void attach() {
    if (_attachments++ > 0) return;
    _set(InputKind.mouse);
    touchDriven.value = false;
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  void detach() {
    if (_attachments == 0 || --_attachments > 0) return;
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    HardwareKeyboard.instance.removeHandler(_onKey);
    _set(InputKind.touch);
    touchDriven.value = false;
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
  const DesktopInputHost(
      {super.key, required this.child, this.onBack, this.onForward});
  final Widget child;

  /// The mouse's back button (the side button under the thumb).
  final VoidCallback? onBack;
  final VoidCallback? onForward;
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
  Widget build(BuildContext context) => Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        if (event.kind != PointerDeviceKind.mouse) return;
        if (event.buttons == kBackMouseButton) {
          widget.onBack?.call();
        } else if (event.buttons == kForwardMouseButton) {
          widget.onForward?.call();
        }
      },
      child: widget.child);
}

/// Forward reopens detail pages that were closed from the current route.
class _DesktopHistory extends NavigatorObserver with ChangeNotifier {
  _DesktopHistory() {
    current = this;
  }

  /// The history of the running app, for the top bar's forward button.
  static _DesktopHistory? current;
  static final ChangeNotifier none = ChangeNotifier();

  bool get canGoForward => _forward.isNotEmpty && _parent?.isCurrent == true;

  final _forward = <_DetailRoute>[];
  Route<dynamic>? _parent;
  _DetailRoute? _reopening;

  void forward() {
    if (_forward.isEmpty || _parent?.isCurrent != true) return;
    final route = _forward.removeLast();
    _reopening = route;
    unawaited(navigator?.push(route));
    _reopening = null;
    notifyListeners();
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route == _reopening) {
      _parent = route;
    } else if (route is PageRoute) {
      _forward.clear();
    }
    notifyListeners();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is _DetailRoute) {
      if (route != _parent) _forward.clear();
      _forward.add(route.replay());
      _parent = previousRoute;
    } else if (route is PageRoute) {
      _forward.clear();
    }
    notifyListeners();
  }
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

/// Starts filtering from the current list or grid without an extra click.
class _TypeToFilter extends StatelessWidget {
  const _TypeToFilter({
    required this.field,
    required this.controller,
    required this.onChanged,
    required this.child,
  });

  final FocusNode field;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final Widget child;

  @override
  Widget build(BuildContext context) => Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (_, event) {
        final keyboard = HardwareKeyboard.instance;
        final character = event.character;
        if (event is! KeyDownEvent ||
            event.logicalKey == LogicalKeyboardKey.keyM ||
            character == null ||
            character.trim().isEmpty ||
            character.runes.any((rune) => rune < 32 || rune == 127) ||
            keyboard.isControlPressed ||
            keyboard.isAltPressed ||
            keyboard.isMetaPressed ||
            isTextFieldFocused) {
          return KeyEventResult.ignored;
        }
        final text = controller.text + character;
        controller.value = TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: text.length));
        field.requestFocus();
        onChanged(text);
        return KeyEventResult.handled;
      },
      child: child);
}

/// Whether a text field has the keyboard focus. The focus node's own widget
/// is a plain `Focus`, so look for the [EditableText] it belongs to.
bool get isTextFieldFocused {
  final context = FocusManager.instance.primaryFocus?.context;
  if (context == null) return false;
  return context.widget is EditableText ||
      context.findAncestorWidgetOfExactType<EditableText>() != null;
}

/// Wording for text that names a gesture: [touch] on phones, [desktop] where
/// the mouse and keyboard are the way in.
String touchOrDesktop(String touch, String desktop) =>
    Features.current.has(Feature.desktopInput) ? desktop : touch;
