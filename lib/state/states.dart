part of '../main.dart';

@immutable
class PlaybackState {
  final Song current;
  final bool playing;
  final bool shuffle;
  final bool repeat;
  final bool error;
  final int position;
  final String device;
  final List<Song> queue;
  final List<String> recentlyPlayed;
  PlaybackState(
      {Song? current,
      bool? playing,
      bool? shuffle,
      bool? repeat,
      bool? error,
      int? position,
      String? device,
      List<Song>? queue,
      List<String>? recentlyPlayed})
      : current = current ?? songs.first,
        playing = playing ?? false,
        shuffle = shuffle ?? false,
        repeat = repeat ?? false,
        error = error ?? false,
        position = position ?? 42,
        device = device ?? 'This device',
        queue = List.unmodifiable(queue ?? songs),
        recentlyPlayed =
            List.unmodifiable(recentlyPlayed ?? const ['after', 'lunar']);
  PlaybackState copyWith(
          {Song? current,
          bool? playing,
          bool? shuffle,
          bool? repeat,
          bool? error,
          int? position,
          String? device,
          List<Song>? queue,
          List<String>? recentlyPlayed}) =>
      PlaybackState(
          current: current ?? this.current,
          playing: playing ?? this.playing,
          shuffle: shuffle ?? this.shuffle,
          repeat: repeat ?? this.repeat,
          error: error ?? this.error,
          position: position ?? this.position,
          device: device ?? this.device,
          queue: queue ?? this.queue,
          recentlyPlayed: recentlyPlayed ?? this.recentlyPlayed);
}

@immutable
class LibraryState {
  final Set<String> likes;
  final List<String> playlists;
  final Map<String, List<String>> playlistTracks;
  final Map<String, String> playlistIds;
  LibraryState(
      {Set<String>? likes,
      List<String>? playlists,
      Map<String, List<String>>? playlistTracks,
      Map<String, String>? playlistIds})
      : likes = Set.unmodifiable(likes ??
            const {
              'glass',
              'after',
              'lunar',
              'soft',
              'high',
              'paper',
              'blue',
              'ember',
              'quiet',
              'salt'
            }),
        playlists = List.unmodifiable(playlists ??
            const ['Evening rotation', 'Focus session', 'On the move']),
        playlistTracks = Map.unmodifiable((playlistTracks ??
                const {
                  'Evening rotation': ['glass', 'after', 'lunar', 'soft'],
                  'Focus session': ['high'],
                  'On the move': ['paper']
                })
            .map((k, v) => MapEntry(k, List<String>.unmodifiable(v)))),
        playlistIds = Map.unmodifiable(playlistIds ??
            const {
              'Evening rotation': 'evening',
              'Focus session': 'focus',
              'On the move': 'move'
            });
  LibraryState copyWith(
          {Set<String>? likes,
          List<String>? playlists,
          Map<String, List<String>>? playlistTracks,
          Map<String, String>? playlistIds}) =>
      LibraryState(
          likes: likes ?? this.likes,
          playlists: playlists ?? this.playlists,
          playlistTracks: playlistTracks ?? this.playlistTracks,
          playlistIds: playlistIds ?? this.playlistIds);
}

@immutable
class DownloadsState {
  final Set<String> completed;
  final Map<String, double> progress;
  DownloadsState({Set<String>? completed, Map<String, double>? progress})
      : completed = Set.unmodifiable(completed ?? const {}),
        progress = Map.unmodifiable(progress ?? const {});
  DownloadsState copyWith(
          {Set<String>? completed, Map<String, double>? progress}) =>
      DownloadsState(
          completed: completed ?? this.completed,
          progress: progress ?? this.progress);
}

@immutable
class PreferencesState {
  final ThemeMode theme;
  final bool quality;
  final bool wifiOnly;
  final bool offline;
  PreferencesState(
      {ThemeMode? theme, bool? quality, bool? wifiOnly, bool? offline})
      : theme = theme ?? ThemeMode.light,
        quality = quality ?? true,
        wifiOnly = wifiOnly ?? true,
        offline = offline ?? false;
  PreferencesState copyWith(
          {ThemeMode? theme, bool? quality, bool? wifiOnly, bool? offline}) =>
      PreferencesState(
          theme: theme ?? this.theme,
          quality: quality ?? this.quality,
          wifiOnly: wifiOnly ?? this.wifiOnly,
          offline: offline ?? this.offline);
}

@immutable
class EqualizerState {
  final bool enabled;
  final String preset;
  final List<double> bands;
  final List<double> customBands;
  EqualizerState(
      {bool? enabled,
      String? preset,
      List<double>? bands,
      List<double>? customBands})
      : enabled = enabled ?? true,
        preset = preset ?? 'Flat',
        bands = List.unmodifiable(bands ?? const <double>[0, 0, 0, 0, 0]),
        customBands =
            List.unmodifiable(customBands ?? const <double>[0, 0, 0, 0, 0]);
  EqualizerState copyWith(
          {bool? enabled,
          String? preset,
          List<double>? bands,
          List<double>? customBands}) =>
      EqualizerState(
          enabled: enabled ?? this.enabled,
          preset: preset ?? this.preset,
          bands: bands ?? this.bands,
          customBands: customBands ?? this.customBands);
}

@immutable
class SearchState {
  final String query;
  final String category;
  final List<String> history;
  SearchState({String? query, String? category, List<String>? history})
      : query = query ?? '',
        category = category ?? 'Songs',
        history = List.unmodifiable(history ?? const []);
  SearchState copyWith(
          {String? query, String? category, List<String>? history}) =>
      SearchState(
          query: query ?? this.query,
          category: category ?? this.category,
          history: history ?? this.history);
}

@immutable
class IntroState {
  final bool loading;
  final bool complete;
  final int page;
  IntroState({bool? loading, bool? complete, int? page})
      : loading = loading ?? true,
        complete = complete ?? false,
        page = page ?? 0;
  IntroState copyWith({bool? loading, bool? complete, int? page}) => IntroState(
      loading: loading ?? this.loading,
      complete: complete ?? this.complete,
      page: page ?? this.page);
}
