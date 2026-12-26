part of '../domain.dart';

/// What a file's tags and stream header say (docs/AUDIO_HIFI.md H4b).
/// FLAC (Vorbis comments, STREAMINFO, PICTURE), MP3 (ID3v2.2–2.4, the first
/// frame and a Xing/Info header), WAV (fmt, data, LIST INFO), MP4/M4A
/// (mvhd, stsd, ilst) and Ogg Opus/Vorbis (comments). Missing fields stay
/// empty or null; nothing is guessed.
@immutable
class AudioTags {
  const AudioTags({
    this.codec = '',
    this.title = '',
    this.artist = '',
    this.album = '',
    this.albumArtist = '',
    this.track,
    this.disc,
    this.durationMs,
    this.sampleRate,
    this.bitDepth,
    this.bitrate,
    this.trackGainDb,
    this.albumGainDb,
    this.picture,
  });

  final String codec, title, artist, album, albumArtist;
  final int? track, disc, durationMs, sampleRate, bitDepth, bitrate;

  /// ReplayGain 2.0 gains (to reach −18 LUFS), in dB. Opus R128 gains are
  /// converted to the same reference.
  final double? trackGainDb, albumGainDb;

  /// The embedded cover (front cover first), when asked for.
  final Uint8List? picture;

  /// How much louder than YouTube's −14 LUFS reference the track is, in dB:
  /// the meaning of [AudioSourceCandidate.loudnessDb]. ReplayGain's track
  /// gain reaches −18 LUFS, so the track sits at −18 − gain.
  double? get loudnessDb {
    final gain = trackGainDb;
    return gain == null ? null : -18 - gain + 14;
  }

  /// Disc × 1000 + track, the order MediaStore uses.
  int? get order =>
      track == null ? null : (disc ?? 1) * 1000 + track!.clamp(0, 999);

  AudioFormatInfo get format => AudioFormatInfo(
      codec: codec,
      bitrate: bitrate,
      sampleRate: sampleRate,
      bitDepth: bitDepth);
}
