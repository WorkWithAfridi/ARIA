part of '../../app/app.dart';

/// Onboarding on TV (docs/TV.md §5.6): the same two steps as the phone.
/// The welcome has one button. The taste step has a search field for
/// artists and songs, genre chips and a grid of artists to pick with select
/// ("Trending worldwide" works unchanged); then Continue builds Home.
/// Building shows the phone's progress screen.
extension _TvIntro on _IntroFlowState {
  Widget tvBody(BuildContext context) =>
      BlocBuilder<IntroViewModel, IntroState>(
          bloc: vm,
          builder: (context, state) {
            final page = state.page;
            final Widget content = state.seeding
                ? _IntroBuilding(key: const ValueKey('building'), state: state)
                : page == IntroStep.welcome.index
                    ? _TvIntroWelcome(
                        key: const ValueKey('tv-welcome'),
                        onStart: () => go(IntroStep.taste.index))
                    : _TvIntroTaste(
                        key: const ValueKey('tv-taste'), vm: vm, state: state);
            return PopScope(
                canPop: page == 0 && !state.seeding,
                onPopInvokedWithResult: (popped, _) {
                  if (!popped && !state.seeding && page > 0) go(page - 1);
                },
                child: Scaffold(
                    backgroundColor: context.studio.canvas,
                    body: Stack(fit: StackFit.expand, children: [
                      if (page == 0 && !state.seeding) const _IntroBackdrop(),
                      Padding(
                          padding: TvTokens.safe,
                          child: AnimatedSwitcher(
                              duration: motionDuration(
                                  context, StudioMotion.navigation),
                              child: content)),
                    ])));
          });
}

class _TvIntroWelcome extends StatelessWidget {
  const _TvIntroWelcome({super.key, required this.onStart});
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) => Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Brand(fontSize: 28),
                const SizedBox(height: Space.s24),
                Text('Music that learns what you love',
                    style: TvType.display(context)),
                const SizedBox(height: Space.s12),
                Text(
                    'Pick a few artists and ARIA builds your Home. Use the remote to move, OK to choose.',
                    style: TvType.body(context)
                        .copyWith(color: context.studio.foregroundSecondary)),
                const SizedBox(height: Space.s32),
                TvRegion(
                    child: TvButton(
                        key: const ValueKey('tv-intro-start'),
                        label: 'Get started',
                        icon: 'arrow-right',
                        autofocus: true,
                        onSelect: onStart)),
              ])));
}

class _TvIntroTaste extends StatefulWidget {
  const _TvIntroTaste({super.key, required this.vm, required this.state});
  final IntroViewModel vm;
  final IntroState state;

  @override
  State<_TvIntroTaste> createState() => _TvIntroTasteState();
}

class _TvIntroTasteState extends State<_TvIntroTaste> {
  late final _query = TextEditingController(text: widget.state.query);

  IntroViewModel get vm => widget.vm;
  IntroState get state => widget.state;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final picked = {for (final artist in state.pickedArtists) artist.id};
    final artists = state.gridArtists;
    // The same two-letter threshold as the phone and the view model.
    final searching = state.query.trim().length >= 2;
    return TvInitialFocus(
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Pick artists you love', style: TvType.title(context)),
          Text(
              state.pickCount == 0
                  ? 'Choose a few to start your Home'
                  : '${state.pickCount} picked',
              style: TvType.meta(context)),
        ])),
        TvRegion(
            debugLabel: 'intro-actions',
            child: Row(children: [
              TvButton(
                  label: 'Skip',
                  onSelect: () => unawaited(vm.continueWithoutPicks())),
              const SizedBox(width: Space.s12),
              TvButton(
                  key: const ValueKey('tv-intro-continue'),
                  label: 'Continue',
                  icon: 'arrow-right',
                  onSelect: state.canContinueTaste
                      ? () => unawaited(vm.finish())
                      : null),
            ])),
      ]),
      const SizedBox(height: Space.s16),
      TvRegion(
          debugLabel: 'intro-search',
          child: TvSearchField(
              key: const ValueKey('tv-intro-search'),
              controller: _query,
              hint: 'Search artists or songs',
              label: 'Search artists or songs. Select to type.',
              onChanged: vm.searchSongs,
              onSubmitted: (value) =>
                  vm.searchSongs(value, immediately: true))),
      const SizedBox(height: Space.s12),
      if (searching)
        Expanded(child: _TvIntroResults(vm: vm, state: state))
      else ...[
        if (state.genres.isNotEmpty)
          TvRegion(
              debugLabel: 'intro-genres',
              child: SizedBox(
                  height: TvButton.height + Space.s16,
                  child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(vertical: Space.s8),
                      children: [
                        for (final (i, genre) in state.genres.indexed) ...[
                          if (i > 0) const SizedBox(width: Space.s12),
                          TvButton(
                              label: genre.title,
                              selected: state.genre == genre,
                              onSelect: () => unawaited(vm.selectGenre(genre))),
                        ],
                      ]))),
        const SizedBox(height: Space.s8),
        Expanded(
            child: state.gridLoading && artists.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : artists.isEmpty
                    ? Text(
                        state.error.isEmpty
                            ? 'No artists to show. Skip, and Home learns as you listen.'
                            : state.error,
                        style: TvType.meta(context))
                    : LayoutBuilder(
                        builder: (context, box) => TvGrid(
                            debugLabel: 'intro-artists',
                            columns: tvGridColumns(box.maxWidth - Space.s24,
                                spacing: Space.s24),
                            itemCount: artists.length,
                            mainExtent: TvTokens.card + 64,
                            spacing: Space.s24,
                            padding: const EdgeInsets.all(Space.s12),
                            itemBuilder: (context, index, node) {
                              final artist = artists[index];
                              final selected = picked.contains(artist.id);
                              return Align(
                                  alignment: Alignment.topLeft,
                                  child: TvCard(
                                      focusNode: node,
                                      artworkUrl: artist.artworkUrl,
                                      icon: 'user',
                                      circle: true,
                                      title: artist.title,
                                      subtitle: selected ? 'Picked' : '',
                                      onSelect: () =>
                                          unawaited(vm.toggleArtist(artist))));
                            }))),
      ],
    ]));
  }
}

/// Search results in the taste step: artists to pick as a shelf, songs as
/// rows. Select picks or unpicks, like the phone's list.
class _TvIntroResults extends StatelessWidget {
  const _TvIntroResults({required this.vm, required this.state});
  final IntroViewModel vm;
  final IntroState state;

  @override
  Widget build(BuildContext context) {
    final artists = state.artistResults;
    final songs = state.results;
    final nothing = !state.searching &&
        state.searched &&
        state.error.isEmpty &&
        artists.isEmpty &&
        songs.isEmpty;
    return SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: Space.s24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (state.searching && artists.isEmpty && songs.isEmpty)
            const Padding(
                padding: EdgeInsets.all(Space.s32),
                child: Center(child: CircularProgressIndicator())),
          if (state.error.isNotEmpty && songs.isEmpty) ...[
            Text(state.error, style: TvType.meta(context)),
            const SizedBox(height: Space.s12),
            TvRegion(
                child: TvButton(
                    label: 'Retry search',
                    icon: 'arrow-clockwise',
                    onSelect: state.searching
                        ? null
                        : () =>
                            vm.searchSongs(state.query, immediately: true))),
          ],
          if (nothing)
            Text('Nothing found. Try another name.',
                style: TvType.meta(context)),
          if (artists.isNotEmpty) ...[
            const TvSectionTitle('Artists'),
            TvShelf(
                debugLabel: 'intro-search-artists',
                padding: const EdgeInsets.symmetric(
                    horizontal: Space.s12, vertical: Space.s12),
                height: TvShell.shelfHeight,
                itemCount: artists.length,
                itemBuilder: (context, index, node) {
                  final artist = artists[index];
                  return TvCard(
                      key: ValueKey('tv-intro-artist-${artist.id}'),
                      focusNode: node,
                      artworkUrl: artist.artworkUrl,
                      icon: 'user',
                      circle: true,
                      title: artist.title,
                      subtitle: state.isPicked(artist) ? 'Picked' : '',
                      onSelect: () => unawaited(vm.toggleArtist(artist)));
                }),
            const SizedBox(height: Space.s16),
          ],
          if (songs.isNotEmpty) ...[
            const TvSectionTitle('Songs'),
            // Rows grow 2% on focus; the inset keeps them inside the scroll
            // view's clip.
            TvRegion(
                debugLabel: 'intro-search-songs',
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.s20),
                  child: Column(children: [
                    for (final song in songs)
                      Builder(builder: (context) {
                        final picked =
                            state.pickedSongs.any((p) => p.id == song.id);
                        final artist = song.artist.trim();
                        return TvRow(
                            key: ValueKey('tv-intro-song-${song.id}'),
                            song: song,
                            liked: picked,
                            subtitle: picked
                                ? (artist.isEmpty
                                    ? 'Picked'
                                    : 'Picked · $artist')
                                : null,
                            onSelect: () => vm.selectSong(song));
                      }),
                  ]),
                )),
          ],
        ]));
  }
}
