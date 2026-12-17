part of '../../app/app.dart';

Duration motionDuration(BuildContext context, [int milliseconds = 220]) =>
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
        duration: motionDuration(context, 220 + (order % 5) * 24),
        curve: Curves.easeOutCubic,
        child: child,
        builder: (context, value, child) => Opacity(
            opacity: value,
            child: Transform.translate(
                offset: Offset(0, distance * (1 - value)), child: child)));
  }
}

class MotionSwitcher extends StatelessWidget {
  const MotionSwitcher({super.key, required this.child, this.duration = 180});
  final Widget child;
  final int duration;
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
      duration: motionDuration(context, duration),
      reverseDuration: motionDuration(context, duration),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: ScaleTransition(
              scale: Tween<double>(begin: .96, end: 1).animate(animation),
              child: child)),
      child: child);
}

class TransportIcon extends StatelessWidget {
  const TransportIcon({super.key, required this.playing, this.size});
  final bool playing;
  final double? size;
  @override
  Widget build(BuildContext context) => MotionSwitcher(
      child: Icon(playing ? Icons.pause : Icons.play_arrow,
          key: ValueKey(playing), size: size));
}

class AnimatedTabStack extends StatefulWidget {
  const AnimatedTabStack(
      {super.key, required this.index, required this.children});
  final int index;
  final List<Widget> children;
  @override
  State<AnimatedTabStack> createState() => _AnimatedTabStackState();
}

class _AnimatedTabStackState extends State<AnimatedTabStack>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 180), value: 1);
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller.duration = motionDuration(context, 180);
  }

  @override
  void didUpdateWidget(covariant AnimatedTabStack old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
      opacity: CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
      child: SlideTransition(
          position:
              Tween<Offset>(begin: const Offset(0, .012), end: Offset.zero)
                  .animate(_controller),
          child: IndexedStack(
              index: widget.index,
              children: List.generate(
                  widget.children.length,
                  (i) => TickerMode(
                      enabled: i == widget.index,
                      child: widget.children[i])))));
}

class WaveMark extends StatelessWidget {
  const WaveMark({super.key, this.size = 24, this.animated = false});
  final double size;
  final bool animated;
  Widget _bars(BuildContext context, double growth) => Semantics(
      label: 'Stillwave',
      image: true,
      child: SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
              painter: _WaveMarkPainter(
                  Theme.of(context).colorScheme.onSurface, growth))));
  @override
  Widget build(BuildContext context) => animated
      ? TweenAnimationBuilder<double>(
          tween: Tween(begin: .4, end: 1),
          duration: motionDuration(context, 700),
          curve: Curves.easeOutBack,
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
      final h = size.height * ratios[i] * growth;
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
