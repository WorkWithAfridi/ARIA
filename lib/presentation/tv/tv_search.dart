part of '../../app/app.dart';

/// Search on TV (docs/TV.md §5.6–§5.7): the field at the top (select opens
/// the system keyboard on a hidden text field, the mic asks for voice),
/// recent searches and suggestions one select away, and results as shelves.
class TvSearchPage extends StatefulWidget {
  const TvSearchPage({super.key, required this.s});
  final MusicSession s;

  /// Bumped by the remote's Search key: the page focuses its field.
  static final focusRequests = ValueNotifier<int>(0);

  @override
  State<TvSearchPage> createState() => _TvSearchPageState();
}

class _TvSearchPageState extends State<TvSearchPage> {
  MusicSession get s => widget.s;
  late final _text = TextEditingController(text: s.search.state.query);
  final _field = FocusNode(debugLabel: 'tv-search-field');

  @override
  void initState() {
    super.initState();
    TvSearchPage.focusRequests.addListener(_focusField);
  }

  void _focusField() => _field.requestFocus();

  void _submit(String value) {
    final query = value.trim();
    _field.requestFocus();
    if (query.isEmpty) return;
    _text.text = query;
    unawaited(s.search.submit(query));
  }

  Future<void> _voice() async {
    final spoken = await TvPlatform.voiceSearch();
    if (!mounted || spoken == null) return;
    _submit(spoken);
  }

  @override
  void dispose() {
    TvSearchPage.focusRequests.removeListener(_focusField);
    _field.dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.search, SessionAspect.preferences],
      builder: (context) {
        final state = s.search.state;
        return TvPage(
            title: 'Search',
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                      padding: const EdgeInsets.fromLTRB(TvShell.gutter, 0,
                          TvTokens.safeHorizontal, Space.s16),
                      child: TvRegion(
                          debugLabel: 'search-field',
                          child: Row(children: [
                            Expanded(
                                child: TvSearchField(
                                    key: const ValueKey('tv-search-field'),
                                    controller: _text,
                                    focusNode: _field,
                                    autofocus: true,
                                    hint: 'Songs, artists, albums',
                                    label: 'Search. Select to type.',
                                    onChanged: s.search.query,
                                    onSubmitted: _submit)),
                            const SizedBox(width: Space.s12),
                            TvButton(
                                key: const ValueKey('tv-search-voice'),
                                label: 'Voice search',
                                icon: 'waveform',
                                iconOnly: true,
                                onSelect: () => unawaited(_voice())),
                            const SizedBox(width: Space.s12),
                            TvButton(
                                key: const ValueKey('tv-search-phone'),
                                label: 'Send from phone',
                                icon: 'device-mobile',
                                iconOnly: true,
                                onSelect: () =>
                                    unawaited(showTvSendFromPhone(context, s))),
                          ]))),
                  Expanded(
                      child: SingleChildScrollView(
                          padding: const EdgeInsets.only(
                              bottom: TvTokens.safeVertical),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: state.submitted
                                  ? _results(context, state)
                                  : _suggestions(context, state)))),
                ]));
      });

  Widget _chips(String title, List<String> values, String keyPrefix) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
            padding: const EdgeInsets.symmetric(horizontal: TvShell.gutter),
            child: TvSectionTitle(title)),
        TvRegion(
            debugLabel: keyPrefix,
            child: SizedBox(
                height: TvButton.height + Space.s16,
                child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(TvShell.gutter, Space.s8,
                        TvTokens.safeHorizontal, Space.s8),
                    children: [
                      for (final (i, value) in values.indexed) ...[
                        if (i > 0) const SizedBox(width: Space.s12),
                        TvButton(
                            key: ValueKey('$keyPrefix-$value'),
                            label: value,
                            onSelect: () => _submit(value)),
                      ],
                    ]))),
        const SizedBox(height: Space.s16),
      ]);

  List<Widget> _suggestions(BuildContext context, SearchState state) => [
        if (state.suggestions.isNotEmpty)
          _chips('Suggestions', state.suggestions, 'tv-suggestion'),
        if (state.related.isNotEmpty)
          TvSongShelf(
              s: s,
              title: 'Songs',
              tracks: state.related,
              source: QueueSource('Search', state.query)),
        if (state.query.isEmpty && state.history.isNotEmpty)
          _chips(
              'Recent searches', state.history.take(12).toList(), 'tv-recent'),
        if (state.query.isEmpty && state.recentItems.isNotEmpty)
          _hitShelf(context, 'Recently opened', state.recentItems),
      ];

  List<Widget> _results(BuildContext context, SearchState state) {
    if (state.loading && state.results.isEmpty && state.items.isEmpty) {
      return const [
        Padding(
            padding: EdgeInsets.all(Space.s32),
            child: Center(child: CircularProgressIndicator())),
      ];
    }
    if (state.error.isNotEmpty) {
      return [
        Padding(
            padding: const EdgeInsets.symmetric(horizontal: TvShell.gutter),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(state.error, style: TvType.meta(context)),
              const SizedBox(height: Space.s12),
              TvRegion(
                  child: TvButton(
                      label: 'Retry',
                      icon: 'arrow-clockwise',
                      onSelect: () => unawaited(s.search.retry()))),
            ])),
      ];
    }
    final hits = state.items.where((hit) => hit.kind != 'song').toList();
    final top = hits.where((hit) => hit.topResult).toList();
    final groups = <String, List<SearchHit>>{};
    for (final hit in hits.where((hit) => !hit.topResult)) {
      final title = switch (hit.kind) {
        'album' => 'Albums',
        'artist' || 'profile' => 'Artists',
        'playlist' => 'Playlists',
        _ => '',
      };
      if (title.isEmpty) continue;
      groups.putIfAbsent(title, () => []).add(hit);
    }
    final nothing = state.results.isEmpty && hits.isEmpty;
    return [
      if (top.isNotEmpty) _hitShelf(context, 'Top result', top),
      if (state.results.isNotEmpty)
        TvSongShelf(
            s: s,
            title: 'Songs',
            tracks: state.results,
            source: QueueSource('Search', state.query)),
      for (final title in const ['Artists', 'Albums', 'Playlists'])
        if (groups[title] != null) _hitShelf(context, title, groups[title]!),
      if (nothing)
        Padding(
            padding: const EdgeInsets.symmetric(horizontal: TvShell.gutter),
            child: Text('No results for “${state.query}”',
                style: TvType.meta(context))),
    ];
  }

  Widget _hitShelf(BuildContext context, String title, List<SearchHit> hits) =>
      Padding(
          padding: const EdgeInsets.only(bottom: Space.s16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
                padding: const EdgeInsets.symmetric(horizontal: TvShell.gutter),
                child: TvSectionTitle(title)),
            TvShelf(
                debugLabel: title,
                padding: TvShell.shelfPadding,
                height: TvShell.shelfHeight,
                itemCount: hits.length,
                itemBuilder: (context, index, node) {
                  final hit = hits[index];
                  final song = hit.song;
                  return TvCard(
                      focusNode: node,
                      song: hit.artworkUrl == null ? song : null,
                      artworkUrl: hit.artworkUrl,
                      title: hit.title,
                      subtitle: hit.subtitle,
                      circle: hit.kind == 'artist' || hit.kind == 'profile',
                      icon: hit.kind == 'artist' ? 'user' : 'vinyl-record',
                      onSelect: () {
                        if (song != null) {
                          s.rememberSearchHit(hit);
                          s.play(song);
                        } else {
                          _openSearchHit(context, s, hit);
                        }
                      },
                      onMenu: song == null
                          ? null
                          : () => showTvTrackActions(context, s, song));
                }),
          ]));
}

/// A text field for the remote (docs/TV.md §5.7). The tile is what focus
/// lands on; select opens the system keyboard on a hidden [TextField], and
/// focus comes back to the tile when the keyboard closes. Typing straight
/// into a focused field fights the D-pad (flutter#147772).
///
/// The keyboard counts as closed only after it has reported its space once:
/// the first metrics after opening still say zero while the keyboard
/// animates in, and closing on them hid it at once (Gboard on Google TV).
/// Keyboards that never report space are closed by an arrow or Back that
/// reaches the hidden field, since an open keyboard takes those itself.
class TvSearchField extends StatefulWidget {
  const TvSearchField({
    super.key,
    required this.controller,
    required this.hint,
    required this.onSubmitted,
    this.label,
    this.onChanged,
    this.focusNode,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String hint;

  /// For screen readers; defaults to the hint.
  final String? label;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String> onSubmitted;

  /// The tile's node, for callers that move focus to it.
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  State<TvSearchField> createState() => _TvSearchFieldState();
}

class _TvSearchFieldState extends State<TvSearchField>
    with WidgetsBindingObserver {
  // Out of traversal: only select on the tile reaches it.
  late final _input = FocusNode(
      debugLabel: 'tv-search-input',
      skipTraversal: true,
      onKeyEvent: _inputKey);
  FocusNode? _ownTile;
  FocusNode get _tile =>
      widget.focusNode ??
      (_ownTile ??= FocusNode(debugLabel: 'tv-search-tile'));

  /// The keyboard was asked for and the hidden field holds focus.
  bool _keyboard = false;

  /// The keyboard has reported its space since it was asked for.
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _input.addListener(_inputFocus);
  }

  void _inputFocus() {
    if (!_input.hasFocus && _keyboard) {
      setState(() {
        _keyboard = false;
        _shown = false;
      });
    }
  }

  @override
  void didChangeMetrics() {
    if (!_keyboard) return;
    final views = WidgetsBinding.instance.platformDispatcher.views;
    if (views.isEmpty) return;
    if (views.first.viewInsets.bottom > 0) {
      _shown = true;
    } else if (_shown && _input.hasFocus) {
      // Back on the remote closed it without a submit.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _input.hasFocus) _close();
      });
    }
  }

  /// An open keyboard takes the D-pad and Back; one that reaches the hidden
  /// field means the keyboard is gone, so focus returns to the tile.
  KeyEventResult _inputKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.goBack ||
        key == LogicalKeyboardKey.escape) {
      _close();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _open() {
    setState(() {
      _keyboard = true;
      _shown = false;
    });
    _input.requestFocus();
    unawaited(SystemChannels.textInput.invokeMethod<void>('TextInput.show'));
  }

  void _close() {
    setState(() {
      _keyboard = false;
      _shown = false;
    });
    _tile.requestFocus();
  }

  void _submit(String value) {
    _close();
    widget.onSubmitted(value);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _input
      ..removeListener(_inputFocus)
      ..dispose();
    _ownTile?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final studio = context.studio;
    final text = widget.controller;
    return Stack(children: [
      // The hidden field the keyboard types into.
      Positioned(
          left: 0,
          top: 0,
          width: 1,
          height: 1,
          child: Opacity(
              opacity: 0,
              child: ExcludeSemantics(
                  child: TextField(
                      key: const ValueKey('tv-search-input'),
                      controller: text,
                      focusNode: _input,
                      textInputAction: TextInputAction.search,
                      onChanged: widget.onChanged,
                      onSubmitted: _submit,
                      onTapOutside: (_) => _close())))),
      TvFocusable(
          focusNode: _tile,
          autofocus: widget.autofocus,
          // Too wide to grow: the outline marks focus.
          scale: 1,
          radius: 28,
          label: widget.label ?? widget.hint,
          onSelect: _open,
          builder: (context, focused) => Container(
              height: 56,
              padding: const EdgeInsets.symmetric(horizontal: Space.s20),
              decoration: BoxDecoration(
                  color: studio.surfaceInteractive,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(
                      color: _keyboard ? studio.foreground : studio.border)),
              child: Row(children: [
                const PhosphorAssetIcon(
                    name: 'magnifying-glass', size: 22, fixed: true),
                const SizedBox(width: Space.s12),
                Expanded(
                    child: ListenableBuilder(
                        listenable: text,
                        builder: (context, _) => Text(
                            text.text.isEmpty ? widget.hint : text.text,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TvType.body(context).copyWith(
                                color: text.text.isEmpty
                                    ? studio.foregroundMuted
                                    : studio.foreground)))),
              ]))),
    ]);
  }
}
