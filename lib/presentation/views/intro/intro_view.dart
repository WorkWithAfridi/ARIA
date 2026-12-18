part of '../../../app/app.dart';

class EntryPage extends StatefulWidget {
  const EntryPage({super.key, required this.s});
  final MusicSession s;
  @override
  State<EntryPage> createState() => _EntryPageState();
}

class _EntryPageState extends State<EntryPage> {
  @override
  void initState() {
    super.initState();
    widget.s.intro.initialize(widget.s.ready);
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<IntroViewModel, IntroState>(
      bloc: widget.s.intro,
      builder: (context, state) => AnimatedSwitcher(
          duration: motionDuration(context, 320),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          layoutBuilder: (current, previous) =>
              Stack(fit: StackFit.expand, children: [
                for (final child in previous) IgnorePointer(child: child),
                if (current != null) current,
              ]),
          child: state.loading
              ? SplashPage(key: const ValueKey('splash'), s: widget.s)
              : state.complete
                  ? Shell(key: const ValueKey('app'), state: widget.s)
                  : IntroFlow(key: const ValueKey('intro'), s: widget.s)));
}

class SplashPage extends StatelessWidget {
  const SplashPage({super.key, required this.s});
  final MusicSession s;

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.track],
      builder: (context) {
        final hasSavedTrack = s.hasCurrent;
        return Scaffold(
            backgroundColor: Colors.black,
            body: Stack(fit: StackFit.expand, children: [
              if (hasSavedTrack)
                TrackBackdrop(song: s.current, surfaceColor: Colors.black),
              const Center(child: Brand(showMark: false, fontSize: 24))
            ]));
      });
}

class IntroFlow extends StatefulWidget {
  const IntroFlow({super.key, required this.s});
  final MusicSession s;
  @override
  State<IntroFlow> createState() => _IntroFlowState();
}

class _IntroFlowState extends State<IntroFlow> {
  late final _pages = PageController(initialPage: widget.s.intro.state.page);
  static const titles = [
    'A home that gets you.',
    'Keep what moves you.',
    'Start with one song.'
  ];
  static const descriptions = [
    'Music discovery starts with your taste. Your home brings together familiar favorites and new directions.',
    'Collect favorite songs, make playlists for every mood, and keep a few close for offline listening.',
    'Tell us a song that matches your recent listening vibe. We’ll use it to find music, artists, albums and playlists for your first home.'
  ];
  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void go(int index) {
    if (motionDuration(context) == Duration.zero) {
      _pages.jumpToPage(index);
    } else {
      _pages.animateToPage(index,
          duration: motionDuration(context, 300), curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<IntroViewModel, IntroState>(
      bloc: widget.s.intro,
      builder: (context, state) => Scaffold(
              body: SafeArea(
                  child: Column(children: [
            Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 12, 0),
                child: Row(children: [
                  const Brand(),
                  const Spacer(),
                  if (state.page < 3)
                    TextButton(
                        onPressed: state.seeding ? null : () => go(3),
                        child: const Text('Skip intro'))
                ])),
            Expanded(
                child: PageView.builder(
                    controller: _pages,
                    onPageChanged: widget.s.intro.selectPage,
                    physics: state.seeding
                        ? const NeverScrollableScrollPhysics()
                        : null,
                    itemCount: 4,
                    itemBuilder: (context, index) => index == 3
                        ? _IntroSongPicker(s: widget.s, state: state)
                        : LayoutBuilder(builder: (context, box) {
                            final graphic = IntroArtwork(
                                index: index,
                                active: state.page == index,
                                size: min(box.maxWidth >= 760 ? 300 : 180,
                                    box.maxHeight * .48));
                            final copy = Entrance(
                                key: ValueKey(
                                    'copy-$index-${state.page == index}'),
                                distance: 12,
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment: box.maxWidth >= 760
                                        ? CrossAxisAlignment.start
                                        : CrossAxisAlignment.center,
                                    children: [
                                      Text(titles[index],
                                          textAlign: box.maxWidth >= 760
                                              ? TextAlign.start
                                              : TextAlign.center,
                                          style: Theme.of(context)
                                              .textTheme
                                              .headlineLarge
                                              ?.copyWith(fontSize: 30)),
                                      const SizedBox(height: 12),
                                      Text(descriptions[index],
                                          textAlign: box.maxWidth >= 760
                                              ? TextAlign.start
                                              : TextAlign.center,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium
                                              ?.copyWith(
                                                  height: 1.5,
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .onSurfaceVariant))
                                    ]));
                            return Center(
                                child: SingleChildScrollView(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 24, vertical: 16),
                                    child: ConstrainedBox(
                                        constraints:
                                            const BoxConstraints(maxWidth: 880),
                                        child: box.maxWidth >= 760
                                            ? Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                    graphic,
                                                    const SizedBox(width: 48),
                                                    Flexible(child: copy)
                                                  ])
                                            : Column(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                    graphic,
                                                    const SizedBox(height: 28),
                                                    copy
                                                  ]))));
                          }))),
            Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                child: Center(
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 460),
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: List.generate(
                                  4,
                                  (index) => Semantics(
                                      label:
                                          'Introduction page ${index + 1} of 4',
                                      selected: state.page == index,
                                      child: InkWell(
                                          borderRadius:
                                              BorderRadius.circular(24),
                                          onTap: state.seeding
                                              ? null
                                              : () => go(index),
                                          child: SizedBox(
                                              width: 40,
                                              height: 40,
                                              child: Center(
                                                  child: AnimatedContainer(
                                                      duration: motionDuration(
                                                          context),
                                                      width: state.page == index
                                                          ? 22
                                                          : 6,
                                                      height: 6,
                                                      decoration: BoxDecoration(
                                                          color: state.page == index
                                                              ? Theme.of(context)
                                                                  .colorScheme
                                                                  .secondary
                                                              : Theme.of(context)
                                                                  .dividerColor,
                                                          borderRadius: BorderRadius.circular(8))))))))),
                          const SizedBox(height: 8),
                          Row(children: [
                            IconButton(
                                tooltip: 'Previous intro page',
                                onPressed: state.page == 0 || state.seeding
                                    ? null
                                    : () => go(state.page - 1),
                                icon: PhosphorAssetIcon.fromMaterialIcon(Icons.arrow_back)),
                            const SizedBox(width: 16),
                            Expanded(
                                child: FilledButton(
                                    onPressed: state.seeding ||
                                            state.page == 3 &&
                                                state.selected == null
                                        ? null
                                        : state.page == 3
                                            ? widget.s.intro.finish
                                            : () => go(state.page + 1),
                                    child: Text(state.seeding
                                        ? 'Preparing…'
                                        : state.page == 3
                                            ? 'Build my home'
                                            : state.page == 2
                                                ? 'Choose a song'
                                                : 'Next'))),
                          ])
                        ]))))
          ]))));
}

class _IntroSongPicker extends StatelessWidget {
  const _IntroSongPicker({required this.s, required this.state});
  final MusicSession s;
  final IntroState state;

  @override
  Widget build(BuildContext context) => Center(
      child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
              children: [
                Text('What’s your recent listening vibe?',
                    style: Theme.of(context).textTheme.headlineMedium),
                const SizedBox(height: 12),
                Text(
                    'Choose a song you’ve had on repeat lately. We’ll build your first mix, artists, albums and playlists around it.',
                    style: Theme.of(context).textTheme.bodyMedium),
                const SizedBox(height: 20),
                TextFormField(
                    initialValue: state.query,
                    enabled: !state.seeding,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                        labelText: 'Song or artist',
                        hintText: 'Find a song that feels like you',
                        prefixIcon: PhosphorAssetIcon.fromMaterialIcon(Icons.search)),
                    onChanged: s.intro.searchSongs,
                    onFieldSubmitted: (value) =>
                        s.intro.searchSongs(value, immediately: true)),
                const SizedBox(height: 16),
                if (state.searching || state.seeding) ...[
                  const LinearProgressIndicator(minHeight: 2),
                  const SizedBox(height: 12),
                  Semantics(
                      liveRegion: true,
                      child: Text(state.seeding
                          ? 'Finding music around your song…'
                          : 'Searching for songs…')),
                  const SizedBox(height: 12),
                ],
                if (state.error.isNotEmpty) ...[
                  Semantics(liveRegion: true, child: Text(state.error)),
                  if (state.selected == null && state.query.trim().length >= 2)
                    Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                            onPressed: state.searching
                                ? null
                                : () => s.intro.searchSongs(state.query,
                                    immediately: true),
                            icon: PhosphorAssetIcon.fromMaterialIcon(Icons.refresh),
                            label: const Text('Retry search'))),
                ],
                if (!state.searching &&
                    state.error.isEmpty &&
                    state.results.isEmpty)
                  Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Text(state.searched
                          ? 'No songs found. Try another title or artist.'
                          : 'Search for a song, then select the version you love.')),
                for (final song in state.results)
                  ListTile(
                      contentPadding: const EdgeInsets.symmetric(vertical: 4),
                      leading: Art(song: song, size: 48),
                      title: Text(song.title,
                          maxLines: 2, overflow: TextOverflow.ellipsis),
                      subtitle: song.artist.trim().isEmpty
                          ? null
                          : Text(song.artist,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                      selected: song.id == state.selected?.id,
                      trailing: PhosphorAssetIcon.fromMaterialIcon(song.id == state.selected?.id
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked),
                      onTap: state.seeding
                          ? null
                          : () {
                              FocusScope.of(context).unfocus();
                              s.intro.selectSong(song);
                            }),
                if (state.selected != null) ...[
                  const SizedBox(height: 16),
                  Semantics(
                      liveRegion: true,
                      child: Text(
                          'Your starting point: ${state.selected!.title}. You can shape your home further as you listen.')),
                ],
              ])));
}

class IntroArtwork extends StatelessWidget {
  const IntroArtwork(
      {super.key,
      required this.index,
      required this.active,
      required this.size});
  final int index;
  final bool active;
  final double size;
  @override
  Widget build(BuildContext context) => Entrance(
      key: ValueKey('art-$index-$active'),
      distance: 16,
      child: SizedBox(
          width: size * 1.25,
          height: size * 1.1,
          child: Stack(alignment: Alignment.center, children: [
            Transform.translate(
                offset: Offset(-size * .25, 0),
                child: Transform.rotate(
                    angle: -.13,
                    child: Art(
                        song: songs[(index + 1) % songs.length],
                        size: size * .76))),
            Transform.translate(
                offset: Offset(size * .25, 0),
                child: Transform.rotate(
                    angle: .13,
                    child: Art(
                        song: songs[(index + 2) % songs.length],
                        size: size * .76))),
            Material(
                elevation: 6,
                shadowColor: Colors.black.withValues(alpha: .14),
                borderRadius: BorderRadius.circular(
                    min(artworkCornerRadius, size * .2)),
                child: Art(song: songs[index], size: size * .84)),
            Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primary,
                        borderRadius: BorderRadius.circular(16)),
                    child: PhosphorAssetIcon.fromMaterialIcon(
                        [Icons.graphic_eq, Icons.favorite, Icons.tune][index],
                        color: Theme.of(context).colorScheme.onPrimary,
                        size: 24)))
          ])));
}
