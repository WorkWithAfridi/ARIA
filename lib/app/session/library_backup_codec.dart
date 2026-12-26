import 'dart:convert';

typedef LibraryBackupPreview = ({
  DateTime? exportedAt,
  int likes,
  int playlists,
  int saved,
  int hidden,
});

abstract final class LibraryBackupCodec {
  static const _format = 'aria-library';
  static const _version = 1;

  static Map<String, dynamic>? decode(String text) {
    try {
      final value = jsonDecode(text);
      if (value is! Map<String, dynamic>) return null;
      final format = value['format'];
      final version = value['version'];
      if ((format != _format && format != 'stillwave-library') ||
          version is! int ||
          version > _version) return null;
      return value;
    } on FormatException {
      return null;
    }
  }

  static LibraryBackupPreview? preview(String text) {
    final backup = decode(text);
    if (backup == null) return null;

    int count(Object? value) => switch (value) {
          List() => value.length,
          Map() => value.length,
          _ => 0,
        };

    return (
      exportedAt: DateTime.tryParse('${backup['exportedAt']}'),
      likes: count(backup['likes']),
      playlists: count(backup['playlists']),
      saved: count(backup['savedCollections']),
      hidden: count(backup['hiddenTracks']) + count(backup['hiddenArtists']),
    );
  }

  static String encode(Map<String, Object?> library, DateTime exportedAt) =>
      jsonEncode({
        'format': _format,
        'version': _version,
        'exportedAt': exportedAt.toIso8601String(),
        ...library,
      });
}
