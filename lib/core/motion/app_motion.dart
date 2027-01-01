part of '../../app/app.dart';

/// A Studio duration ([StudioMotion]), or zero under reduced motion.
Duration motionDuration(BuildContext context,
        [int milliseconds = StudioMotion.navigation]) =>
    MediaQuery.maybeOf(context)?.disableAnimations == true
        ? Duration.zero
        : Duration(milliseconds: milliseconds);

/// Shared motion primitives keep transitions calm and honor reduced motion.
class Entrance extends StatelessWidget {
  const Entrance(
      {super.key, required this.child, this.order = 0, this.distance = 8});
  final Widget child;
  final int order;
  final double distance;
  @override
  Widget build(BuildContext context) {
    if (motionDuration(context) == Duration.zero) return child;
    return TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration:
            motionDuration(context, StudioMotion.state + (order % 5) * 20),
        curve: StudioMotion.enter,
        child: child,
        builder: (context, value, child) => Opacity(
            opacity: value,
            child: Transform.translate(
                offset: Offset(0, distance * (1 - value)), child: child)));
  }
}

/// A cascade window for [Reveal]: the items a page builds while it opens
/// (or within [window] of [epoch] changing) arrive one after another; items
/// built later, such as rows scrolled into view, appear at once.
///
/// It reads reduced motion where it sits, so a page can place it above a
/// `disableAnimations` override that silences the other primitives (Home
/// does, to keep lazily built cards still while scrolling).
class RevealScope extends StatefulWidget {
  const RevealScope(
      {super.key,
      required this.child,
      this.epoch,
      this.window = const Duration(milliseconds: 420)});
  final Widget child;

  /// Change it to replay the cascade, e.g. when new results replace old ones.
  final Object? epoch;
  final Duration window;

  @override
  State<RevealScope> createState() => _RevealScopeState();
}

class _RevealScopeState extends State<RevealScope> {
  final _clock = Stopwatch()..start();
  int _generation = 0;

  @override
  void didUpdateWidget(covariant RevealScope old) {
    super.didUpdateWidget(old);
    if (old.epoch != widget.epoch) {
      _clock.reset();
      _generation++;
    }
  }

  @override
  Widget build(BuildContext context) => _RevealData(
      generation: _generation,
      enabled: motionDuration(context) != Duration.zero,
      open: () => _clock.elapsed < widget.window,
      child: widget.child);
}

class _RevealData extends InheritedWidget {
  const _RevealData(
      {required this.generation,
      required this.enabled,
      required this.open,
      required super.child});
  final int generation;
  final bool enabled;
  final bool Function() open;

  @override
  bool updateShouldNotify(_RevealData old) =>
      old.generation != generation || old.enabled != enabled;
}

/// One item of a cascade: fades in and rises [distance] after a delay of
/// 28 ms per [index] (capped, so the whole cascade stays within
/// [StudioMotion.player]). Under a [RevealScope] it only plays while the
/// scope is open; without one it plays on first build, like [Entrance].
class Reveal extends StatefulWidget {
  const Reveal(
      {super.key, required this.child, this.index = 0, this.distance = 14});
  final Widget child;
  final int index;
  final double distance;

  static const _step = 28;
  static const _maxSteps = 6;

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, value: 1);
  late final Animation<double> _curve =
      CurvedAnimation(parent: _controller, curve: StudioMotion.enter);
  int? _generation;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = context.dependOnInheritedWidgetOfExactType<_RevealData>();
    final generation = scope?.generation ?? 0;
    if (_generation == generation) return;
    final first = _generation == null;
    _generation = generation;
    final enabled = scope?.enabled ?? motionDuration(context) != Duration.zero;
    final play = enabled && (scope == null ? first : scope.open());
    if (!play) {
      _controller.value = 1;
      return;
    }
    final delay = min(widget.index, Reveal._maxSteps) * Reveal._step.toDouble();
    const run = StudioMotion.state;
    _controller
      ..duration = Duration(milliseconds: (delay + run).round())
      ..value = 0;
    final start = delay / (delay + run);
    _controller.animateTo(1,
        curve: start == 0 ? Curves.linear : Interval(start, 1));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final t = _curve.value;
        return Opacity(
            opacity: t,
            child: Transform.translate(
                offset: Offset(0, widget.distance * (1 - t)), child: child));
      });
}

/// Wraps each child in a [Reveal] by position. A child's key moves to its
/// wrapper so list reconciliation still follows keyed children.
List<Widget> revealed(Iterable<Widget> children) {
  var index = 0;
  return [
    for (final child in children)
      Reveal(
          key: child.key == null ? null : ValueKey<Key>(child.key!),
          index: index++,
          child: child),
  ];
}

/// Scroll-linked depth for a page header: as [controller] scrolls, the child
/// drifts at [parallax] of the scroll speed, shrinks a little and fades, so
/// the rows slide over it. Follows the scroll position, not a timer; off
/// under reduced motion.
class ScrollParallax extends StatelessWidget {
  const ScrollParallax(
      {super.key,
      required this.controller,
      required this.child,
      this.extent = 320,
      this.parallax = .35});
  final ScrollController controller;
  final Widget child;

  /// Scroll distance over which the header fully recedes.
  final double extent;
  final double parallax;

  @override
  Widget build(BuildContext context) {
    if (motionDuration(context) == Duration.zero) return child;
    return AnimatedBuilder(
        animation: controller,
        child: child,
        builder: (context, child) {
          final offset = controller.hasClients &&
                  controller.positions.length == 1 &&
                  controller.position.hasPixels
              ? max(0.0, controller.position.pixels)
              : 0.0;
          // One tree shape at every offset, so the header never remounts.
          final t = (offset / extent).clamp(0.0, 1.0);
          return Opacity(
              opacity: 1 - t * .65,
              child: Transform.translate(
                  offset: Offset(0, offset * parallax),
                  child: Transform.scale(
                      scale: 1 - t * .06,
                      alignment: Alignment.topCenter,
                      child: child)));
        });
  }
}

class MotionSwitcher extends StatelessWidget {
  const MotionSwitcher(
      {super.key, required this.child, this.duration = 180, this.slide = 0});
  final Widget child;
  final int duration;
  final double slide;
  @override
  Widget build(BuildContext context) {
    if (motionDuration(context) == Duration.zero) return child;
    return AnimatedSwitcher(
        duration: motionDuration(context, duration),
        reverseDuration: motionDuration(context, duration),
        switchInCurve: StudioMotion.enter,
        switchOutCurve: StudioMotion.exit,
        transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: slide == 0
                ? ScaleTransition(
                    scale: Tween<double>(begin: .96, end: 1).animate(animation),
                    child: child)
                : AnimatedBuilder(
                    animation: animation,
                    child: child,
                    builder: (_, child) => FractionalTranslation(
                        translation: Offset(
                            slide *
                                (1 - animation.value) *
                                (animation.status == AnimationStatus.reverse
                                    ? -1
                                    : 1),
                            0),
                        child: child))),
        child: child);
  }
}

class TransportIcon extends StatelessWidget {
  const TransportIcon({super.key, required this.playing, this.size});
  final bool playing;
  final double? size;
  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final extent = size ?? theme.size ?? 24;
    final color = (theme.color ?? Theme.of(context).colorScheme.onSurface);
    return TweenAnimationBuilder<double>(
        tween: Tween(end: playing ? 1.0 : 0.0),
        duration: motionDuration(context, StudioMotion.navigation),
        curve: StudioMotion.standard,
        builder: (_, value, __) => SizedBox.square(
            dimension: extent,
            child: CustomPaint(painter: _TransportPainter(value, color))));
  }
}

class _TransportPainter extends CustomPainter {
  const _TransportPainter(this.progress, this.color);
  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final pulse = sin(progress * pi) * .07;
    canvas.translate(12, 12);
    canvas.scale(1 + pulse);
    canvas.translate(-12, -12);
    final paint = Paint()..color = color;
    void shape(List<Offset> play, List<Offset> pause) {
      final path = Path();
      for (var i = 0; i < play.length; i++) {
        final point = Offset.lerp(play[i], pause[i], progress)!;
        if (i == 0) {
          path.moveTo(point.dx, point.dy);
        } else {
          path.lineTo(point.dx, point.dy);
        }
      }
      canvas.drawPath(path..close(), paint);
    }

    shape(
        const [Offset(8, 5), Offset(13, 8.2), Offset(13, 15.8), Offset(8, 19)],
        const [Offset(6, 5), Offset(10, 5), Offset(10, 19), Offset(6, 19)]);
    shape(const [
      Offset(12.95, 8.17),
      Offset(19, 12),
      Offset(19, 12),
      Offset(12.95, 15.83)
    ], const [
      Offset(14, 5),
      Offset(18, 5),
      Offset(18, 19),
      Offset(14, 19)
    ]);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TransportPainter old) =>
      old.progress != progress || old.color != color;
}

Widget _artworkHero(BuildContext context, Object? tag, Widget child) =>
    tag == null || motionDuration(context) == Duration.zero
        ? child
        : Hero(
            tag: tag,
            flightShuttleBuilder: (_, __, direction, from, to) =>
                ((direction == HeroFlightDirection.push ? from : to).widget
                        as Hero)
                    .child,
            child: child);

class _PressMotion extends StatefulWidget {
  const _PressMotion({required this.onTap, required this.child});
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_PressMotion> createState() => _PressMotionState();
}

class _PressMotionState extends State<_PressMotion> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) => InkWell(
      borderRadius: BorderRadius.circular(DesktopTokens.enabled ? 8 : 12),
      onTap: widget.onTap,
      onHighlightChanged: (value) => setState(() => _pressed = value),
      child: AnimatedScale(
          // A mouse click on a compact desktop card reads as lag, not feedback.
          scale: _pressed &&
                  motionDuration(context) != Duration.zero &&
                  !DesktopTokens.enabled
              ? .965
              : 1,
          duration: motionDuration(
              context, _pressed ? StudioMotion.press : StudioMotion.state),
          curve: StudioMotion.enter,
          child: widget.child));
}

/// Press feedback for a surface that owns its own [InkWell]: [builder] gets
/// the callback for `InkWell.onHighlightChanged`, and the surface settles to
/// [scale] while held. Off under reduced motion and on the compact desktop,
/// where a mouse click reads a shrink as lag.
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.builder, this.scale = .98});
  final Widget Function(BuildContext context, ValueChanged<bool> onHighlight)
      builder;
  final double scale;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _pressed = false;

  void _highlight(bool value) {
    if (value != _pressed && mounted) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) => AnimatedScale(
      scale: _pressed &&
              !DesktopTokens.enabled &&
              motionDuration(context) != Duration.zero
          ? widget.scale
          : 1,
      duration: motionDuration(
          context, _pressed ? StudioMotion.press : StudioMotion.state),
      curve: StudioMotion.enter,
      child: widget.builder(context, _highlight));
}

class AnimatedTabStack extends StatefulWidget {
  const AnimatedTabStack(
      {super.key,
      required this.index,
      required this.children,
      this.axis = Axis.horizontal});
  final int index;
  final List<Widget> children;
  final Axis axis;
  @override
  State<AnimatedTabStack> createState() => _AnimatedTabStackState();
}

class _AnimatedTabStackState extends State<AnimatedTabStack>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: StudioMotion.navigation),
      value: 1);
  late int _previousIndex = widget.index;
  double _direction = 1;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller.duration = motionDuration(context, StudioMotion.navigation);
  }

  @override
  void didUpdateWidget(covariant AnimatedTabStack old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) {
      _previousIndex = old.index;
      _direction = widget.index > old.index ? 1 : -1;
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, constraints) {
        final vertical = widget.axis == Axis.vertical;
        // Shared axis: pages travel part of the way and cross-fade, so the
        // switch reads as one fluid move, not two screens shoved sideways.
        final travel = vertical
            ? Offset(0, constraints.maxHeight * .12)
            : Offset(MediaQuery.sizeOf(context).width * .18, 0);
        return ClipRect(
          clipBehavior: vertical ? Clip.hardEdge : Clip.none,
          child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final progress =
                    StudioMotion.standard.transform(_controller.value);
                final transitioning =
                    _previousIndex != widget.index && progress < 1;
                // The old page is gone by 40%; the new one fades in from 15%.
                final fadeOut = 1 -
                    StudioMotion.exit
                        .transform((_controller.value / .4).clamp(0.0, 1.0));
                final fadeIn = StudioMotion.enter.transform(
                    ((_controller.value - .15) / .85).clamp(0.0, 1.0));
                return Stack(clipBehavior: Clip.hardEdge, children: [
                  for (var i = 0; i < widget.children.length; i++)
                    if (i == widget.index)
                      Positioned.fill(
                          child: Opacity(
                              opacity: transitioning ? fadeIn : 1,
                              child: Transform.translate(
                                  offset: transitioning
                                      ? travel * (_direction * (1 - progress))
                                      : Offset.zero,
                                  child: TickerMode(
                                      enabled: true,
                                      child: widget.children[i]))))
                    else if (transitioning && i == _previousIndex)
                      Positioned.fill(
                          child: IgnorePointer(
                              child: Opacity(
                                  opacity: fadeOut,
                                  child: Transform.translate(
                                      offset: travel * (-_direction * progress),
                                      child: TickerMode(
                                          enabled: false,
                                          child: widget.children[i])))))
                    else
                      Positioned.fill(
                          child: Offstage(
                              offstage: true,
                              child: TickerMode(
                                  enabled: false, child: widget.children[i])))
                ]);
              }),
        );
      });
}

/// The ARIA app icon (the monogram, paper on ink; ink on paper in the light
/// theme) with rounded corners, used for the splash, onboarding and loading
/// states. Corner radius follows the platform launcher shape (~22.5% of the
/// size).
class BrandIcon extends StatelessWidget {
  const BrandIcon({super.key, this.size = 64});
  final double size;
  @override
  Widget build(BuildContext context) => Semantics(
      label: 'ARIA',
      image: true,
      child: ClipRRect(
          borderRadius: BorderRadius.circular(size * .225),
          child: Image.asset(
              Theme.of(context).brightness == Brightness.light
                  ? 'assets/brand/aria-icon-light.png'
                  : 'assets/brand/aria-icon.png',
              width: size,
              height: size,
              fit: BoxFit.cover,
              excludeFromSemantics: true,
              filterQuality: FilterQuality.medium)));
}

class WaveMark extends StatelessWidget {
  const WaveMark(
      {super.key, this.size = 24, this.animated = false, this.color});
  final double size;
  final bool animated;

  /// Defaults to the foreground colour.
  final Color? color;
  Widget _bars(BuildContext context, double growth) => Semantics(
      label: 'ARIA',
      image: true,
      child: SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
              painter: _WaveMarkPainter(
                  color ?? Theme.of(context).colorScheme.onSurface, growth))));
  @override
  Widget build(BuildContext context) => animated
      ? TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: motionDuration(context, StudioMotion.player),
          curve: Curves.linear,
          builder: (context, value, _) => _bars(context, value))
      : _bars(context, 1);
}

class _WaveMarkPainter extends CustomPainter {
  const _WaveMarkPainter(this.color, this.growth);
  final Color color;
  final double growth;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    const ratios = [.273, .65, 1, .65, .273];
    for (var i = 0; i < ratios.length; i++) {
      final delay = (i - 2).abs() * .12;
      final progress = ((growth - delay) / (1 - delay)).clamp(0.0, 1.0);
      final h =
          size.height * ratios[i] * StudioMotion.enter.transform(progress);
      final x = size.width * (.235 + i * .115);
      final w = size.width * .065;
      final rect = Rect.fromLTWH(x, (size.height - h) / 2, w, h);
      canvas.drawRRect(
          RRect.fromRectAndRadius(rect, Radius.circular(w / 2)), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _WaveMarkPainter old) =>
      color != old.color || growth != old.growth;
}
