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

class _TvSearchPageState extends State<TvSearchPage>
    with WidgetsBindingObserver {
  MusicSession get s => widget.s;
  late final _text = TextEditingController(text: s.search.state.query);
  // Out of traversal: only select on the field tile reaches it.
  final _input = FocusNode(debugLabel: 'tv-search-input', skipTraversal: true);
  final _field = FocusNode(debugLabel: 'tv-search-field');
  bool _keyboard = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    TvSearchPage.focusRequests.addListener(_focusField);
    _input.addListener(_inputFocus);
  }

  void _focusField() => _field.requestFocus();

  void _inputFocus() {
    if (!_input.hasFocus && _keyboard) setState(() => _keyboard = false);
  }

  /// Back on the remote closes the keyboard without a submit; the hidden
  /// field would keep focus and swallow the arrows (flutter#147772), so
  /// focus goes back to the field tile.
  @override
  void didChangeMetrics() {
    final views = WidgetsBinding.instance.platformDispatcher.views;
    if (views.isEmpty) return;
    final open = views.first.viewInsets.bottom > 0;
    if (!open && _keyboard && _input.hasFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _input.hasFocus) _closeKeyboard();
      });
    }
  }

  void _openKeyboard() {
    setState(() => _keyboard = true);
    _input.requestFocus();
    unawaited(SystemChannels.textInput.invokeMethod<void>('TextInput.show'));
  }

  void _closeKeyboard() {
    setState(() => _keyboard = false);
    _field.requestFocus();
  }

  void _submit(String value) {
    final query = value.trim();
    _closeKeyboard();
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
    WidgetsBinding.instance.removeObserver(this);
    TvSearchPage.focusRequests.removeListener(_focusField);
    _input
      ..removeListener(_inputFocus)
      ..dispose();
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
        final studio = context.studio;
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
                                child: Stack(children: [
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
                                              key: const ValueKey(
                                                  'tv-search-input'),
                                              controller: _text,
                                              focusNode: _input,
                                              textInputAction:
                                                  TextInputAction.search,
                                              onChanged: s.search.query,
                                              onSubmitted: _submit,
                                              onTapOutside: (_) =>
                                                  _closeKeyboard())))),
                              TvFocusable(
                                  key: const ValueKey('tv-search-field'),
                                  focusNode: _field,
                                  autofocus: true,
                                  // Too wide to grow: the outline marks focus.
                                  scale: 1,
                                  radius: 28,
                                  label: 'Search. Select to type.',
                                  onSelect: _openKeyboard,
                                  builder: (context, focused) => Container(
                                      height: 56,
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: Space.s20),
                                      decoration: BoxDecoration(
                                          color: studio.surfaceInteractive,
                                          borderRadius:
                                              BorderRadius.circular(28),
                                          border: Border.all(
                                              color: _keyboard
                                                  ? studio.foreground
                                                  : studio.border)),
                                      child: Row(children: [
                                        const PhosphorAssetIcon(
                                            name: 'magnifying-glass',
                                            size: 22,
                                            fixed: true),
                                        const SizedBox(width: Space.s12),
                                        Expanded(
                                            child: ListenableBuilder(
                                                listenable: _text,
                                                builder: (context, _) => Text(
                                                    _text.text.isEmpty
                                                        ? 'Songs, artists, albums'
                                                        : _text.text,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TvType.body(context)
                                                        .copyWith(
                                                            color: _text.text
                                                                    .isEmpty
                                                                ? studio
                                                                    .foregroundMuted
                                                                : studio
                                                                    .foreground)))),
                                      ]))),
                            ])),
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
