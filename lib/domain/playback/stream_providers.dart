part of '../domain.dart';

/// A setting a provider needs before it can play (a server address, a user
/// name, a password).
@immutable
class ProviderField {
  const ProviderField(this.key, this.label,
      {this.hint = '', this.secret = false, this.optional = false});
  final String key, label, hint;

  /// Kept out of the `aria` blob and backups (docs/PROVIDERS.md §6).
  final bool secret;
  final bool optional;
}

/// A provider that needs setting up: a self-hosted instance or a server.
abstract interface class ConfigurableStreamProvider implements StreamProvider {
  List<ProviderField> get fields;
  bool get configured;
  void configure(Map<String, String> values);

  /// Reaches the provider with the current settings. Throws a
  /// [ProviderFailure] with a readable message when it cannot.
  Future<void> check();
}

/// Where one provider stands, for the Sources page.
/// Where a provider's audio comes from (docs/PROVIDERS.md §3).
enum ProviderKind {
  /// Music the listener owns: their own server. Tried first.
  owned,

  /// Another way to reach the same YouTube Music song, by its video id.
  youtube,

  /// Another service's catalog. The song is found by matching title, artist
  /// and duration, and may be a different recording.
  catalog,
}

/// The song as another provider lists it.
@immutable
class ProviderMatch {
  const ProviderMatch(this.id, this.score,
      {this.title = '', this.artist = '', this.viaIsrc = false});

  /// The provider's own id for the track.
  final String id;

  /// [TrackMatcher] score, or 1 for an ISRC match.
  final double score;
  final String title, artist;
  final bool viaIsrc;

  MatchConfidence get confidence => score >= TrackMatch.sureScore
      ? MatchConfidence.sure
      : score >= TrackMatch.unsureScore
          ? MatchConfidence.unsure
          : MatchConfidence.none;

  Map<String, Object?> toJson() => {
        'id': id,
        'score': score,
        if (title.isNotEmpty) 'title': title,
        if (artist.isNotEmpty) 'artist': artist,
        if (viaIsrc) 'isrc': true,
      };

  static ProviderMatch? tryParse(Object? row) {
    if (row is! Map) return null;
    final id = row['id'], score = row['score'];
    if (id is! String || score is! num) return null;
    return ProviderMatch(id, score.toDouble(),
        title: row['title'] as String? ?? '',
        artist: row['artist'] as String? ?? '',
        viaIsrc: row['isrc'] == true);
  }
}

/// One way to turn a [Song] into playable audio (docs/PROVIDERS.md §4.1).
abstract interface class StreamProvider {
  /// Stable id, used in settings, health and the kill switch.
  String get id;

  /// The name listeners see.
  String get label;
  ProviderKind get kind;

  /// The platform, configuration and build allow this provider.
  bool get available;

  /// The provider can try [song]: YouTube providers need a video id.
  bool handles(Song song);

  /// Sources for [song], best first. Empty when the provider has no match
  /// (not a fault). Throws when the provider is broken or unreachable.
  /// [failed] are sources that already failed; [fresh] skips caches.
  /// [allowUnsure] accepts a catalog match below the sure score (the
  /// listener chose it).
  Future<List<AudioSourceCandidate>> resolve(Song song,
      {List<AudioSourceCandidate> failed = const [],
      bool fresh = false,
      bool allowUnsure = false});
}

/// A provider that can say how well it matched a song without resolving a
/// stream, for "Try another source".
abstract interface class MatchingStreamProvider implements StreamProvider {
  Future<ProviderMatch?> match(Song song);
}

/// A resolver that wants to hear whether its sources played.
abstract interface class PlaybackOutcomeListener {
  void playbackSucceeded(Song song, AudioSourceCandidate source);
  void playbackFailed(Song song, AudioSourceCandidate source, String reason);

  /// How many times the player may ask for fresh sources after a source
  /// failed: one per extra provider worth trying.
  int get playbackRetries;
}

/// A resolver that can resolve without spending extra requests, for songs
/// resolved ahead of time.
abstract interface class BackgroundPlaybackResolver
    implements PlaybackResolver {
  Future<List<AudioSourceCandidate>> resolveInBackground(Song song);
}

/// A resolver that says, while a song loads, which source it is moving to
/// ("Couldn't play from YouTube Music. Trying NewPipe…").
abstract interface class SourceStatusReporter {
  set onStatus(void Function(Song song, String note)? callback);
}

/// A provider could not be reached or refused the request.
class ProviderFailure implements Exception {
  const ProviderFailure(this.message, {this.forbidden = false});
  final String message;

  /// The provider answered 401/403 or a block page: a longer cooldown.
  final bool forbidden;
  @override
  String toString() => message;
}
