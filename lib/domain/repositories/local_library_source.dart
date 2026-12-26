part of '../domain.dart';

/// The music files on this device (channel `aria/library`, Android
/// MediaStore). docs/AUDIO_HIFI.md H4a.
abstract interface class LocalLibrarySource {
  /// True when the app may read audio files. Never prompts.
  Future<bool> hasAccess();

  /// Shows the system prompt. True when access was given.
  Future<bool> requestAccess();

  /// Every music file MediaStore knows, newest first.
  Future<List<Song>> scan();

  /// Covers for albums, `{album id: a track's URI}` in, `{album id: artwork
  /// URL}` out. Albums without art are left out.
  Future<Map<String, String>> artwork(Map<String, String> albums);

  /// What [song]'s file says about itself: ReplayGain, and the bit depth and
  /// rate MediaStore leaves out before Android 14. Null when unreadable.
  Future<AudioTags?> tags(Song song);
}

/// A local library made up of folders selected by the listener.
abstract interface class FolderLibrarySource implements LocalLibrarySource {
  List<String> get folders;

  /// Asks for a folder and adds it. False when cancelled.
  Future<bool> addFolder();
  Future<void> removeFolder(String path);
}
