part of '../../app/app.dart';

/// Random access to an audio file's bytes: a file on disk (desktop), a
/// MediaStore URI over `aria/library` (Android), or bytes in memory (tests).
/// A read past the end returns what there is.
abstract interface class AudioByteSource {
  /// The file size in bytes, or null when unknown.
  int? get length;
  Future<Uint8List> read(int offset, int count);
}

class MemoryByteSource implements AudioByteSource {
  MemoryByteSource(this.bytes);
  final Uint8List bytes;
  @override
  int? get length => bytes.length;
  @override
  Future<Uint8List> read(int offset, int count) async {
    if (offset >= bytes.length || offset < 0) return Uint8List(0);
    return Uint8List.sublistView(
        bytes, offset, min(bytes.length, offset + count));
  }
}

class FileByteSource implements AudioByteSource {
  FileByteSource(this._file, this.length);
  final io.RandomAccessFile _file;
  @override
  final int length;
  @override
  Future<Uint8List> read(int offset, int count) async {
    if (offset >= length || offset < 0) return Uint8List(0);
    await _file.setPosition(offset);
    return _file.read(min(count, length - offset));
  }
}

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

  static const _maxBox = 16 << 20;

  /// Reads [source]. Null when the format is not one of the above.
  static Future<AudioTags?> read(AudioByteSource source,
      {bool picture = false}) async {
    try {
      return await _Reader(source, picture).read();
    } on RangeError {
      return null;
    } on FormatException {
      return null;
    }
  }

  /// Reads the file at [path]; null when it cannot be read or parsed.
  static Future<AudioTags?> readFile(String path,
      {bool picture = false}) async {
    io.RandomAccessFile? file;
    try {
      file = await io.File(path).open();
      return await read(FileByteSource(file, await file.length()),
          picture: picture);
    } on io.FileSystemException {
      return null;
    } finally {
      await file?.close();
    }
  }
}

/// A gain such as "-6.54 dB" or "+1.2".
double? _tagGain(String? value) {
  if (value == null) return null;
  final match = RegExp(r'[-+]?\d+(?:\.\d+)?').firstMatch(value);
  final gain = match == null ? null : double.tryParse(match.group(0)!);
  return gain == null || !gain.isFinite || gain.abs() > 60 ? null : gain;
}

/// "3" or "3/12".
int? _tagNumber(String? value) {
  if (value == null) return null;
  final match = RegExp(r'^\s*(\d+)').firstMatch(value);
  final number = match == null ? null : int.tryParse(match.group(1)!);
  return number == null || number <= 0 ? null : number;
}

int _u16be(Uint8List b, int o) => b[o] << 8 | b[o + 1];
int _u24be(Uint8List b, int o) => b[o] << 16 | b[o + 1] << 8 | b[o + 2];
int _u32be(Uint8List b, int o) =>
    b[o] << 24 | b[o + 1] << 16 | b[o + 2] << 8 | b[o + 3];
int _u16le(Uint8List b, int o) => b[o] | b[o + 1] << 8;
int _u32le(Uint8List b, int o) =>
    b[o] | b[o + 1] << 8 | b[o + 2] << 16 | b[o + 3] << 24;
int _syncsafe(Uint8List b, int o) =>
    (b[o] & 0x7f) << 21 |
    (b[o + 1] & 0x7f) << 14 |
    (b[o + 2] & 0x7f) << 7 |
    (b[o + 3] & 0x7f);
String _ascii(Uint8List b, int o, int n) =>
    String.fromCharCodes(b.sublist(o, o + n));

/// Builds [AudioTags] from parsed fields.
class _Fields {
  String codec = '', title = '', artist = '', album = '', albumArtist = '';
  int? track, disc, durationMs, sampleRate, bitDepth, bitrate;
  double? trackGain, albumGain;
  Uint8List? picture;
  int pictureRank = 99;

  void offerPicture(Uint8List data, {required bool front}) {
    final rank = front ? 0 : 1;
    if (data.isEmpty || rank >= pictureRank) return;
    picture = data;
    pictureRank = rank;
  }

  /// A Vorbis comment, an ID3 TXXX or an MP4 freeform item.
  void comment(String key, String value) {
    final text = value.trim();
    if (text.isEmpty) return;
    switch (key.toUpperCase()) {
      case 'TITLE':
        if (title.isEmpty) title = text;
      case 'ARTIST':
        if (artist.isEmpty) artist = text;
      case 'ALBUM':
        if (album.isEmpty) album = text;
      case 'ALBUMARTIST' || 'ALBUM ARTIST' || 'ALBUM_ARTIST':
        if (albumArtist.isEmpty) albumArtist = text;
      case 'TRACKNUMBER' || 'TRACK':
        track ??= _tagNumber(text);
      case 'DISCNUMBER' || 'DISC':
        disc ??= _tagNumber(text);
      case 'REPLAYGAIN_TRACK_GAIN':
        trackGain ??= _tagGain(text);
      case 'REPLAYGAIN_ALBUM_GAIN':
        albumGain ??= _tagGain(text);
      // Opus: Q7.8 gain to −23 LUFS (RFC 7845); as ReplayGain to −18 LUFS.
      case 'R128_TRACK_GAIN':
        final q = int.tryParse(text);
        if (q != null) trackGain ??= q / 256 + 5;
      case 'R128_ALBUM_GAIN':
        final q = int.tryParse(text);
        if (q != null) albumGain ??= q / 256 + 5;
    }
  }

  AudioTags build() => AudioTags(
      codec: codec,
      title: title,
      artist: artist,
      album: album,
      albumArtist: albumArtist,
      track: track,
      disc: disc,
      durationMs: durationMs != null && durationMs! > 0 ? durationMs : null,
      sampleRate: sampleRate != null && sampleRate! > 0 ? sampleRate : null,
      bitDepth: bitDepth != null && bitDepth! > 0 ? bitDepth : null,
      bitrate: bitrate != null && bitrate! > 0 ? bitrate : null,
      trackGainDb: trackGain,
      albumGainDb: albumGain,
      picture: picture);
}

class _Reader {
  _Reader(this.source, this.wantPicture);
  final AudioByteSource source;
  final bool wantPicture;
  final f = _Fields();

  Future<Uint8List> _need(int offset, int count) async {
    final bytes = await source.read(offset, count);
    if (bytes.length < count) throw RangeError('short read');
    return bytes;
  }

  Future<AudioTags?> read() async {
    final head = await source.read(0, 12);
    if (head.length < 4) return null;
    final magic = _ascii(head, 0, 4);
    if (magic == 'fLaC') {
      await _flac(0);
    } else if (magic.startsWith('ID3')) {
      final header = await _need(0, 10);
      final end =
          10 + _syncsafe(header, 6) + ((header[5] & 0x10) != 0 ? 10 : 0);
      await _id3(header);
      final next = await source.read(end, 4);
      if (next.length == 4 && _ascii(next, 0, 4) == 'fLaC') {
        await _flac(end);
      } else {
        await _mp3(end);
        if (f.codec.isEmpty) f.codec = 'MP3';
      }
    } else if (magic == 'RIFF' &&
        head.length >= 12 &&
        _ascii(head, 8, 4) == 'WAVE') {
      await _wav();
    } else if (head.length >= 8 && _ascii(head, 4, 4) == 'ftyp') {
      await _mp4();
    } else if (magic == 'OggS') {
      await _ogg();
    } else if (head[0] == 0xff && head[1] & 0xe0 == 0xe0) {
      await _mp3(0);
    } else {
      return null;
    }
    return f.codec.isEmpty ? null : f.build();
  }

  // FLAC: metadata blocks after the marker.
  Future<void> _flac(int start) async {
    f.codec = 'FLAC';
    var offset = start + 4;
    for (var i = 0; i < 128; i++) {
      final header = await _need(offset, 4);
      final last = header[0] & 0x80 != 0;
      final type = header[0] & 0x7f;
      final size = _u24be(header, 1);
      offset += 4;
      if (type == 0 && size >= 18) {
        final b = await _need(offset, 18);
        final rate = b[10] << 12 | b[11] << 4 | b[12] >> 4;
        final bits = ((b[12] & 0x01) << 4 | b[13] >> 4) + 1;
        final samples = (b[13] & 0x0f) * 0x100000000 + _u32be(b, 14);
        f.sampleRate = rate;
        f.bitDepth = bits;
        if (rate > 0 && samples > 0) {
          f.durationMs = (samples * 1000 / rate).round();
          final total = source.length;
          if (total != null) {
            f.bitrate = ((total - offset) * 8 * rate / samples).round();
          }
        }
      } else if (type == 4) {
        _vorbisComments(await _need(offset, size), 0);
      } else if (type == 6 && wantPicture && size < AudioTags._maxBox) {
        _flacPicture(await _need(offset, size), 0);
      }
      offset += size;
      if (last) break;
    }
  }

  void _flacPicture(Uint8List b, int o) {
    final type = _u32be(b, o);
    final mimeLength = _u32be(b, o + 4);
    var p = o + 8 + mimeLength;
    final descLength = _u32be(b, p);
    p += 4 + descLength + 16;
    final length = _u32be(b, p);
    p += 4;
    if (p + length > b.length) return;
    f.offerPicture(Uint8List.fromList(b.sublist(p, p + length)),
        front: type == 3);
  }

  void _vorbisComments(Uint8List b, int o) {
    final vendor = _u32le(b, o);
    var p = o + 4 + vendor;
    final count = _u32le(b, p);
    p += 4;
    for (var i = 0; i < count && p + 4 <= b.length; i++) {
      final length = _u32le(b, p);
      p += 4;
      if (p + length > b.length) break;
      final entry = utf8.decode(b.sublist(p, p + length), allowMalformed: true);
      p += length;
      final eq = entry.indexOf('=');
      if (eq <= 0) continue;
      final key = entry.substring(0, eq);
      final value = entry.substring(eq + 1);
      if (key.toUpperCase() == 'METADATA_BLOCK_PICTURE' && wantPicture) {
        try {
          _flacPicture(base64.decode(value.trim()), 0);
        } on FormatException {
          // A broken picture is skipped.
        } on RangeError {
          // Same.
        }
        continue;
      }
      f.comment(key, value);
    }
  }

  /// Comments that may be cut off at the end of what was read.
  void _safeComments(Uint8List b, int o) {
    try {
      _vorbisComments(b, o);
    } on RangeError {
      // Keep what was read.
    }
  }

  // ID3v2.2–2.4 at the start of the file.
  Future<void> _id3(Uint8List header) async {
    final major = header[3];
    final flags = header[5];
    final size = _syncsafe(header, 6);
    if (size <= 0 || size > AudioTags._maxBox) return;
    var b = await _need(10, size);
    if (flags & 0x80 != 0 && major < 4) b = _unsync(b);
    var p = 0;
    if (flags & 0x40 != 0) {
      p = major == 4 ? _syncsafe(b, 0) : _u32be(b, 0) + 4;
    }
    final idLength = major == 2 ? 3 : 4;
    final headerLength = major == 2 ? 6 : 10;
    while (p + headerLength <= b.length) {
      final id = _ascii(b, p, idLength);
      if (id.codeUnitAt(0) == 0) break;
      final length = major == 2
          ? _u24be(b, p + 3)
          : major == 4
              ? _syncsafe(b, p + 4)
              : _u32be(b, p + 4);
      final body = p + headerLength;
      if (length <= 0 || body + length > b.length) break;
      _id3Frame(id, Uint8List.sublistView(b, body, body + length));
      p = body + length;
    }
  }

  static Uint8List _unsync(Uint8List b) {
    final out = BytesBuilder(copy: false);
    for (var i = 0; i < b.length; i++) {
      out.addByte(b[i]);
      if (b[i] == 0xff && i + 1 < b.length && b[i + 1] == 0) i++;
    }
    return out.toBytes();
  }

  void _id3Frame(String id, Uint8List b) {
    String text() => _id3Text(b, 1, b.length, b[0]).split('\u0000').first;
    switch (id) {
      case 'TIT2' || 'TT2':
        f.comment('TITLE', text());
      case 'TPE1' || 'TP1':
        f.comment('ARTIST', text());
      case 'TALB' || 'TAL':
        f.comment('ALBUM', text());
      case 'TPE2' || 'TP2':
        f.comment('ALBUMARTIST', text());
      case 'TRCK' || 'TRK':
        f.comment('TRACKNUMBER', text());
      case 'TPOS' || 'TPA':
        f.comment('DISCNUMBER', text());
      case 'TXXX' || 'TXX':
        final parts = _id3Text(b, 1, b.length, b[0]).split('\u0000');
        if (parts.length >= 2) f.comment(parts[0], parts[1]);
      case 'APIC' when wantPicture:
        final encoding = b[0];
        var p = 1;
        while (p < b.length && b[p] != 0) {
          p++;
        }
        p++;
        if (p >= b.length) return;
        final type = b[p++];
        p = _skipTerminated(b, p, encoding);
        if (p < b.length) {
          f.offerPicture(Uint8List.fromList(b.sublist(p)), front: type == 3);
        }
      case 'PIC' when wantPicture:
        if (b.length < 6) return;
        final type = b[4];
        final p = _skipTerminated(b, 5, b[0]);
        if (p < b.length) {
          f.offerPicture(Uint8List.fromList(b.sublist(p)), front: type == 3);
        }
    }
  }

  static int _skipTerminated(Uint8List b, int p, int encoding) {
    if (encoding == 1 || encoding == 2) {
      while (p + 1 < b.length && (b[p] != 0 || b[p + 1] != 0)) {
        p += 2;
      }
      return p + 2;
    }
    while (p < b.length && b[p] != 0) {
      p++;
    }
    return p + 1;
  }

  static String _id3Text(Uint8List b, int start, int end, int encoding) {
    if (start >= end) return '';
    final bytes = b.sublist(start, end);
    switch (encoding) {
      case 0:
        return latin1.decode(bytes);
      case 3:
        return utf8.decode(bytes, allowMalformed: true);
      default:
        var littleEndian = false;
        var p = 0;
        if (encoding == 1 && bytes.length >= 2) {
          if (bytes[0] == 0xff && bytes[1] == 0xfe) {
            littleEndian = true;
            p = 2;
          } else if (bytes[0] == 0xfe && bytes[1] == 0xff) {
            p = 2;
          }
        }
        final units = <int>[];
        for (; p + 1 < bytes.length; p += 2) {
          final unit = littleEndian
              ? bytes[p] | bytes[p + 1] << 8
              : bytes[p] << 8 | bytes[p + 1];
          // A new BOM after a terminator (TXXX value).
          if (unit == 0xfeff && units.isNotEmpty && units.last == 0) continue;
          if (unit == 0xfffe && units.isNotEmpty && units.last == 0) {
            littleEndian = !littleEndian;
            continue;
          }
          units.add(unit);
        }
        return String.fromCharCodes(units);
    }
  }

  static const _mp3Bitrates = [
    [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320], // V1 L3
    [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160], // V2 L3
  ];
  static const _mp3Rates = [44100, 48000, 32000];

  // The first MPEG layer III frame after the tag, and its Xing/Info header.
  Future<void> _mp3(int start) async {
    final b = await source.read(start, 8192);
    for (var i = 0; i + 4 <= b.length; i++) {
      if (b[i] != 0xff || b[i + 1] & 0xe0 != 0xe0) continue;
      final version = b[i + 1] >> 3 & 0x03; // 3 = V1, 2 = V2, 0 = V2.5
      final layer = b[i + 1] >> 1 & 0x03; // 1 = layer III
      final bitrateIndex = b[i + 2] >> 4;
      final rateIndex = b[i + 2] >> 2 & 0x03;
      if (version == 1 ||
          layer != 1 ||
          bitrateIndex == 0 ||
          bitrateIndex == 15 ||
          rateIndex == 3) {
        continue;
      }
      final v1 = version == 3;
      final rate = _mp3Rates[rateIndex] ~/
          (v1
              ? 1
              : version == 2
                  ? 2
                  : 4);
      final kbps = _mp3Bitrates[v1 ? 0 : 1][bitrateIndex];
      f
        ..codec = 'MP3'
        ..sampleRate = rate
        ..bitrate = kbps * 1000;
      final mono = b[i + 3] >> 6 == 3;
      final side = v1 ? (mono ? 17 : 32) : (mono ? 9 : 17);
      final x = i + 4 + side;
      final samplesPerFrame = v1 ? 1152 : 576;
      if (x + 12 <= b.length) {
        final tag = _ascii(b, x, 4);
        if ((tag == 'Xing' || tag == 'Info') && _u32be(b, x + 4) & 1 != 0) {
          final frames = _u32be(b, x + 8);
          f.durationMs = (frames * samplesPerFrame * 1000 / rate).round();
          final total = source.length;
          if (total != null && f.durationMs! > 0) {
            f.bitrate = ((total - start - i) * 8000 / f.durationMs!).round();
          }
          return;
        }
      }
      final total = source.length;
      if (total != null) {
        f.durationMs = ((total - start - i) * 8 / kbps).round();
      }
      return;
    }
  }

  // RIFF WAVE chunks.
  Future<void> _wav() async {
    f.codec = 'WAV';
    var offset = 12;
    var byteRate = 0;
    for (var i = 0; i < 64; i++) {
      final header = await source.read(offset, 8);
      if (header.length < 8) break;
      final id = _ascii(header, 0, 4);
      final size = _u32le(header, 4);
      final body = offset + 8;
      if (id == 'fmt ' && size >= 16) {
        final b = await _need(body, 16);
        f.sampleRate = _u32le(b, 4);
        byteRate = _u32le(b, 8);
        f.bitDepth = _u16le(b, 14);
        f.bitrate = byteRate * 8;
      } else if (id == 'data') {
        if (byteRate > 0) f.durationMs = (size * 1000 / byteRate).round();
      } else if (id == 'LIST' && size < AudioTags._maxBox) {
        final b = await _need(body, size);
        if (_ascii(b, 0, 4) == 'INFO') {
          var p = 4;
          while (p + 8 <= b.length) {
            final key = _ascii(b, p, 4);
            final length = _u32le(b, p + 4);
            if (p + 8 + length > b.length) break;
            final value = utf8
                .decode(b.sublist(p + 8, p + 8 + length), allowMalformed: true)
                .split('\u0000')
                .first;
            switch (key) {
              case 'INAM':
                f.comment('TITLE', value);
              case 'IART':
                f.comment('ARTIST', value);
              case 'IPRD':
                f.comment('ALBUM', value);
              case 'ITRK' || 'IPRT':
                f.comment('TRACKNUMBER', value);
            }
            p += 8 + length + (length & 1);
          }
        }
      }
      offset = body + size + (size & 1);
    }
  }

  // MP4/M4A: walk the boxes to moov, then mvhd, stsd and ilst.
  Future<void> _mp4() async {
    var offset = 0;
    final total = source.length;
    for (var i = 0; i < 64; i++) {
      final header = await source.read(offset, 16);
      if (header.length < 8) break;
      var size = _u32be(header, 0);
      final type = _ascii(header, 4, 4);
      var headerLength = 8;
      if (size == 1 && header.length >= 16) {
        size = _u32be(header, 8) * 0x100000000 + _u32be(header, 12);
        headerLength = 16;
      } else if (size == 0) {
        size = (total ?? offset) - offset;
      }
      if (size < headerLength) break;
      if (type == 'moov') {
        if (size > AudioTags._maxBox) break;
        final moov = await _need(offset + headerLength, size - headerLength);
        _mp4Boxes(moov, 0, moov.length, 'moov');
        break;
      }
      offset += size;
    }
    if (f.codec.isEmpty) f.codec = 'AAC';
  }

  static const _containers = {
    'moov', 'trak', 'mdia', 'minf', 'stbl', 'udta', 'ilst', //
  };

  void _mp4Boxes(Uint8List b, int start, int end, String parent) {
    var p = start;
    while (p + 8 <= end) {
      var size = _u32be(b, p);
      final type = latin1.decode(b.sublist(p + 4, p + 8));
      if (size == 0) size = end - p;
      if (size < 8 || p + size > end) break;
      final body = p + 8;
      final boxEnd = p + size;
      if (_containers.contains(type)) {
        _mp4Boxes(b, body, boxEnd, type);
      } else if (type == 'meta') {
        _mp4Boxes(b, body + 4, boxEnd, type);
      } else if (type == 'mvhd') {
        final version = b[body];
        final scale =
            version == 1 ? _u32be(b, body + 20) : _u32be(b, body + 12);
        final duration = version == 1
            ? _u32be(b, body + 24) * 0x100000000 + _u32be(b, body + 28)
            : _u32be(b, body + 16);
        if (scale > 0) f.durationMs = (duration * 1000 / scale).round();
      } else if (type == 'stsd' && f.codec.isEmpty) {
        // Version/flags and count, then the first sample entry.
        final entry = body + 8;
        if (entry + 36 <= boxEnd) {
          final format = _ascii(b, entry + 4, 4);
          f.codec = switch (format) {
            'alac' => 'ALAC',
            'fLaC' => 'FLAC',
            'Opus' => 'Opus',
            'mp4a' => 'AAC',
            _ => 'AAC',
          };
          final sampleSize = _u16be(b, entry + 26);
          final rate = _u32be(b, entry + 32) >> 16;
          if (rate > 0) f.sampleRate = rate;
          if (f.codec == 'ALAC' || f.codec == 'FLAC') f.bitDepth = sampleSize;
          // The ALAC config holds the real depth and a 32-bit rate (the
          // entry's 16.16 rate cannot say 96 or 192 kHz).
          if (format == 'alac' &&
              entry + 72 <= boxEnd &&
              _ascii(b, entry + 40, 4) == 'alac') {
            f.bitDepth = b[entry + 53];
            final full = _u32be(b, entry + 68);
            if (full > 0) f.sampleRate = full;
          }
        }
      } else if (parent == 'ilst') {
        _mp4Item(type, b, body, boxEnd);
      }
      p = boxEnd;
    }
  }

  void _mp4Item(String type, Uint8List b, int start, int end) {
    String? name;
    var p = start;
    while (p + 8 <= end) {
      final size = _u32be(b, p);
      if (size < 8 || p + size > end) return;
      final kind = _ascii(b, p + 4, 4);
      if (kind == 'name' && size > 12) {
        name = utf8.decode(b.sublist(p + 12, p + size), allowMalformed: true);
      } else if (kind == 'data' && size >= 16) {
        final value = Uint8List.sublistView(b, p + 16, p + size);
        String text() => utf8.decode(value, allowMalformed: true);
        switch (type) {
          case '\u00a9nam':
            f.comment('TITLE', text());
          case '\u00a9ART':
            f.comment('ARTIST', text());
          case '\u00a9alb':
            f.comment('ALBUM', text());
          case 'aART':
            f.comment('ALBUMARTIST', text());
          case 'trkn' when value.length >= 4:
            final n = _u16be(value, 2);
            if (n > 0) f.track ??= n;
          case 'disk' when value.length >= 4:
            final n = _u16be(value, 2);
            if (n > 0) f.disc ??= n;
          case 'covr' when wantPicture:
            f.offerPicture(Uint8List.fromList(value), front: true);
          case '----' when name != null:
            f.comment(name, text());
        }
      }
      p += size;
    }
  }

  // Ogg: the identification and comment packets in the first pages.
  Future<void> _ogg() async {
    final b = await source.read(0, wantPicture ? 1 << 20 : 1 << 18);
    final packets = <BytesBuilder>[BytesBuilder(copy: false)];
    var p = 0;
    while (p + 27 <= b.length && packets.length < 4) {
      if (_ascii(b, p, 4) != 'OggS') break;
      final segments = b[p + 26];
      var data = p + 27 + segments;
      for (var i = 0; i < segments; i++) {
        final lace = b[p + 27 + i];
        if (data + lace > b.length) break;
        packets.last.add(b.sublist(data, data + lace));
        data += lace;
        if (lace < 255) packets.add(BytesBuilder(copy: false));
      }
      p = data;
    }
    final done = [for (final packet in packets) packet.toBytes()];
    if (done.length < 2) return;
    final id = done[0];
    if (id.length >= 19 && _ascii(id, 0, 8) == 'OpusHead') {
      f
        ..codec = 'Opus'
        ..sampleRate = _u32le(id, 12);
      final tags = done[1];
      if (tags.length > 8 && _ascii(tags, 0, 8) == 'OpusTags') {
        _safeComments(tags, 8);
      }
    } else if (id.length >= 30 && _ascii(id, 1, 6) == 'vorbis') {
      f
        ..codec = 'Vorbis'
        ..sampleRate = _u32le(id, 12)
        ..bitrate = _u32le(id, 20);
      final tags = done[1];
      if (tags.length > 7 && _ascii(tags, 1, 6) == 'vorbis') {
        _safeComments(tags, 7);
      }
    }
  }
}
