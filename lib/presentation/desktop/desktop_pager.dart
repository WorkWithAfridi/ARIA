part of '../../app/app.dart';

/// Turns the mouse wheel into one step per gesture for a full-page pager.
///
/// A wheel over a paged list scrolls a few pixels and then springs back, so
/// on desktop each wheel burst moves exactly one page: a notch of a mouse
/// wheel, or a flick on a precision touchpad. Touch and trackpad drags still
/// go to the pager itself. Put this *inside* each page so it sits below the
/// pager's own scroll handling and wins the event.
class WheelStep extends StatefulWidget {
  const WheelStep(
      {super.key,
      required this.onStep,
      required this.child,
      this.enabled = true});

  /// Called with +1 (next) or -1 (previous).
  final void Function(int delta) onStep;
  final Widget child;
  final bool enabled;

  @override
  State<WheelStep> createState() => _WheelStepState();
}

class _WheelStepState extends State<WheelStep> {
  static const _gap = Duration(milliseconds: 200);
  static const _lock = Duration(milliseconds: 400);
  static const _threshold = 40.0;

  Duration? _lastEvent;
  Duration? _lastStep;
  double _accumulated = 0;

  void _wheel(PointerScrollEvent event) {
    final now = event.timeStamp;
    if (_lastEvent == null || now - _lastEvent! > _gap) _accumulated = 0;
    _lastEvent = now;
    if (_lastStep != null && now - _lastStep! < _lock) {
      _accumulated = 0;
      return;
    }
    _accumulated += event.scrollDelta.dy;
    if (_accumulated.abs() < _threshold) return;
    final direction = _accumulated > 0 ? 1 : -1;
    _accumulated = 0;
    _lastStep = now;
    widget.onStep(direction);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return Listener(
        onPointerSignal: (event) {
          if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) {
            return;
          }
          GestureBinding.instance.pointerSignalResolver
              .register(event, (e) => _wheel(e as PointerScrollEvent));
        },
        child: widget.child);
  }
}
