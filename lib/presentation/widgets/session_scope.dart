part of '../../app/app.dart';

class SessionScope extends StatelessWidget {
  const SessionScope({super.key, required this.session, required this.child});
  final MusicSession session;
  final Widget child;
  @override
  Widget build(BuildContext context) => MultiBlocProvider(providers: [
        BlocProvider.value(value: session.playback),
        BlocProvider.value(value: session.library),
        BlocProvider.value(value: session.downloads),
        BlocProvider.value(value: session.preferences),
        BlocProvider.value(value: session.equalizer),
        BlocProvider.value(value: session.search),
        BlocProvider.value(value: session.navigation),
        BlocProvider.value(value: session.intro),
        BlocProvider.value(value: session.catalog),
        BlocProvider.value(value: session.homeChips)
      ], child: child);
}

enum SessionAspect {
  catalog,
  track,
  progress,
  listening,
  library,
  downloads,
  preferences,
  equalizer,
  search,
  chips,
  navigation,

  /// Queue order and sections, autoplay loading and the sleep timer.
  queue
}

/// Explicit subscriptions keep progress ticks local to transport widgets.
class SessionView extends StatelessWidget {
  const SessionView(
      {super.key,
      required this.session,
      required this.builder,
      this.aspects = const [
        SessionAspect.catalog,
        SessionAspect.track,
        SessionAspect.library,
        SessionAspect.downloads,
        SessionAspect.preferences,
        SessionAspect.equalizer,
        SessionAspect.search
      ]});
  final MusicSession session;
  final WidgetBuilder builder;
  final List<SessionAspect> aspects;
  Widget _build(BuildContext context, int depth) {
    if (depth == aspects.length) return builder(context);
    final s = session;
    switch (aspects[depth]) {
      case SessionAspect.catalog:
        return BlocBuilder<CatalogViewModel, CatalogState>(
            bloc: s.catalog, builder: (c, _) => _build(c, depth + 1));
      case SessionAspect.track:
        return BlocBuilder<PlaybackViewModel, PlaybackState>(
            bloc: s.playback,
            buildWhen: (previous, current) =>
                previous.current != current.current ||
                previous.playing != current.playing ||
                previous.shuffle != current.shuffle ||
                previous.repeatMode != current.repeatMode ||
                previous.error != current.error ||
                previous.device != current.device ||
                previous.busy != current.busy ||
                previous.message != current.message ||
                !listEquals(previous.recentlyPlayed, current.recentlyPlayed) ||
                !_sameQueueOrder(previous.queue, current.queue),
            builder: (c, _) => _build(c, depth + 1));
      case SessionAspect.listening:
        return BlocBuilder<PlaybackViewModel, PlaybackState>(
            bloc: s.playback,
            buildWhen: (previous, current) =>
                !mapEquals(previous.playCounts, current.playCounts) ||
                !listEquals(previous.recentlyPlayed, current.recentlyPlayed) ||
                !identical(previous.events, current.events),
            builder: (c, _) => _build(c, depth + 1));
      case SessionAspect.progress:
        return BlocBuilder<PlaybackViewModel, PlaybackState>(
            bloc: s.playback, builder: (c, _) => _build(c, depth + 1));
      case SessionAspect.library:
        return BlocBuilder<LibraryViewModel, LibraryState>(
            bloc: s.library, builder: (c, _) => _build(c, depth + 1));
      case SessionAspect.downloads:
        return BlocBuilder<DownloadsViewModel, DownloadsState>(
            bloc: s.downloads, builder: (c, _) => _build(c, depth + 1));
      case SessionAspect.preferences:
        return BlocBuilder<PreferencesViewModel, PreferencesState>(
            bloc: s.preferences, builder: (c, _) => _build(c, depth + 1));
      case SessionAspect.equalizer:
        return BlocBuilder<EqualizerViewModel, EqualizerState>(
            bloc: s.equalizer, builder: (c, _) => _build(c, depth + 1));
      case SessionAspect.search:
        return BlocBuilder<SearchViewModel, SearchState>(
            bloc: s.search, builder: (c, _) => _build(c, depth + 1));
      case SessionAspect.chips:
        return BlocBuilder<HomeChipViewModel, HomeChipState>(
            bloc: s.homeChips, builder: (c, _) => _build(c, depth + 1));
      case SessionAspect.queue:
        return BlocBuilder<PlaybackViewModel, PlaybackState>(
            bloc: s.playback,
            buildWhen: (a, b) =>
                !identical(a.queue, b.queue) ||
                a.current.id != b.current.id ||
                a.source != b.source ||
                !identical(a.userQueued, b.userQueued) ||
                !identical(a.autoplayIds, b.autoplayIds) ||
                a.autoplay != b.autoplay ||
                a.repeatMode != b.repeatMode ||
                a.shuffle != b.shuffle,
            builder: (c, _) => BlocBuilder<AutoplayViewModel, AutoplayState>(
                bloc: s.autoplay,
                builder: (c, _) =>
                    BlocBuilder<SleepTimerViewModel, SleepTimerState>(
                        bloc: s.sleepTimer,
                        builder: (c, _) => _build(c, depth + 1))));
      case SessionAspect.navigation:
        return BlocBuilder<NavigationViewModel, int>(
            bloc: s.navigation, builder: (c, _) => _build(c, depth + 1));
    }
  }

  @override
  Widget build(BuildContext context) => _build(context, 0);

  static bool _sameQueueOrder(List<Song> previous, List<Song> current) {
    // Progress snapshots share the same immutable queue.
    if (identical(previous, current)) return true;
    if (previous.length != current.length) return false;
    for (var i = 0; i < previous.length; i++) {
      if (previous[i].id != current[i].id) return false;
    }
    return true;
  }
}
