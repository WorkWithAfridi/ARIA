part of '../../app/app.dart';

/// How far the listener has shifted each song's lyrics, in milliseconds.
/// Positive means the lyrics come later (docs/LYRICS.md).
@immutable
class LyricsTimingState {
  LyricsTimingState({Map<String, int> songs = const {}})
      : songs = Map.unmodifiable(songs);

  /// One version of a song each (see [MusicSession.lyricsTimingKey]), oldest
  /// first.
  final Map<String, int> songs;

  /// [key]'s offset; a song nobody shifted is in sync.
  int offsetFor(String key) => songs[key] ?? 0;
}

/// Lyric offsets, one per version of a song: an intro in one video says
/// nothing about the next song, so every song starts in sync. Offsets never
/// touch the lyrics themselves; views apply them when they pick the active
/// line ([activeLyricLine]).
class LyricsTimingViewModel extends Cubit<LyricsTimingState> {
  LyricsTimingViewModel() : super(LyricsTimingState());

  /// The furthest a version can be shifted: past any intro or outro.
  static const limit = 60000;

  /// Versions remembered; the oldest go first.
  static const maxSongs = 500;

  /// Shifts this version's lyrics by [deltaMs] (positive: later).
  void nudge(String key, int deltaMs) =>
      setSong(key, state.offsetFor(key) + deltaMs);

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
    emit(LyricsTimingState(songs: songs));
  }

  /// The line timed at [lineAt] is being sung at [positionMs]: shift this
  /// version so that line is the active one now.
  void syncTo(String key, Duration lineAt, int positionMs) =>
      setSong(key, positionMs - lyricsLeadMilliseconds - lineAt.inMilliseconds);

  void reset(String key) => setSong(key, 0);

  /// Older builds also saved `lyricsOffset`, one offset for every song; it
  /// is no longer read and drops out on the next save.
  Map<String, Object> get persisted => {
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
    emit(LyricsTimingState(songs: songs));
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
