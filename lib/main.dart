// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:math';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
part 'models.dart';
part 'state/playback_cubit.dart';
part 'state/library_cubit.dart';
part 'state/downloads_cubit.dart';
part 'state/preferences_cubit.dart';
part 'state/equalizer_cubit.dart';
part 'state/search_cubit.dart';
part 'state/navigation_cubit.dart';
part 'state/intro_cubit.dart';
part 'state/playlist_form_cubit.dart';
part 'state/session.dart';
part 'state/session_scope.dart';
part 'widgets.dart';
part 'search.dart';
part 'library.dart';
part 'settings.dart';
part 'player.dart';
part 'audio.dart';
part 'theme.dart';
part 'motion.dart';
part 'intro.dart';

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
              themeAnimationDuration: WidgetsBinding.instance.platformDispatcher
                      .accessibilityFeatures.disableAnimations
                  ? Duration.zero
                  : const Duration(milliseconds: 220),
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
                child: AnimatedTabStack(index: state.tab, children: [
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
        final cards = s.availableTracks;
        final favorites = cards.where((x) => s.likes.contains(x.id)).toList();
        final recent = s.recentlyPlayed
            .where((id) => cards.any((s) => s.id == id))
            .map((id) => cards.firstWhere((s) => s.id == id))
            .toList();
        return Page(
            title: 'Home',
            child: LayoutBuilder(builder: (context, box) {
              final wide = box.maxWidth >= 820;
              final listening = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SectionTitle('Continue listening'),
                    ContinueCard(s: s),
                    const SizedBox(height: 16),
                    const SectionTitle('Recently played'),
                    if (recent.isEmpty)
                      const Text('Your listening story starts with a song.')
                    else
                      AlbumStrip(s: s, tracks: recent),
                    if (wide) ...[
                      const SizedBox(height: 16),
                      const SectionTitle('Discover albums'),
                      AlbumStrip(s: s, tracks: cards)
                    ]
                  ]);
              final favoritesPanel = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SectionHeading(
                        title: 'Favorites',
                        action: 'See all',
                        onAction: () => openScreen(
                            context,
                            CollectionPage(
                                s: s,
                                title: 'Favorites',
                                items: const [],
                                kind: 'Favorites'))),
                    if (favorites.isEmpty)
                      const Text('Like a song to keep it close.'),
                    ...favorites
                        .take(4)
                        .map((song) => TrackRow(song: song, s: s)),
                    const SizedBox(height: 16),
                    const SectionTitle('Recommended tracks'),
                    ...cards
                        .where((song) => !s.likes.contains(song.id))
                        .take(4)
                        .map((song) => TrackRow(song: song, s: s))
                  ]);
              return ListView(
                  key: const PageStorageKey('home-scroll'),
                  padding: pagePadding,
                  children: [
                    if (s.offline) ...[
                      Surface(
                          child: Row(children: [
                        const Icon(Icons.offline_pin_outlined, size: 20),
                        const SizedBox(width: 8),
                        const Expanded(child: Text('Offline library')),
                        TextButton(
                            onPressed: () => s.setOffline(false),
                            child: const Text('Go online'))
                      ])),
                      const SizedBox(height: 12)
                    ],
                    if (s.offline && cards.isEmpty)
                      EmptyView(
                          title: 'No music saved yet',
                          message:
                              'Turn off offline mode and download a few favorites.',
                          icon: Icons.wifi_off,
                          action: FilledButton(
                              onPressed: () => s.setOffline(false),
                              child: const Text('Browse music')))
                    else ...[
                      if (wide)
                        Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: listening),
                              const SizedBox(width: 24),
                              Expanded(child: favoritesPanel)
                            ])
                      else ...[
                        listening,
                        const SizedBox(height: 16),
                        favoritesPanel
                      ],
                      if (!wide) ...[
                        const SizedBox(height: 16),
                        const SectionTitle('Discover albums'),
                        AlbumStrip(s: s, tracks: cards)
                      ]
                    ]
                  ]);
            }));
      });
}

class ContinueCard extends StatelessWidget {
  const ContinueCard({super.key, required this.s});
  final MusicSession s;
  @override
  Widget build(BuildContext context) {
    final available = s.availableTracks;
    final song = s.offline &&
            !s.downloaded.contains(s.current.id) &&
            available.isNotEmpty
        ? available.first
        : s.current;
    return Surface(
        child: Row(children: [
      Art(song: song, size: 76),
      const SizedBox(width: 12),
      Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(song.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(song.artist, style: Theme.of(context).textTheme.bodySmall)
      ])),
      const SizedBox(width: 4),
      IconButton.filled(
          tooltip: s.playing ? 'Open player' : 'Resume',
          onPressed: () {
            if (song.id != s.current.id) {
              s.play(song);
            } else if (!s.playing) {
              s.toggle();
            }
            openPlayer(context, s);
          },
          icon: Icon(s.playing ? Icons.graphic_eq : Icons.play_arrow))
    ]));
  }
}

class AlbumStrip extends StatelessWidget {
  const AlbumStrip({super.key, required this.s, required this.tracks});
  final MusicSession s;
  final List<Song> tracks;
  @override
  Widget build(BuildContext context) => SizedBox(
      height: 174 +
          max(0, MediaQuery.textScalerOf(context).scale(14) / 14 - 1) * 64,
      child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: tracks.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (context, index) => SizedBox(
              width: 120,
              child: ArtworkCard(
                  song: tracks[index],
                  order: index,
                  onTap: () => openAlbum(context, s, tracks[index])))));
}

class SectionHeading extends StatelessWidget {
  const SectionHeading(
      {super.key,
      required this.title,
      required this.action,
      required this.onAction});
  final String title, action;
  final VoidCallback onAction;
  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(
            child: Text(title,
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontSize: 18))),
        TextButton(
            onPressed: onAction,
            child: Text(action, style: const TextStyle(fontSize: 12)))
      ]);
}
