part of '../../app/app.dart';

/// Opens "Send from phone" (docs/TV.md T7): a code to scan, and a page on
/// the phone that sends a search, a playlist link or a backup file here.
Future<void> showTvSendFromPhone(BuildContext context, MusicSession s,
        {Future<PhoneRelay?> Function()? start}) =>
    showTvPanel<void>(context,
        title: 'Send from phone',
        width: 520,
        builder: (_) => TvSendFromPhone(s: s, start: start));

class TvSendFromPhone extends StatefulWidget {
  const TvSendFromPhone({super.key, required this.s, this.start});
  final MusicSession s;

  /// Starts the relay; tests pass a fake.
  final Future<PhoneRelay?> Function()? start;

  @override
  State<TvSendFromPhone> createState() => _TvSendFromPhoneState();
}

enum _RelayState { starting, ready, offline }

class _TvSendFromPhoneState extends State<TvSendFromPhone> {
  MusicSession get s => widget.s;
  PhoneRelay? _relay;
  StreamSubscription<PhoneMessage>? _messages;
  StreamSubscription<PlaylistImportState>? _import;
  _RelayState _state = _RelayState.starting;

  /// What happened to the last thing the phone sent.
  String? _result;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    PhoneRelay? relay;
    try {
      relay = await (widget.start ?? PhoneRelay.start)();
    } on Object {
      relay = null;
    }
    if (!mounted) {
      unawaited(relay?.close());
      return;
    }
    setState(() {
      _relay = relay;
      _state = relay == null ? _RelayState.offline : _RelayState.ready;
    });
    _messages = relay?.messages.listen(receive);
  }

  /// Handles one message: a backup is restored, a playlist link imported,
  /// and anything else searched for.
  void receive(PhoneMessage message) {
    final text = message.text;
    if (message.file || MusicSession.previewBackup(text) != null) {
      final result = s.importLibrary(text);
      setState(() => _result = result == null
          ? 'That file is not a ARIA backup.'
          : result.isEmpty
              ? result.summary
              : 'Restored: ${result.summary}.');
      return;
    }
    if (PlaylistImportLink.parse(text) != null) {
      _importPlaylist(text);
      return;
    }
    final navigator = Navigator.of(context);
    navigator.popUntil((route) => route.isFirst);
    s.selectTab(NavigationViewModel.search);
    unawaited(s.search.submit(text));
    WidgetsBinding.instance
        .addPostFrameCallback((_) => TvSearchPage.focusRequests.value++);
  }

  void _importPlaylist(String link) {
    final import = s.playlistImport;
    unawaited(_import?.cancel());
    import.reset();
    setState(() => _result = 'Importing the playlist…');
    _import = import.stream.listen((state) {
      if (!mounted) return;
      switch (state.status) {
        case PlaylistImportStatus.review:
          // No one is at the phone's review list here: keep the unsure
          // matches, as the dialog does when nothing is unticked.
          import.confirm();
        case PlaylistImportStatus.done:
          setState(() => _result = 'Added “${state.playlist}” to Library.');
        case PlaylistImportStatus.failed:
          setState(() => _result = state.error);
        case PlaylistImportStatus.loading || PlaylistImportStatus.matching:
          setState(() => _result = state.title.isEmpty
              ? 'Importing the playlist…'
              : 'Importing “${state.title}”…');
        case PlaylistImportStatus.idle:
          break;
      }
    });
    unawaited(import.start(link));
  }

  @override
  void dispose() {
    unawaited(_messages?.cancel());
    unawaited(_import?.cancel());
    unawaited(_relay?.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final studio = context.studio;
    final relay = _relay;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(
          'Scan the code with your phone, or open the address in its '
          'browser. Both need the same Wi-Fi.',
          style: TvType.body(context).copyWith(color: studio.foregroundMuted)),
      const SizedBox(height: Space.s24),
      Expanded(
          child: switch (_state) {
        _RelayState.starting => const Center(
            child: SizedBox.square(
                dimension: 32,
                child: CircularProgressIndicator(strokeWidth: 2))),
        _RelayState.offline => Text(
            'This TV is not on a local network. Connect it to Wi-Fi or '
            'Ethernet and try again.',
            style: TvType.body(context)),
        _RelayState.ready =>
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Flexible(
                child: AspectRatio(
                    aspectRatio: 1,
                    child: Container(
                        padding: const EdgeInsets.all(Space.s12),
                        decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(Radii.card)),
                        child: TvQrCode(
                            data: relay!.url,
                            semanticLabel: 'Code for ${relay.url}')))),
            const SizedBox(height: Space.s16),
            SelectableText(relay.url,
                key: const ValueKey('tv-send-url'),
                style: TvType.body(context)),
          ]),
      }),
      if (_result != null) ...[
        const SizedBox(height: Space.s16),
        Text(_result!,
            key: const ValueKey('tv-send-result'),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TvType.body(context)),
      ],
      const SizedBox(height: Space.s16),
      TvButton(
          label: 'Done',
          autofocus: true,
          onSelect: () => Navigator.of(context).maybePop()),
    ]);
  }
}

/// A QR code drawn dark on whatever light surface holds it. Scanners need
/// true black on white, so the code and its plate don't follow the theme.
class TvQrCode extends StatelessWidget {
  const TvQrCode({super.key, required this.data, this.semanticLabel});
  final String data;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final image = QrImage(QrCode(
        payload: QrPayload.fromString(data),
        errorCorrectLevel: QrErrorCorrectLevel.medium));
    return Semantics(
        label: semanticLabel,
        image: true,
        child: CustomPaint(painter: _QrPainter(image), size: Size.infinite));
  }
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.image);
  final QrImage image;

  @override
  void paint(Canvas canvas, Size size) {
    final count = image.moduleCount;
    final cell = size.shortestSide / count;
    final paint = Paint()
      ..color = Colors.black
      ..isAntiAlias = false;
    for (var row = 0; row < count; row++) {
      for (var col = 0; col < count; col++) {
        if (image.isDark(row, col)) {
          canvas.drawRect(
              Rect.fromLTWH(col * cell, row * cell, cell + .5, cell + .5),
              paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.image != image;
}
