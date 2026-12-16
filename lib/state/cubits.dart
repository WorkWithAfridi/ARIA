part of '../main.dart';

class PlaybackCubit extends Cubit<PlaybackState> {
  PlaybackCubit({bool Function(Song)? canPlay})
      : _canPlay = canPlay ?? ((_) => true),
        super(PlaybackState()) {
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }
  final bool Function(Song) _canPlay;
  Timer? _timer;
  void tick() {
    if (!state.playing || state.error) return;
    final nextPosition = state.position + 1;
    if (nextPosition < state.current.duration) {
      emit(state.copyWith(position: nextPosition));
      return;
    }
    if (state.repeat) {
      emit(state.copyWith(position: 0));
    } else if (!state.shuffle &&
        state.queue.isNotEmpty &&
        state.queue.last.id == state.current.id) {
      emit(state.copyWith(position: state.current.duration, playing: false));
    } else {
      next();
    }
  }

  void play(Song song) {
    final allowed = _canPlay(song);
    emit(state.copyWith(
        current: song,
        position: 0,
        playing: allowed,
        error: !allowed,
        queue:
            state.queue.contains(song) ? state.queue : [...state.queue, song],
        recentlyPlayed: allowed
            ? [song.id, ...state.recentlyPlayed.where((id) => id != song.id)]
                .take(12)
                .toList()
            : state.recentlyPlayed));
  }

  void playCollection(List<Song> tracks, {bool shuffled = false}) {
    if (tracks.isEmpty) return;
    emit(state.copyWith(queue: tracks, shuffle: shuffled));
    play(tracks[shuffled ? Random().nextInt(tracks.length) : 0]);
  }

  void toggle() {
    if (state.error) {
      play(state.current);
      return;
    }
    final allowed = _canPlay(state.current);
    emit(state.copyWith(
        playing: allowed ? !state.playing : false, error: !allowed));
  }

  void next([int step = 1]) {
    final choices = state.queue.where(_canPlay).toList();
    if (choices.isEmpty) {
      emit(state.copyWith(playing: false, position: 0));
      return;
    }
    if (step < 0 && state.position > 3) {
      seek(0);
      return;
    }
    final index = choices.indexOf(state.current);
    final shuffled = choices.where((s) => s.id != state.current.id).toList();
    play(state.shuffle && step > 0 && shuffled.isNotEmpty
        ? shuffled[Random().nextInt(shuffled.length)]
        : choices[(index + step + choices.length) % choices.length]);
  }

  void seek(int position) =>
      emit(state.copyWith(position: position.clamp(0, state.current.duration)));
  void setShuffle(bool value) => emit(state.copyWith(shuffle: value));
  void setRepeat(bool value) => emit(state.copyWith(repeat: value));
  void selectDevice(String value) => emit(state.copyWith(device: value));
  void fail() => emit(state.copyWith(error: true, playing: false));
  void addToQueue(Song song, {bool next = false}) {
    if (song.id == state.current.id && state.queue.contains(song)) return;
    final queue = state.queue.where((x) => x.id != song.id).toList();
    if (next) {
      queue.insert(
          (queue.indexOf(state.current) + 1).clamp(0, queue.length), song);
    } else {
      queue.add(song);
    }
    emit(state.copyWith(queue: queue));
  }

  void replaceQueue(List<Song> queue) => emit(state.copyWith(queue: queue));
  void reorderQueue(int from, int to) {
    final queue = [...state.queue];
    if (to > from) to--;
    queue.insert(to, queue.removeAt(from));
    replaceQueue(queue);
  }

  void reorderUpcoming(int from, int to) {
    final upcoming =
        state.queue.where((x) => x.id != state.current.id).toList();
    if (to > from) to--;
    upcoming.insert(to, upcoming.removeAt(from));
    replaceQueue([state.current, ...upcoming]);
  }

  void clearUpcoming() => replaceQueue([state.current]);
  void moveInQueue(Song song, int delta) {
    final queue = [...state.queue];
    final at = queue.indexOf(song);
    if (at < 0) return;
    queue.removeAt(at);
    queue.insert((at + delta).clamp(0, queue.length), song);
    replaceQueue(queue);
  }

  void removeFromQueue(int index) {
    final queue = [...state.queue];
    final removed = queue.removeAt(index);
    replaceQueue(queue);
    if (removed.id == state.current.id && state.playing) {
      if (queue.isEmpty) {
        emit(state.copyWith(playing: false, position: 0));
      } else {
        play(queue[index.clamp(0, queue.length - 1)]);
      }
    }
  }

  void restore(Map<String, dynamic> data) => emit(state.copyWith(
      shuffle: data['shuffle'] as bool?,
      repeat: data['repeat'] as bool?,
      device: data['device'] as String?,
      recentlyPlayed: data['recentlyPlayed'] == null
          ? null
          : List<String>.from(data['recentlyPlayed'])
              .where((id) => songs.any((s) => s.id == id))
              .toList()));
  @override
  Future<void> close() {
    _timer?.cancel();
    return super.close();
  }
}

class LibraryCubit extends Cubit<LibraryState> {
  LibraryCubit() : super(LibraryState());
  void like(Song song) {
    final likes = {...state.likes};
    likes.contains(song.id) ? likes.remove(song.id) : likes.add(song.id);
    emit(state.copyWith(likes: likes));
  }

  String? _validate(String name, {String? current}) {
    if (name.isEmpty) return 'Enter a playlist name';
    if (name != current &&
        state.playlists.any((p) => p.toLowerCase() == name.toLowerCase()))
      return 'A playlist with this name already exists';
    return null;
  }

  String? createPlaylist(String input) {
    final name = input.trim();
    final error = _validate(name);
    if (error != null) return error;
    emit(state.copyWith(playlists: [
      ...state.playlists,
      name
    ], playlistTracks: {
      ...state.playlistTracks,
      name: []
    }, playlistIds: {
      ...state.playlistIds,
      name: 'playlist-${DateTime.now().microsecondsSinceEpoch}'
    }));
    return null;
  }

  String? renamePlaylist(String old, String input) {
    final name = input.trim(), error = _validate(name, current: old);
    if (error != null) return error;
    if (!state.playlists.contains(old)) return 'Playlist no longer exists';
    if (name == old) return null;
    final tracks = {...state.playlistTracks};
    final ids = {...state.playlistIds};
    tracks[name] = tracks.remove(old) ?? [];
    ids[name] = ids.remove(old) ?? old;
    emit(state.copyWith(
        playlists: state.playlists.map((p) => p == old ? name : p).toList(),
        playlistTracks: tracks,
        playlistIds: ids));
    return null;
  }

  void deletePlaylist(String name) {
    final tracks = {...state.playlistTracks}..remove(name);
    final ids = {...state.playlistIds}..remove(name);
    emit(state.copyWith(
        playlists: state.playlists.where((p) => p != name).toList(),
        playlistTracks: tracks,
        playlistIds: ids));
  }

  void addPlaylistTrack(String name, Song song) {
    if (!state.playlists.contains(name)) return;
    final ids = state.playlistTracks[name] ?? [];
    if (ids.contains(song.id)) return;
    emit(state.copyWith(playlistTracks: {
      ...state.playlistTracks,
      name: [...ids, song.id]
    }));
  }

  void removePlaylistTrack(String name, Song song) =>
      emit(state.copyWith(playlistTracks: {
        ...state.playlistTracks,
        name: (state.playlistTracks[name] ?? [])
            .where((id) => id != song.id)
            .toList()
      }));
  List<Song> tracksForPlaylist(String name) =>
      (state.playlistTracks[name] ?? [])
          .where((id) => songs.any((s) => s.id == id))
          .map((id) => songs.firstWhere((s) => s.id == id))
          .toList();
  void restore(Map<String, dynamic> data) {
    emit(state.copyWith(
        likes: data['likes'] == null ? null : Set<String>.from(data['likes']),
        playlists: data['playlists'] == null
            ? null
            : List<String>.from(data['playlists']),
        playlistTracks: data['tracks'] == null
            ? null
            : (data['tracks'] as Map)
                .map((k, v) => MapEntry(k.toString(), List<String>.from(v))),
        playlistIds: data['playlistIds'] == null
            ? null
            : Map<String, String>.from(data['playlistIds'])));
  }
}

class DownloadsCubit extends Cubit<DownloadsState> {
  DownloadsCubit() : super(DownloadsState());
  final Map<String, Timer> _timers = {};
  void toggle(Song song) {
    if (state.completed.contains(song.id)) {
      emit(state.copyWith(completed: {...state.completed}..remove(song.id)));
      return;
    }
    if (state.progress.containsKey(song.id)) {
      _timers.remove(song.id)?.cancel();
      emit(state.copyWith(progress: {...state.progress}..remove(song.id)));
      return;
    }
    emit(state.copyWith(progress: {...state.progress, song.id: 0}));
    _timers[song.id] =
        Timer.periodic(const Duration(milliseconds: 250), (timer) {
      if (isClosed) {
        timer.cancel();
        return;
      }
      final progress = (state.progress[song.id] ?? 0) + .1;
      if (progress >= .999) {
        timer.cancel();
        _timers.remove(song.id);
        emit(state.copyWith(
            progress: {...state.progress}..remove(song.id),
            completed: {...state.completed, song.id}));
      } else {
        emit(state.copyWith(progress: {...state.progress, song.id: progress}));
      }
    });
  }

  void restore(Map<String, dynamic> data) => emit(state.copyWith(
      completed: data['downloads'] == null
          ? null
          : Set<String>.from(data['downloads'])));
  @override
  Future<void> close() {
    for (final timer in _timers.values) timer.cancel();
    _timers.clear();
    return super.close();
  }
}

class PreferencesCubit extends Cubit<PreferencesState> {
  PreferencesCubit() : super(PreferencesState());
  void setTheme(ThemeMode value) => emit(state.copyWith(theme: value));
  void setOffline(bool value) => emit(state.copyWith(offline: value));
  void setQuality(bool value) => emit(state.copyWith(quality: value));
  void setWifiOnly(bool value) => emit(state.copyWith(wifiOnly: value));
  void restore(Map<String, dynamic> data) => emit(state.copyWith(
      theme: data['theme'] == null
          ? null
          : ThemeMode.values[(data['theme'] as int).clamp(0, 2)],
      offline: data['offline'] as bool?,
      quality: data['quality'] as bool?,
      wifiOnly: data['wifiOnly'] as bool?));
}

class EqualizerCubit extends Cubit<EqualizerState> {
  EqualizerCubit() : super(EqualizerState());
  static const presets = <String, List<double>>{
    'Flat': [0, 0, 0, 0, 0],
    'Bass': [8, 5, 0, -2, -3],
    'Treble': [-3, -2, 0, 5, 8],
    'Vocal': [-2, 2, 6, 3, -1],
    'Jazz': [3, 1, -1, 2, 4],
    'Pop': [-1, 3, 4, 2, -1]
  };
  void setEnabled(bool value) => emit(state.copyWith(enabled: value));
  void selectPreset(String name) {
    if (name != 'Custom' && !presets.containsKey(name)) return;
    emit(state.copyWith(
        preset: name,
        bands: name == 'Custom' ? state.customBands : presets[name]));
  }

  void adjustBand(int index, double value) {
    final bands = [...state.bands];
    bands[index] = value.clamp(-12, 12);
    emit(state.copyWith(bands: bands, preset: 'Custom'));
  }

  void saveCustom() =>
      emit(state.copyWith(customBands: state.bands, preset: 'Custom'));
  void restore(Map<String, dynamic> data) {
    List<double>? bands(String key) =>
        data[key] is List && (data[key] as List).length == 5
            ? (data[key] as List)
                .map((n) => (n as num).toDouble().clamp(-12.0, 12.0))
                .toList()
            : null;
    final name = data['preset'] as String?;
    emit(state.copyWith(
        enabled: data['eq'] as bool?,
        preset: name == 'Custom' || presets.containsKey(name) ? name : 'Flat',
        bands: bands('bands'),
        customBands: bands('customBands')));
  }
}

class SearchCubit extends Cubit<SearchState> {
  SearchCubit() : super(SearchState());
  void query(String value) => emit(state.copyWith(query: value));
  void category(String value) => emit(state.copyWith(category: value));
  void remember(String text) {
    final value = text.trim();
    if (value.isEmpty) return;
    emit(state.copyWith(
        history: [
      value,
      ...state.history.where((x) => x.toLowerCase() != value.toLowerCase())
    ].take(12).toList()));
  }

  void clearHistory() => emit(state.copyWith(history: []));
  void removeRecent(String value) => emit(
      state.copyWith(history: state.history.where((x) => x != value).toList()));
  void restore(Map<String, dynamic> data) => emit(state.copyWith(
      history:
          data['recent'] == null ? null : List<String>.from(data['recent'])));
}

class NavigationCubit extends Cubit<int> {
  NavigationCubit() : super(0);
  void select(int tab) {
    if (tab >= 0 && tab < 4) emit(tab);
  }
}

class IntroCubit extends Cubit<IntroState> {
  IntroCubit() : super(IntroState());
  static const version = 2;
  Future<void> initialize(Future<void> ready) async {
    await Future.wait(
        [ready, Future<void>.delayed(const Duration(milliseconds: 450))]);
    final prefs = await SharedPreferences.getInstance();
    if (!isClosed)
      emit(IntroState(
          loading: false, complete: prefs.getInt('intro_version') == version));
  }

  void selectPage(int page) => emit(state.copyWith(page: page.clamp(0, 2)));
  Future<void> finish() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('intro_version', version);
    await prefs.setBool('welcomed', true);
    if (!isClosed) emit(state.copyWith(complete: true));
  }

  void replay() => emit(IntroState(loading: false));
}

class PlaylistFormCubit extends Cubit<String?> {
  PlaylistFormCubit() : super(null);
  void validate(String? message) => emit(message);
}
