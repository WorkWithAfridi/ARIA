part of '../../app/app.dart';

/// How far the listener has shifted lyrics, in milliseconds. Positive means
/// the lyrics come later (docs/LYRICS.md).
@immutable
class LyricsTimingState {
  LyricsTimingState({this.global = 0, Map<String, int> songs = const {}})
      : songs = Map.unmodifiable(songs);

  /// Applies to every song: headphones that lag, for example.
  final int global;

  /// One version of a song each (see [MusicSession.lyricsTimingKey]), oldest
  /// first.
  final Map<String, int> songs;

  int songOffset(String key) => songs[key] ?? 0;
  int offsetFor(String key) => global + songOffset(key);
}

/// Lyric offsets: one for every song, and one per version of a song.
/// Offsets never touch the lyrics themselves; views apply them when they
/// pick the active line ([activeLyricLine]).
class LyricsTimingViewModel extends Cubit<LyricsTimingState> {
  LyricsTimingViewModel() : super(LyricsTimingState());

  /// The furthest a version can be shifted: past any intro or outro.
  static const limit = 60000;

  /// Versions remembered; the oldest go first.
  static const maxSongs = 500;

  /// Shifts this version's lyrics by [deltaMs] (positive: later).
  void nudge(String key, int deltaMs) =>
      setSong(key, state.songOffset(key) + deltaMs);

  /// Sets this version's offset. Zero forgets it.
  void setSong(String key, int milliseconds) {
    if (key.isEmpty) return;
    final value = milliseconds.clamp(-limit, limit);
    // Re-inserting moves the key to the end, so the oldest are dropped first.
    final songs = {...state.songs}..remove(key);
    if (value != 0) songs[key] = value;
    while (songs.length > maxSongs) {
      songs.remove(songs.keys.first);
    }
    emit(LyricsTimingState(global: state.global, songs: songs));
  }

  /// The line timed at [lineAt] is being sung at [positionMs]: shift this
  /// version so that line is the active one now.
  void syncTo(String key, Duration lineAt, int positionMs) => setSong(
      key,
      positionMs -
          lyricsLeadMilliseconds -
          lineAt.inMilliseconds -
          state.global);

  void reset(String key) => setSong(key, 0);

  void nudgeGlobal(int deltaMs) => setGlobal(state.global + deltaMs);

  void setGlobal(int milliseconds) => emit(LyricsTimingState(
      global: milliseconds.clamp(-limit, limit), songs: state.songs));

  /// Forgets every song's own offset; the global one stays.
  void resetSongs() => emit(LyricsTimingState(global: state.global));

  Map<String, Object> get persisted => {
        if (state.global != 0) 'lyricsOffset': state.global,
        if (state.songs.isNotEmpty) 'lyricsOffsets': state.songs,
      };

  void restore(Map<String, Object?> data) {
    final songs = <String, int>{};
    final saved = data['lyricsOffsets'];
    if (saved is Map) {
      for (final entry in saved.entries) {
        final value = entry.value;
        if (entry.key is String && value is num && value != 0) {
          songs[entry.key as String] = value.toInt().clamp(-limit, limit);
        }
      }
    }
    while (songs.length > maxSongs) {
      songs.remove(songs.keys.first);
    }
    final global = data['lyricsOffset'];
    emit(LyricsTimingState(
        global: global is num ? global.toInt().clamp(-limit, limit) : 0,
        songs: songs));
  }
}

/// How an offset reads: "In sync", "Lyrics 1.5 s later", "0.8 s earlier".
String describeLyricsOffset(int milliseconds, {String subject = 'Lyrics'}) {
  if (milliseconds == 0) return 'In sync';
  final seconds = (milliseconds.abs() / 1000).toStringAsFixed(
      milliseconds.abs() % 1000 == 0
          ? 0
          : (milliseconds.abs() % 100 == 0 ? 1 : 2));
  return '$subject $seconds s ${milliseconds > 0 ? 'later' : 'earlier'}';
}
