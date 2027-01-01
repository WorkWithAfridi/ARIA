import 'dart:math';

/// How loud and how bright a song is, measured from its own audio while it
/// played. Both are 0..1.
class SoundProfile {
  const SoundProfile(this.energy, this.brightness);
  final double energy, brightness;

  /// 0 (alike) to 1 (opposite).
  double distanceTo(SoundProfile other) => min(
      1,
      (energy - other.energy).abs() * 1.2 +
          (brightness - other.brightness).abs() * .6);

  /// From one spectrum: magnitudes in dBFS, log-spaced from 20 Hz to
  /// 20 kHz. Null for silence or an unusable reading.
  static SoundProfile? fromSpectrum(List<double> decibels) {
    if (decibels.length < 8) return null;
    var total = 0.0, weighted = 0.0;
    for (var i = 0; i < decibels.length; i++) {
      final db = decibels[i];
      if (!db.isFinite) continue;
      final power = pow(10, db.clamp(-120.0, 6.0) / 10).toDouble();
      total += power;
      weighted += power * i / (decibels.length - 1);
    }
    if (total < 1e-7) return null;
    final loudness = 10 * log(total) / ln10;
    return SoundProfile(((loudness + 50) / 50).clamp(0.0, 1.0),
        (weighted / total).clamp(0.0, 1.0));
  }
}

/// Sound profiles of songs that have played, newest last and bounded.
class SoundLibrary {
  final Map<String, (double, double, int)> _songs = {};
  static const maxSongs = 600;

  int get length => _songs.length;

  void add(String id, SoundProfile sample) {
    final old = _songs.remove(id);
    final n = min(old?.$3 ?? 0, 7);
    _songs[id] = (
      ((old?.$1 ?? 0) * n + sample.energy) / (n + 1),
      ((old?.$2 ?? 0) * n + sample.brightness) / (n + 1),
      n + 1
    );
    while (_songs.length > maxSongs) {
      _songs.remove(_songs.keys.first);
    }
  }

  SoundProfile? of(String id) {
    final song = _songs[id];
    return song == null ? null : SoundProfile(song.$1, song.$2);
  }

  Map<String, Object?> toJson() => {
        for (final entry in _songs.entries)
          entry.key: [
            (entry.value.$1 * 100).round(),
            (entry.value.$2 * 100).round(),
            entry.value.$3
          ]
      };

  void restore(Object? raw) {
    _songs.clear();
    if (raw is! Map) return;
    raw.forEach((id, row) {
      if (id is! String || row is! List || row.length != 3) return;
      if (row.any((v) => v is! int)) return;
      _songs[id] = (
        (row[0] as int).clamp(0, 100) / 100,
        (row[1] as int).clamp(0, 100) / 100,
        max(1, row[2] as int)
      );
    });
  }

  void clear() => _songs.clear();
}
