/// How a listen ended, used to learn from skips as well as full plays.
enum ListeningOutcome { completed, partial, skipped }

/// What ended a listen. Starting something else says less than pressing Next.
enum ListenEnd { finished, next, replaced, stopped }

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
    this.end,
    this.source,
    this.picker,
  });

  final String songId, artistKey;

  /// The app picked this song (autoplay) rather than the listener.
  final bool autoplay;

  /// A short Explore preview, not a chosen play: it counts for less.
  final bool explore;

  /// What ended it; null for listens saved by older versions.
  final ListenEnd? end;

  /// What it was played from: a queue source kind such as Album or Search.
  final String? source;

  /// For autoplay songs, the candidate source that offered it.
  final String? picker;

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
        if (end != null) 'e': end!.index,
        if (source != null) 'src': source,
        if (picker != null) 'by': picker,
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
    final end = value['e'], source = value['src'], picker = value['by'];
    return ListeningEvent(
        songId: id,
        artistKey: artist,
        startedAt: at.toInt(),
        listenedMs: (value['ms'] as num?)?.toInt() ?? 0,
        durationMs: (value['dur'] as num?)?.toInt() ?? 0,
        autoplay: value['auto'] == true,
        explore: value['x'] == true,
        end: end is int && end >= 0 && end < ListenEnd.values.length
            ? ListenEnd.values[end]
            : null,
        source: source is String ? source : null,
        picker: picker is String ? picker : null,
        outcome: ListeningOutcome.values[outcome]);
  }
}
