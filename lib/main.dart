// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:math';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
part 'models.dart';
part 'state/states.dart';
part 'state/cubits.dart';
part 'state/session.dart';
part 'widgets.dart';
part 'search.dart';
part 'library.dart';
part 'settings.dart';
part 'player.dart';
part 'audio.dart';
part 'theme.dart';

void main() => runApp(const StillwaveApp());
const lime = Color(0xFFC4F000),
    ink = Color(0xFF171717),
    paper = Color(0xFFFAFAF8);

class StillwaveApp extends StatefulWidget {
  const StillwaveApp({super.key});
  @override
  State<StillwaveApp> createState() => _StillwaveAppState();
}

class _StillwaveAppState extends State<StillwaveApp> {
  final state = MusicSession();
  @override
  void dispose() {
    state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SessionScope(
      session: state,
      child: BlocSelector<PreferencesCubit, PreferencesState, ThemeMode>(
          bloc: state.preferences,
          selector: (p) => p.theme,
          builder: (context, theme) => MaterialApp(
              debugShowCheckedModeBanner: false,
              title: 'Stillwave',
              themeMode: theme,
              theme: stillwaveTheme(Brightness.light),
              darkTheme: stillwaveTheme(Brightness.dark),
              builder: (context, child) => CallbackShortcuts(
                      bindings: {
                        const SingleActivator(LogicalKeyboardKey.space,
                            control: true): state.toggle,
                        const SingleActivator(LogicalKeyboardKey.arrowRight,
                            control: true): () => state.next(),
                        const SingleActivator(LogicalKeyboardKey.arrowLeft,
                            control: true): () => state.next(-1)
                      },
                      child: Shortcuts(
                          shortcuts: const {
                            SingleActivator(LogicalKeyboardKey.select):
                                ActivateIntent()
                          },
                          child: FocusTraversalGroup(
                              child: DisplayFeatureSubScreen(child: child!)))),
              home: EntryPage(s: state))));
}

class Shell extends StatelessWidget {
  const Shell({super.key, required this.state});
  final MusicSession state;
  @override
  Widget build(BuildContext context) => SessionView(
      session: state,
      aspects: const [SessionAspect.navigation],
      builder: (context) {
        final wide = MediaQuery.sizeOf(context).width >= 760;
        return Scaffold(
            body: SafeArea(
                child: Row(children: [
          if (wide) AppNavigation(s: state, rail: true),
          Expanded(
              child: Column(children: [
            Expanded(
                child: IndexedStack(index: state.tab, children: [
              HomePage(s: state),
              SearchPage(s: state),
              LibraryPage(s: state),
              SettingsPage(s: state)
            ])),
            Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: MiniPlayer(
                    s: state, onTap: () => openPlayer(context, state))),
            if (!wide) AppNavigation(s: state)
          ]))
        ])));
      });
}

class Art extends StatelessWidget {
  const Art({super.key, required this.song, this.size = 64});
  final Song song;
  final double size;
  @override
  Widget build(BuildContext context) => ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.asset('assets/artwork/${song.artworkId}.png',
          width: size,
          height: size,
          fit: BoxFit.cover,
          semanticLabel: '${song.album} artwork'));
}

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.s});
  final MusicSession s;
  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [
        SessionAspect.track,
        SessionAspect.library,
        SessionAspect.downloads,
        SessionAspect.preferences
      ],
      builder: (context) {
        final favorites =
            s.availableTracks.where((x) => s.likes.contains(x.id)).toList();
        final recent = s.recentlyPlayed
            .map((id) => songs.firstWhere((x) => x.id == id))
            .where((x) => !s.offline || s.downloaded.contains(x.id))
            .toList();
        return Page(
            title: 'Home',
            child: LayoutBuilder(builder: (context, box) {
              final columns = box.maxWidth >= 850;
              final cards = s.availableTracks;
              final continuing = s.offline &&
                      !s.downloaded.contains(s.current.id) &&
                      cards.isNotEmpty
                  ? cards.first
                  : s.current;
              final feature = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SectionTitle('Continue listening'),
                    Surface(
                        child: LayoutBuilder(
                            builder: (context, c) => Row(children: [
                                  Art(
                                      song: continuing,
                                      size: min(112, c.maxWidth * .36)),
                                  const SizedBox(width: 12),
                                  Expanded(
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                        Text(continuing.title,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                                fontSize: 20,
                                                fontWeight: FontWeight.w700)),
                                        const SizedBox(height: 6),
                                        Text(continuing.artist),
                                        const SizedBox(height: 8),
                                        FilledButton(
                                            onPressed: () {
                                              if (continuing.id.isNotEmpty) {
                                                if (continuing.id !=
                                                    s.current.id) {
                                                  s.play(continuing);
                                                } else {
                                                  s.toggle();
                                                }
                                                openPlayer(context, s);
                                              }
                                            },
                                            child: Text(s.playing
                                                ? 'Open player'
                                                : 'Resume'))
                                      ]))
                                ]))),
                    const SizedBox(height: 28),
                    const SectionTitle('Recently played'),
                    if (recent.isEmpty)
                      const Text('Your listening story starts with a song.')
                    else
                      SizedBox(
                          height: 230 +
                              max(
                                      0,
                                      MediaQuery.textScalerOf(context)
                                                  .scale(16) /
                                              16 -
                                          1) *
                                  72,
                          child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: recent.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(width: 20),
                              itemBuilder: (context, i) => SizedBox(
                                  width: 158,
                                  child: ArtworkCard(
                                      song: recent[i],
                                      onTap: () =>
                                          openAlbum(context, s, recent[i])))))
                  ]);
              final recommendations = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SectionTitle('Favorites'),
                    if (favorites.isEmpty)
                      const Text('Like a song to keep it close.'),
                    ...favorites.map((x) => TrackRow(song: x, s: s)),
                    const SizedBox(height: 24),
                    const SectionTitle('Recommended tracks'),
                    ...cards
                        .where((x) => !s.likes.contains(x.id))
                        .take(4)
                        .map((x) => TrackRow(song: x, s: s))
                  ]);
              return ListView(padding: pagePadding, children: [
                if (s.offline) ...[
                  Surface(
                      child: Row(children: [
                    const Icon(Icons.offline_pin_outlined),
                    const SizedBox(width: 12),
                    const Expanded(child: Text('Offline library')),
                    TextButton(
                        onPressed: () {
                          s.setOffline(false);
                        },
                        child: const Text('Go online'))
                  ])),
                  const SizedBox(height: 24)
                ],
                if (s.offline && cards.isEmpty)
                  EmptyView(
                      title: 'No music saved yet',
                      message:
                          'Turn off offline mode and download a few favorites.',
                      icon: Icons.wifi_off,
                      action: FilledButton(
                          onPressed: () {
                            s.setOffline(false);
                          },
                          child: const Text('Browse music')))
                else if (columns)
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(flex: 6, child: feature),
                    const SizedBox(width: 40),
                    Expanded(flex: 5, child: recommendations)
                  ])
                else ...[feature, const SizedBox(height: 24), recommendations],
                const SizedBox(height: 28),
                if (cards.isNotEmpty) ...[
                  const SectionTitle('Discover albums'),
                  SizedBox(
                      height: 220 +
                          max(
                                  0,
                                  MediaQuery.textScalerOf(context).scale(16) /
                                          16 -
                                      1) *
                              72,
                      child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: cards.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: 20),
                          itemBuilder: (context, i) => SizedBox(
                              width: 144,
                              child: ArtworkCard(
                                  song: cards[i],
                                  onTap: () =>
                                      openAlbum(context, s, cards[i])))))
                ]
              ]);
            }));
      });
}
