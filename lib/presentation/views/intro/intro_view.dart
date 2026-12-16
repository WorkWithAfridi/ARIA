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
      builder: (context, state) => MotionSwitcher(
          duration: 260,
          child: state.loading
              ? const SplashPage(key: ValueKey('splash'))
              : state.complete
                  ? Shell(key: const ValueKey('app'), state: widget.s)
                  : IntroFlow(key: const ValueKey('intro'), s: widget.s)));
}

class SplashPage extends StatelessWidget {
  const SplashPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
          body: Center(
              child: Entrance(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
        const WaveMark(size: 56, animated: true),
        const SizedBox(height: 16),
        Text('Stillwave', style: Theme.of(context).textTheme.headlineLarge)
      ]))));
}

class IntroFlow extends StatefulWidget {
  const IntroFlow({super.key, required this.s});
  final MusicSession s;
  @override
  State<IntroFlow> createState() => _IntroFlowState();
}

class _IntroFlowState extends State<IntroFlow> {
  final _pages = PageController();
  static const titles = [
    'Find your quiet rhythm.',
    'Keep what moves you.',
    'Make it sound like you.'
  ];
  static const descriptions = [
    'A little space for the music you love. Discover something new, then settle into your favorites.',
    'Collect favorite songs, make playlists for every mood, and keep a few close for offline listening.',
    'Shape your sound with equalizer presets, arrange your queue, and choose where the music goes.'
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
                  TextButton(
                      onPressed: widget.s.intro.finish,
                      child: const Text('Skip'))
                ])),
            Expanded(
                child: PageView.builder(
                    controller: _pages,
                    onPageChanged: widget.s.intro.selectPage,
                    itemCount: 3,
                    itemBuilder: (context, index) =>
                        LayoutBuilder(builder: (context, box) {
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
                                  3,
                                  (index) => Semantics(
                                      label:
                                          'Introduction page ${index + 1} of 3',
                                      selected: state.page == index,
                                      child: InkWell(
                                          borderRadius:
                                              BorderRadius.circular(24),
                                          onTap: () => go(index),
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
                                                          color: state.page ==
                                                                  index
                                                              ? Theme.of(context)
                                                                  .colorScheme
                                                                  .secondary
                                                              : Theme.of(context)
                                                                  .dividerColor,
                                                          borderRadius:
                                                              BorderRadius.circular(8))))))))),
                          const SizedBox(height: 8),
                          Row(children: [
                            IconButton(
                                tooltip: 'Previous intro page',
                                onPressed: state.page == 0
                                    ? null
                                    : () => go(state.page - 1),
                                icon: const Icon(Icons.arrow_back)),
                            const Spacer(),
                            FilledButton(
                                onPressed: state.page == 2
                                    ? widget.s.intro.finish
                                    : () => go(state.page + 1),
                                child: Text(state.page == 2
                                    ? 'Start listening'
                                    : 'Next'))
                          ])
                        ]))))
          ]))));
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
                borderRadius: BorderRadius.circular(8),
                child: Art(song: songs[index], size: size * .84)),
            Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primary,
                        borderRadius: BorderRadius.circular(16)),
                    child: Icon(
                        [Icons.graphic_eq, Icons.favorite, Icons.tune][index],
                        color: Theme.of(context).colorScheme.onPrimary,
                        size: 24)))
          ])));
}
