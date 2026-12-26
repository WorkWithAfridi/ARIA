/// How a listen ended, used to learn from skips as well as full plays.
enum ListeningOutcome { completed, partial, skipped }

/// One finished listen. Events carry the artist key so scoring never has to
/// resolve a track that has since left the catalog.
class ListeningEvent {
  const ListeningEvent({
    required this.songId,
    required this.artistKey,
    required this.startedAt,
    required this.listenedMs,
    required this.durationMs,
    required this.outcome,
    this.autoplay = false,
    this.explore = false,
  });

  final String songId, artistKey;

  /// The app picked this song (autoplay) rather than the listener.
  final bool autoplay;

  /// A short Explore preview, not a chosen play: it counts for less.
  final bool explore;

  /// Milliseconds since the Unix epoch when playback began.
  final int startedAt;
  final int listenedMs, durationMs;
  final ListeningOutcome outcome;

  /// Completed and partial listens count as real plays; skips do not.
  bool get qualified => outcome != ListeningOutcome.skipped;

  Map<String, dynamic> toJson() => {
        'id': songId,
        'artist': artistKey,
        'at': startedAt,
        'ms': listenedMs,
        'dur': durationMs,
        'o': outcome.index,
        if (autoplay) 'auto': true,
        if (explore) 'x': true,
      };

  static ListeningEvent? tryParse(Object? value) {
    if (value is! Map) return null;
    final id = value['id'], artist = value['artist'], at = value['at'];
    final outcome = value['o'];
    if (id is! String ||
        id.isEmpty ||
        artist is! String ||
        at is! num ||
        outcome is! int ||
        outcome < 0 ||
        outcome >= ListeningOutcome.values.length) return null;
    return ListeningEvent(
        songId: id,
        artistKey: artist,
        startedAt: at.toInt(),
        listenedMs: (value['ms'] as num?)?.toInt() ?? 0,
        durationMs: (value['dur'] as num?)?.toInt() ?? 0,
        autoplay: value['auto'] == true,
        explore: value['x'] == true,
        outcome: ListeningOutcome.values[outcome]);
  }
}
