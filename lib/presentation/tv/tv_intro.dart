part of '../../app/app.dart';

/// Onboarding on TV (docs/TV.md §5.6): the same two steps as the phone.
/// The welcome has one button. The taste step has genre chips and a grid of
/// artists to pick with select ("Trending worldwide" works unchanged); then
/// Continue builds Home. Building shows the phone's progress screen.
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

class _TvIntroTaste extends StatelessWidget {
  const _TvIntroTaste({super.key, required this.vm, required this.state});
  final IntroViewModel vm;
  final IntroState state;

  @override
  Widget build(BuildContext context) {
    final picked = {for (final artist in state.pickedArtists) artist.id};
    final artists = state.gridArtists;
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
                          mainExtent: TvTokens.card + 48,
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
    ]));
  }
}
