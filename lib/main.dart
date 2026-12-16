// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:math';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart' as yt;
import 'package:just_audio/just_audio.dart' as ja;
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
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
part 'streaming/contracts.dart';
part 'streaming/just_audio_engine.dart';
part 'streaming/controller.dart';
part 'streaming/youtube_repository.dart';
part 'state/catalog_cubit.dart';
part 'streaming/youtube_discovery.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  const demo = bool.fromEnvironment('STILLWAVE_DEMO');
  if (!demo &&
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.windows)) {
    JustAudioMediaKit.ensureInitialized(
        linux: defaultTargetPlatform == TargetPlatform.linux,
        windows: defaultTargetPlatform == TargetPlatform.windows);
  }
  runApp(StillwaveApp(session: demo ? MusicSession() : MusicSession.live()));
}

const lime = Color(0xFFC4F000),
    ink = Color(0xFF171717),
    paper = Color(0xFFFAFAF8);

class StillwaveApp extends StatefulWidget {
  const StillwaveApp({super.key, this.session});
  final MusicSession? session;
  @override
  State<StillwaveApp> createState() => _StillwaveAppState();
}

class _StillwaveAppState extends State<StillwaveApp> {
  late final state = widget.session ?? MusicSession();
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
  Widget build(BuildContext context) {
    final image = song.artworkUrl != null
        ? Image.network(song.artworkUrl!,
            width: size,
            height: size,
            fit: BoxFit.cover,
            filterQuality: FilterQuality.medium,
            semanticLabel: '${song.album} artwork',
            errorBuilder: (_, __, ___) => SizedBox(
                width: size,
                height: size,
                child: const ColoredBox(
                    color: Color(0xFF24373B),
                    child: Icon(Icons.music_note, color: Colors.white))))
        : Image.asset('assets/artwork/${song.artworkId}.png',
            width: size,
            height: size,
            fit: BoxFit.cover,
            semanticLabel: '${song.album} artwork');
    return ClipRRect(borderRadius: BorderRadius.circular(8), child: image);
  }
}

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.s});
  final MusicSession s;
  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [
        SessionAspect.catalog,
        SessionAspect.track,
        SessionAspect.library,
        SessionAspect.downloads,
        SessionAspect.preferences,
        SessionAspect.search
      ],
      builder: (context) {
        final cards = s.availableTracks;
        final favorites = s.favoriteTracks;
        final recent = s.recentTracks;
        final picks = s.quickPicks;
        final recommendationIds = picks.map((song) => song.id).toSet();
        final recommendations = s.homeRecommendations
            .where((song) => !recommendationIds.contains(song.id))
            .take(6)
            .toList();
        return Page(
            title: 'Home',
            action: IconButton(
                tooltip: 'Refresh recommendations',
                onPressed: s.catalog.state.loading ? null : s.refreshHome,
                icon: const Icon(Icons.refresh)),
            child: LayoutBuilder(builder: (context, box) {
              final wide = box.maxWidth >= 900;
              final columns = box.maxWidth >= 760
                  ? min(4, max(2, (box.maxWidth / 210).floor()))
                  : 2;
              return ListView(
                  key: const PageStorageKey('home-scroll'),
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: pagePadding,
                  children: [
                    if (s.catalog.state.loading)
                      const Padding(
                          padding: EdgeInsets.only(bottom: 10),
                          child: LinearProgressIndicator(minHeight: 2)),
                    if (s.catalog.state.error.isNotEmpty)
                      Surface(
                          child: Row(children: [
                        const Icon(Icons.cloud_off_outlined, size: 20),
                        const SizedBox(width: 10),
                        Expanded(child: Text(s.catalog.state.error)),
                        TextButton(
                            onPressed: s.refreshHome,
                            child: const Text('Retry'))
                      ])),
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
                      if (s.hasCurrent) ...[
                        const SectionTitle('Pick up where you left off'),
                        ContinueCard(s: s),
                        const SizedBox(height: 14)
                      ],
                      if (picks.isNotEmpty) ...[
                        SectionHeading(
                            title: 'Quick picks',
                            action: 'Play all',
                            onAction: () => s.playCollection(picks)),
                        QuickPickGrid(s: s, tracks: picks, columns: columns),
                        const SizedBox(height: 12)
                      ] else if (cards.isEmpty && !s.catalog.state.loading) ...[
                        EmptyView(
                            title: 'Nothing to play yet',
                            message: s.offline
                                ? 'Your offline library is empty. Go online to discover music.'
                                : 'Refresh to find something new, or search for a song.',
                            icon: s.offline ? Icons.wifi_off : Icons.music_note,
                            action: s.offline
                                ? TextButton(
                                    onPressed: () => s.setOffline(false),
                                    child: const Text('Go online'))
                                : TextButton(
                                    onPressed: s.refreshHome,
                                    child: const Text('Find music'))),
                      ],
                      for (final section in s.homeSections)
                        if (section.tracks.isNotEmpty) ...[
                          SectionHeading(
                              title: section.title,
                              action: 'Play all',
                              onAction: () => s.playCollection(section.tracks)),
                          AlbumStrip(
                              s: s, tracks: section.tracks.take(12).toList()),
                          const SizedBox(height: 10)
                        ],
                      if (recent.isNotEmpty) ...[
                        SectionHeading(
                            title: 'Recently played',
                            action: 'See all',
                            onAction: () => openScreen(
                                context,
                                CollectionPage(
                                    s: s,
                                    title: 'Recently played',
                                    items: recent,
                                    kind: 'Recently played'))),
                        AlbumStrip(s: s, tracks: recent),
                        const SizedBox(height: 8)
                      ],
                      if (recommendations.isNotEmpty) ...[
                        SectionTitle(s.homeRecommendationTitle),
                        Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(s.homeRecommendationHint,
                                style: Theme.of(context).textTheme.bodySmall)),
                        if (wide)
                          Wrap(
                              spacing: 20,
                              runSpacing: 0,
                              children: recommendations
                                  .take(6)
                                  .map((song) => SizedBox(
                                      width: (box.maxWidth - 52) / 2,
                                      child: TrackRow(song: song, s: s)))
                                  .toList())
                        else
                          ...recommendations
                              .take(4)
                              .map((song) => TrackRow(song: song, s: s)),
                        const SizedBox(height: 12)
                      ],
                      if (favorites.isNotEmpty) ...[
                        SectionHeading(
                            title: 'In your rotation',
                            action: 'See all',
                            onAction: () => openScreen(
                                context,
                                CollectionPage(
                                    s: s,
                                    title: 'Liked Songs',
                                    items: const [],
                                    kind: 'Favorites'))),
                        if (wide)
                          AlbumStrip(s: s, tracks: favorites.take(8).toList())
                        else
                          ...favorites
                              .take(3)
                              .map((song) => TrackRow(song: song, s: s)),
                        const SizedBox(height: 12)
                      ],
                      if (cards.isNotEmpty && s.listeningAnchor == null) ...[
                        const SectionTitle('Explore new music'),
                        AlbumStrip(s: s, tracks: cards.take(10).toList())
                      ]
                    ]
                  ]);
            }));
      });
}

class QuickPickGrid extends StatelessWidget {
  const QuickPickGrid(
      {super.key,
      required this.s,
      required this.tracks,
      required this.columns});
  final MusicSession s;
  final List<Song> tracks;
  final int columns;

  @override
  Widget build(BuildContext context) => GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: tracks.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          mainAxisExtent: 64),
      itemBuilder: (context, index) {
        final song = tracks[index];
        return Material(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
                onTap: () => s.playFromCollection(song, tracks),
                child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(children: [
                      Art(song: song, size: 44),
                      const SizedBox(width: 9),
                      Expanded(
                          child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text(song.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(fontWeight: FontWeight.w600)),
                            Text(song.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall)
                          ])),
                      const SizedBox(width: 4),
                      Icon(Icons.play_arrow_rounded,
                          size: 20,
                          color: Theme.of(context).colorScheme.onSurfaceVariant)
                    ]))));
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
