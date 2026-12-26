part of '../../app/app.dart';

/// Edge-to-edge rows (docs/design/DESIGN_SYSTEM.md, "Page gutter and
/// edge-to-edge rows"; D14).
///
/// A page used to pad its whole scroll view, so every sideways row was a
/// window inset by the gutter and cards were cut at that line. Now the page
/// pads only top and bottom and puts the gutter in a [PageGutter]. Ordinary
/// blocks take it as padding ([Gutter]); rows that scroll sideways run the
/// full width and use it as padding inside their scroll view, so it scrolls
/// away with the cards. It cannot be done by letting a row overflow a padded
/// page: Flutter delivers a touch only inside every ancestor's box, so a
/// swipe that starts in the gutter would go nowhere.

/// The horizontal gutter still owed to content below this point. Zero when
/// no page provides one, or once a [Gutter] has applied it.
class PageGutter extends InheritedWidget {
  const PageGutter({super.key, required this.inset, required super.child});

  /// Each side, in logical pixels.
  final double inset;

  /// The gutter a phone page uses.
  static const phone = Space.s16;

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PageGutter>()?.inset ?? 0;

  /// The padding a sideways scroll view puts around its items.
  static EdgeInsets scrollPadding(BuildContext context) =>
      EdgeInsets.symmetric(horizontal: of(context));

  @override
  bool updateShouldNotify(PageGutter oldWidget) => oldWidget.inset != inset;
}

/// The gutter a frame ([Page], [DetailFrame] with `edgeToEdge`) gives its
/// body: 16 on phones, the desktop token (24) on the compact desktop.
class FrameGutter extends InheritedWidget {
  const FrameGutter({super.key, required this.gutter, required super.child});
  final double gutter;

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FrameGutter>()?.gutter ??
      PageGutter.phone;

  @override
  bool updateShouldNotify(FrameGutter oldWidget) =>
      oldWidget.gutter != gutter;
}

/// A page's scroll view in its frame: provides the frame's gutter as the
/// [PageGutter] its children are paid from. Put it under the frame (it
/// reads [FrameGutter] where it is built).
class GutterScope extends StatelessWidget {
  const GutterScope({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      PageGutter(inset: FrameGutter.of(context), child: child);
}

/// Marks a widget that runs edge to edge in a guttered page and applies
/// [PageGutter] itself: inside its sideways scroll view, and as padding on
/// anything else it shows (a section title, a desktop grid).
abstract interface class EdgeToEdge {}

/// Pads [child] by the gutter still owed, and tells what is inside that it
/// is paid.
class Gutter extends StatelessWidget {
  const Gutter({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final inset = PageGutter.of(context);
    if (inset == 0) return child;
    return Padding(
        padding: EdgeInsets.symmetric(horizontal: inset),
        child: PageGutter(inset: 0, child: child));
  }
}

/// A page's children: each gets the gutter, except [EdgeToEdge] rows.
List<Widget> guttered(Iterable<Widget> children) => [
      for (final child in children)
        child is EdgeToEdge ? child : Gutter(child: child),
    ];

/// A page scroll view's own padding once its children carry the gutter:
/// [pageInsets] without the sides.
EdgeInsets pageListInsets(BuildContext context) =>
    pageInsets(context).copyWith(left: 0, right: 0);

/// [pagePadding] (16, 8, 16, 16) without the sides, for pages without the floating player.
const pageListPadding = EdgeInsets.fromLTRB(0, 8, 0, 16);

/// A one-off edge-to-edge row in a guttered page: [builder] gets a context
/// that sees the page's [PageGutter], to pad its own sideways scroll view
/// with [PageGutter.scrollPadding].
class Bleed extends StatelessWidget implements EdgeToEdge {
  const Bleed({super.key, required this.builder});
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) => builder(context);
}
