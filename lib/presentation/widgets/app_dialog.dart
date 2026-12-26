part of '../../app/app.dart';

/// One button in an [AppDialog]. The dialog picks the widget (ink primary,
/// tonal secondary) so every dialog shares one button grammar.
@immutable
class DialogAction {
  const DialogAction(this.label,
      {required this.onPressed, this.icon, this.key});

  /// Names the action ("Delete", "Create playlist"), never "OK" or "Yes".
  final String label;

  /// Null disables the button.
  final VoidCallback? onPressed;

  /// Optional Phosphor glyph before the label.
  final String? icon;
  final Key? key;

  /// Closes the dialog with [result]: the usual Cancel or Close.
  factory DialogAction.close(BuildContext context,
          {String label = 'Cancel', Object? result, Key? key}) =>
      DialogAction(label,
          key: key, onPressed: () => Navigator.of(context).pop(result));
}

/// Opens an [AppDialog] (or any dialog) with the Studio scrim and motion:
/// a 250 ms rise in, a 180 ms fade out, none with reduced motion.
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) =>
    showDialog<T>(
        context: context,
        barrierDismissible: barrierDismissible,
        animationStyle: AnimationStyle(
            duration: motionDuration(context, StudioMotion.navigation),
            reverseDuration: motionDuration(context, StudioMotion.state)),
        builder: builder);

/// Asks the listener to confirm one action. Returns true only when they
/// chose [confirmLabel]; Cancel, Esc, back and a tap outside return false.
///
/// [icon] heads the dialog (a Phosphor name). [destructive] marks an action
/// that deletes or removes something: the badge turns the negative colour
/// and the label must name what is lost ("Delete", "Remove all").
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  String? message,
  Widget? content,
  String cancelLabel = 'Cancel',
  String? icon,
  bool destructive = false,
  Key? confirmKey,
}) async =>
    await showAppDialog<bool>(
        context: context,
        builder: (dialog) => AppDialog(
            title: title,
            icon: icon,
            destructive: destructive,
            message: message,
            content: content,
            secondary:
                DialogAction.close(dialog, label: cancelLabel, result: false),
            primary: DialogAction(confirmLabel,
                key: confirmKey,
                onPressed: () => Navigator.of(dialog).pop(true)))) ==
    true;

/// The Studio dialog: every popup in ARIA uses it. See
/// docs/design/COMPONENT_CATALOG.md (Dialogs) for the anatomy.
///
/// - Frame: elevated surface, 1 px subtle border, `Radii.sheet` on a phone
///   and `Radii.control` on the compact desktop; flat, on the theme scrim.
/// - Header: an optional [icon] badge (48 dp circle, interactive surface),
///   an H3 [title] and an optional secondary [message].
/// - Body: [content] under the header. Forms and text scroll inside the
///   dialog ([scrollable]); lists pass `scrollable: false` and their own
///   `ListView`, and [bleed] lets their rows run to the dialog's edges.
/// - Actions: [primary] is the ink button, [secondary] the tonal one. On a
///   phone they share the width (secondary left, primary right) and stack,
///   primary on top, when a label would not fit; a lone action fills the
///   width. On the compact desktop they sit at the end, at desktop size.
class AppDialog extends StatelessWidget {
  const AppDialog({
    super.key,
    required this.title,
    this.icon,
    this.message,
    this.content,
    this.primary,
    this.secondary,
    this.destructive = false,
    this.scrollable = true,
    this.bleed = false,
    this.width = 400,
  });

  final String title;
  final String? icon;
  final String? message;
  final Widget? content;
  final DialogAction? primary, secondary;

  /// The primary action deletes or removes: the icon badge is negative.
  final bool destructive;

  /// Wrap [content] in a scroll view. Lists with their own scrolling pass
  /// false.
  final bool scrollable;

  /// Let [content] run edge to edge (list rows pad themselves).
  final bool bleed;

  /// Maximum width. Confirmations 400, pickers 420, forms 480.
  final double width;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final studio = context.studio;
    final compact = _compact;
    final pad = compact ? Space.s20 : Space.s24;
    final radius = BorderRadius.circular(compact ? Radii.control : Radii.sheet);
    final size = MediaQuery.sizeOf(context);
    final hasActions = primary != null || secondary != null;

    final header = Padding(
        padding: EdgeInsets.fromLTRB(pad, pad, pad, 0),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                _DialogBadge(icon: icon!, destructive: destructive),
                const SizedBox(height: Space.s16),
              ],
              Semantics(
                  header: true,
                  child: Text(title,
                      style: compact
                          ? theme.textTheme.titleLarge
                          : theme.textTheme.headlineSmall)),
              if (message != null) ...[
                const SizedBox(height: Space.s8),
                Text(message!,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: studio.foregroundSecondary)),
              ],
            ]));

    Widget? body;
    if (content != null) {
      // Edge-to-edge rows keep their text on the header's line.
      final inset = bleed
          ? ListTileTheme.merge(
              contentPadding: EdgeInsets.symmetric(horizontal: pad),
              child: content!)
          : Padding(
              padding: EdgeInsets.symmetric(horizontal: pad), child: content);
      body = Padding(
          padding: EdgeInsets.only(
              top: message != null || icon != null ? Space.s20 : Space.s16),
          child: DefaultTextStyle.merge(
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: studio.foregroundSecondary),
              child: inset));
    }

    // Forms and text scroll as one with their header, so a short window,
    // large text or the keyboard never squeezes the actions off the dialog.
    // Lists keep the header fixed and scroll their rows.
    final main = scrollable
        ? [
            Flexible(
                child: SingleChildScrollView(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [header, if (body != null) body]))),
          ]
        : [header, if (body != null) Flexible(child: body)];

    final column = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...main,
          if (hasActions)
            Padding(
                padding: EdgeInsets.fromLTRB(pad, Space.s24, pad, pad),
                child: _DialogActions(
                    primary: primary, secondary: secondary, compact: compact))
          else
            SizedBox(height: body != null && bleed ? Space.s8 : pad),
        ]);

    final dialog = Dialog(
        backgroundColor: studio.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        insetPadding: EdgeInsets.symmetric(
            horizontal: compact ? Space.s24 : Space.s16, vertical: Space.s24),
        shape: RoundedRectangleBorder(
            borderRadius: radius, side: BorderSide(color: studio.border)),
        child: ConstrainedBox(
            constraints: BoxConstraints(
                maxWidth: width,
                maxHeight:
                    compact ? min(640, size.height * .85) : size.height * .85),
            child: Semantics(
                scopesRoute: true,
                namesRoute: true,
                explicitChildNodes: true,
                label: title,
                child: column)));
    return _DialogEntrance(child: dialog);
  }
}

/// The dialog rises from 96 % while the route fades it in.
class _DialogEntrance extends StatelessWidget {
  const _DialogEntrance({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final animation = ModalRoute.of(context)?.animation;
    if (animation == null || motionDuration(context) == Duration.zero) {
      return child;
    }
    return ScaleTransition(
        scale: Tween<double>(begin: .96, end: 1).animate(CurvedAnimation(
            parent: animation,
            curve: StudioMotion.enter,
            reverseCurve: StudioMotion.exit)),
        child: child);
  }
}

class _DialogBadge extends StatelessWidget {
  const _DialogBadge({required this.icon, required this.destructive});
  final String icon;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final studio = context.studio;
    return ExcludeSemantics(
        child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
                color: studio.surfaceInteractive, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: PhosphorAssetIcon(
                name: icon,
                size: 24,
                color: destructive ? studio.negative : studio.foreground)));
  }
}

class _DialogActions extends StatelessWidget {
  const _DialogActions(
      {required this.primary, required this.secondary, required this.compact});
  final DialogAction? primary, secondary;
  final bool compact;

  Widget _button(DialogAction action, {required bool ink, bool fill = false}) {
    final label = Text(action.label,
        maxLines: 2,
        textAlign: TextAlign.center,
        overflow: TextOverflow.ellipsis);
    final icon = action.icon == null
        ? null
        : PhosphorAssetIcon(name: action.icon!, size: 20);
    final style = fill
        ? FilledButton.styleFrom(minimumSize: const Size.fromHeight(48))
        : null;
    final Widget button = ink
        ? icon == null
            ? FilledButton(
                key: action.key,
                style: style,
                onPressed: action.onPressed,
                child: label)
            : FilledButton.icon(
                key: action.key,
                style: style,
                onPressed: action.onPressed,
                icon: icon,
                label: label)
        : icon == null
            ? FilledButton.tonal(
                key: action.key,
                style: style,
                onPressed: action.onPressed,
                child: label)
            : FilledButton.tonalIcon(
                key: action.key,
                style: style,
                onPressed: action.onPressed,
                icon: icon,
                label: label);
    return button;
  }

  @override
  Widget build(BuildContext context) {
    final primary = this.primary, secondary = this.secondary;
    if (compact) {
      return Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        if (secondary != null) _button(secondary, ink: false),
        if (secondary != null && primary != null)
          const SizedBox(width: Space.s8),
        if (primary != null) _button(primary, ink: true),
      ]);
    }
    if (primary == null || secondary == null) {
      final only = primary ?? secondary!;
      return _button(only, ink: primary != null, fill: true);
    }
    return LayoutBuilder(builder: (context, box) {
      // Side by side when both labels fit half the width on one line.
      final style = Theme.of(context).textTheme.labelLarge;
      final scaler = MediaQuery.textScalerOf(context);
      double widthOf(DialogAction action) {
        final painter = TextPainter(
            text: TextSpan(text: action.label, style: style),
            textScaler: scaler,
            textDirection: Directionality.of(context),
            maxLines: 1)
          ..layout();
        final extent =
            painter.width + (action.icon == null ? 0 : 28) + 2 * Space.s24;
        painter.dispose();
        return extent;
      }

      final half = (box.maxWidth - Space.s8) / 2;
      final fits = widthOf(primary) <= half && widthOf(secondary) <= half;
      if (fits) {
        return Row(children: [
          Expanded(child: _button(secondary, ink: false, fill: true)),
          const SizedBox(width: Space.s8),
          Expanded(child: _button(primary, ink: true, fill: true)),
        ]);
      }
      return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _button(primary, ink: true, fill: true),
            const SizedBox(height: Space.s8),
            _button(secondary, ink: false, fill: true),
          ]);
    });
  }
}
