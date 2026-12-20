part of '../../app/app.dart';

enum PreviewStatus { loading, ready, playing, paused, ended, error }

/// A clip player event, tagged with the card it belongs to.
class PreviewEvent {
  const PreviewEvent(this.id, this.status,
      {this.position = Duration.zero, this.duration, this.error});
  final String id;
  final PreviewStatus status;
  final Duration position;
  final Duration? duration;
  final String? error;
}

/// Explore's clip player. It is separate from [AudioEngine]: no media
/// session, no background playback, and the main queue is never touched.
abstract interface class PreviewEngine {
  Stream<PreviewEvent> get events;

  /// Prepares [id] parked at [start] so a later [play] starts at once.
  Future<void> load(String id, AudioSourceCandidate source,
      {required Duration start});

  /// Plays a prepared clip from [start] for [clip], fading in and out.
  Future<void> play(String id,
      {required Duration start, required Duration clip, bool loop = false});
  Future<void> pause();
  Future<void> resume();

  /// Releases every prepared clip except [ids].
  Future<void> keepOnly(Set<String> ids);
  Future<void> stop();
  Future<void> dispose();
}
