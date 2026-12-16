part of '../main.dart';

/// Coordinates feature Cubits and storage; it does not own mutable UI state.
class MusicSession {
  MusicSession(
      {this.persist = true, this.repository = const MockMusicRepository()}) {
    playback = PlaybackCubit(
        canPlay: (song) =>
            !preferences.state.offline ||
            downloads.state.completed.contains(song.id));
    ready = persist ? restore() : Future<void>.value();
    if (persist) {
      for (final stream in <Stream<Object?>>[
        playback.stream,
        library.stream,
        downloads.stream,
        preferences.stream,
        equalizer.stream,
        search.stream
      ]) {
        _subscriptions.add(stream.listen((_) {
          if (_restoring || _closed) return;
          final json = jsonEncode(_payload);
          if (json == _lastScheduled) return;
          _lastScheduled = json;
          _saveTimer?.cancel();
          _saveTimer =
              Timer(const Duration(milliseconds: 180), () => unawaited(save()));
        }));
      }
    }
  }
  final bool persist;
  final MusicRepository repository;
  final library = LibraryCubit(),
      downloads = DownloadsCubit(),
      preferences = PreferencesCubit(),
      equalizer = EqualizerCubit(),
      search = SearchCubit(),
      navigation = NavigationCubit(),
      intro = IntroCubit();
  late final PlaybackCubit playback;
  late final Future<void> ready;
  final List<StreamSubscription<Object?>> _subscriptions = [];
  Timer? _saveTimer;
  bool _closed = false, _restoring = false;
  String? _lastScheduled;
  Future<void> _writes = Future<void>.value();
  Song get current => playback.state.current;
  bool get playing => playback.state.playing;
  bool get shuffle => playback.state.shuffle;
  bool get repeat => playback.state.repeat;
  bool get playbackError => playback.state.error;
  int get index => songs.indexOf(current);
  int get position => playback.state.position;
  String get device => playback.state.device;
  List<Song> get queue => playback.state.queue;
  List<String> get recentlyPlayed => playback.state.recentlyPlayed;
  Set<String> get likes => library.state.likes;
  bool get liked => likes.contains(current.id);
  List<String> get playlists => library.state.playlists;
  Map<String, List<String>> get playlistTracks => library.state.playlistTracks;
  Map<String, String> get playlistIds => library.state.playlistIds;
  Set<String> get downloaded => downloads.state.completed;
  Map<String, double> get downloading => downloads.state.progress;
  ThemeMode get theme => preferences.state.theme;
  bool get offline => preferences.state.offline;
  bool get quality => preferences.state.quality;
  bool get wifiOnly => preferences.state.wifiOnly;
  bool get eq => equalizer.state.enabled;
  String get preset => equalizer.state.preset;
  List<double> get bands => equalizer.state.bands;
  List<double> get customBands => equalizer.state.customBands;
  List<String> get recent => search.state.history;
  int get tab => navigation.state;
  List<Song> get availableTracks => repository.tracks
      .where((s) => !offline || downloaded.contains(s.id))
      .toList();
  void play(Song song) => playback.play(song);
  void playCollection(List<Song> tracks, {bool shuffled = false}) =>
      playback.playCollection(tracks, shuffled: shuffled);
  void playFromCollection(Song song, List<Song> tracks) {
    playback.replaceQueue(tracks);
    playback.play(song);
  }

  void toggle() => playback.toggle();
  void next([int step = 1]) => playback.next(step);
  void seek(int position) => playback.seek(position);
  void setShuffle(bool value) => playback.setShuffle(value);
  void setRepeat(bool value) => playback.setRepeat(value);
  void selectDevice(String value) => playback.selectDevice(value);
  void failPlayback() => playback.fail();
  void addToQueue(Song song, {bool next = false}) =>
      playback.addToQueue(song, next: next);
  void reorderQueue(int from, int to) => playback.reorderQueue(from, to);
  void reorderUpcoming(int from, int to) => playback.reorderUpcoming(from, to);
  void clearUpcoming() => playback.clearUpcoming();
  void moveInQueue(Song song, int delta) => playback.moveInQueue(song, delta);
  void removeFromQueue(int index) => playback.removeFromQueue(index);
  void selectTab(int value) => navigation.select(value);
  void like(Song song) => library.like(song);
  String? createPlaylist(String name) => library.createPlaylist(name);
  String? renamePlaylist(String old, String name) =>
      library.renamePlaylist(old, name);
  void deletePlaylist(String name) => library.deletePlaylist(name);
  void addPlaylistTrack(String name, Song song) =>
      library.addPlaylistTrack(name, song);
  void removePlaylistTrack(String name, Song song) =>
      library.removePlaylistTrack(name, song);
  List<Song> tracksForPlaylist(String name) => library.tracksForPlaylist(name);
  void download(Song song) => downloads.toggle(song);
  void setTheme(ThemeMode value) => preferences.setTheme(value);
  void setOffline(bool value) => preferences.setOffline(value);
  void setQuality(bool value) => preferences.setQuality(value);
  void setWifiOnly(bool value) => preferences.setWifiOnly(value);
  void setEq(bool value) => equalizer.setEnabled(value);
  void selectPreset(String name) => equalizer.selectPreset(name);
  void adjustBand(int index, double value) =>
      equalizer.adjustBand(index, value);
  void saveCustom() => equalizer.saveCustom();
  void rememberSearch(String text) => search.remember(text);
  void clearHistory() => search.clearHistory();
  void removeRecent(String value) => search.removeRecent(value);
  Map<String, Object> get _payload => {
        'likes': likes.toList(),
        'downloads': downloaded.toList(),
        'playlists': playlists,
        'tracks': playlistTracks,
        'playlistIds': playlistIds,
        'recent': recent,
        'recentlyPlayed': recentlyPlayed,
        'theme': theme.index,
        'bands': bands,
        'customBands': customBands,
        'preset': preset,
        'eq': eq,
        'device': device,
        'quality': quality,
        'wifiOnly': wifiOnly,
        'offline': offline,
        'shuffle': shuffle,
        'repeat': repeat
      };
  Future<void> save() {
    _saveTimer?.cancel();
    final value = jsonEncode(_payload);
    _writes = _writes.catchError((Object _) {}).then((_) async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('stillwave', value);
    });
    return _writes;
  }

  Future<void> restore() async {
    _restoring = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('stillwave');
      if (raw == null || _closed) return;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      library.restore(data);
      downloads.restore(data);
      preferences.restore(data);
      equalizer.restore(data);
      search.restore(data);
      playback.restore(data);
      _lastScheduled = jsonEncode(_payload);
    } catch (_) {
      /* Keep startup usable if old local data is damaged. */
    } finally {
      _restoring = false;
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _saveTimer?.cancel();
    final closing = Future.wait([
      playback.close(),
      library.close(),
      downloads.close(),
      preferences.close(),
      equalizer.close(),
      search.close(),
      navigation.close(),
      intro.close()
    ]);
    for (final subscription in _subscriptions) await subscription.cancel();
    if (persist) await save();
    await closing;
  }

  void dispose() => unawaited(close());
}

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
        BlocProvider.value(value: session.intro)
      ], child: child);
}

enum SessionAspect {
  track,
  progress,
  library,
  downloads,
  preferences,
  equalizer,
  search,
  navigation
}

/// Explicit subscriptions keep progress ticks local to transport widgets.
class SessionView extends StatelessWidget {
  const SessionView(
      {super.key,
      required this.session,
      required this.builder,
      this.aspects = const [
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
      case SessionAspect.track:
        return BlocSelector<PlaybackCubit, PlaybackState,
                (Song, bool, bool, bool, bool, String, String)>(
            bloc: s.playback,
            selector: (p) => (
                  p.current,
                  p.playing,
                  p.shuffle,
                  p.repeat,
                  p.error,
                  p.device,
                  p.recentlyPlayed.join('|')
                ),
            builder: (c, _) => _build(c, depth + 1));
      case SessionAspect.progress:
        return BlocBuilder<PlaybackCubit, PlaybackState>(
            bloc: s.playback, builder: (c, _) => _build(c, depth + 1));
      case SessionAspect.library:
        return BlocBuilder<LibraryCubit, LibraryState>(
            bloc: s.library, builder: (c, _) => _build(c, depth + 1));
      case SessionAspect.downloads:
        return BlocBuilder<DownloadsCubit, DownloadsState>(
            bloc: s.downloads, builder: (c, _) => _build(c, depth + 1));
      case SessionAspect.preferences:
        return BlocBuilder<PreferencesCubit, PreferencesState>(
            bloc: s.preferences, builder: (c, _) => _build(c, depth + 1));
      case SessionAspect.equalizer:
        return BlocBuilder<EqualizerCubit, EqualizerState>(
            bloc: s.equalizer, builder: (c, _) => _build(c, depth + 1));
      case SessionAspect.search:
        return BlocBuilder<SearchCubit, SearchState>(
            bloc: s.search, builder: (c, _) => _build(c, depth + 1));
      case SessionAspect.navigation:
        return BlocBuilder<NavigationCubit, int>(
            bloc: s.navigation, builder: (c, _) => _build(c, depth + 1));
    }
  }

  @override
  Widget build(BuildContext context) => _build(context, 0);
}
