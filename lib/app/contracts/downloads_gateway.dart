import '../../domain/domain.dart';

/// How a download is saved. Original keeps the streamed codec and MP3 re-encodes it.
enum DownloadFormat { original, mp3 }

typedef TrackDownloadProgress = ({String id, double progress, String stage});

/// Lets playback use saved tracks without depending on downloads screen state.
abstract interface class DownloadedTracks {
  bool hasFile(String id);
  Future<String?> findFile(String id);
}

abstract interface class DownloadsGateway {
  Stream<TrackDownloadProgress> get progress;

  /// Saves into [folder] when one is given, else the platform's default.
  Future<String?> download(Song song, AudioSourceCandidate source,
      {required bool wifiOnly,
      required DownloadFormat format,
      required String mp3Bitrate,
      String? folder});

  /// Where downloads go when no folder was chosen, or null when the platform
  /// does not say ([Feature.downloadFolder]).
  Future<String?> defaultFolder();

  /// Asks the listener for a download folder; null when they cancel.
  Future<String?> chooseFolder();

  Future<void> cancel(String id);
  Future<bool> exists(String uri);

  /// The saved file's current URI, or null when it is gone. iOS gives the
  /// app a new container folder on every install, so a stored path can need
  /// re-rooting into today's folder.
  Future<String?> locate(String uri);

  /// Downloads that finished while no call was waiting for them (iOS ended
  /// the app during a background transfer), by song id. Each is reported once.
  Future<Map<String, String>> recovered();
  Future<bool> delete(String uri);
  Future<int?> size(String uri);
  Future<void> share(String uri);
}

class DownloadFailure implements Exception {
  const DownloadFailure(this.message);

  final String? message;
}
