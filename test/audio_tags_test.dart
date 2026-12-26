import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:aria/main.dart';

/// Synthetic files for the tag reader (docs/AUDIO_HIFI.md H4b).
List<int> be32(int v) => [v >> 24 & 255, v >> 16 & 255, v >> 8 & 255, v & 255];
List<int> be24(int v) => [v >> 16 & 255, v >> 8 & 255, v & 255];
List<int> be16(int v) => [v >> 8 & 255, v & 255];
List<int> le32(int v) => [v & 255, v >> 8 & 255, v >> 16 & 255, v >> 24 & 255];
List<int> le16(int v) => [v & 255, v >> 8 & 255];
List<int> syncsafe(int v) =>
    [v >> 21 & 127, v >> 14 & 127, v >> 7 & 127, v & 127];

List<int> vorbisComments(List<String> entries) => [
      ...le32(4),
      ...ascii.encode('ARIA'),
      ...le32(entries.length),
      for (final entry in entries) ...[
        ...le32(utf8.encode(entry).length),
        ...utf8.encode(entry)
      ],
    ];

List<int> flacPicture(List<int> data, {int type = 3}) => [
      ...be32(type),
      ...be32(10),
      ...ascii.encode('image/jpeg'),
      ...be32(0),
      ...List.filled(16, 0),
      ...be32(data.length),
      ...data,
    ];

Uint8List flac({int rate = 96000, int bits = 24, int samples = 96000 * 200}) {
  final info = [
    ...be16(4096), ...be16(4096), ...be24(0), ...be24(0), //
    rate >> 12 & 255,
    rate >> 4 & 255,
    (rate & 15) << 4 | 1 << 1 | (bits - 1) >> 4,
    ((bits - 1) & 15) << 4 | (samples >> 32 & 15),
    ...be32(samples & 0xffffffff),
    ...List.filled(16, 0),
  ];
  final comments = vorbisComments([
    'TITLE=Lossless Song',
    'ARTIST=Some Artist',
    'ALBUM=Some Album',
    'TRACKNUMBER=3/12',
    'DISCNUMBER=2',
    'REPLAYGAIN_TRACK_GAIN=-6.50 dB',
    'REPLAYGAIN_ALBUM_GAIN=-7.00 dB',
  ]);
  final picture = flacPicture([1, 2, 3]);
  return Uint8List.fromList([
    ...ascii.encode('fLaC'),
    0, ...be24(info.length), ...info,
    1, ...be24(8), ...List.filled(8, 0), // padding block, skipped
    4, ...be24(comments.length), ...comments,
    0x80 | 6, ...be24(picture.length), ...picture,
    ...List.filled(64, 0),
  ]);
}

List<int> id3Frame(String id, List<int> body, {bool v4 = false}) => [
      ...ascii.encode(id),
      ...(v4 ? syncsafe : be32)(body.length),
      0,
      0,
      ...body
    ];

Uint8List mp3() {
  final frames = [
    ...id3Frame('TIT2', [0, ...latin1.encode('Caf\u00e9')]),
    // UTF-16 with BOM.
    ...id3Frame(
        'TPE1', [1, 0xff, 0xfe, ...'Bj\u00f6rk'.codeUnits.expand(le16)]),
    ...id3Frame('TALB', [3, ...utf8.encode('Album \u2013 One')]),
    ...id3Frame('TRCK', [0, ...ascii.encode('7')]),
    ...id3Frame('TXXX', [
      0,
      ...ascii.encode('REPLAYGAIN_TRACK_GAIN'),
      0,
      ...ascii.encode('+1.25 dB')
    ]),
    ...id3Frame('APIC', [0, ...ascii.encode('image/png'), 0, 3, 0, 9, 8, 7]),
  ];
  // MPEG-1 layer III, 128 kbps, 44.1 kHz, stereo, with an Info header.
  final frame = [
    0xff, 0xfb, 0x90, 0x00, ...List.filled(32, 0), //
    ...ascii.encode('Info'), ...be32(1), ...be32(1000),
    ...List.filled(300, 0),
  ];
  return Uint8List.fromList([
    ...ascii.encode('ID3'),
    3,
    0,
    0,
    ...syncsafe(frames.length),
    ...frames,
    ...frame,
  ]);
}

Uint8List wav() {
  final info = [
    ...ascii.encode('INFO'),
    ...ascii.encode('INAM'),
    ...le32(5),
    ...ascii.encode('Wave'),
    0,
    0,
  ];
  final fmt = [
    ...le16(1), ...le16(2), ...le32(48000), ...le32(48000 * 6), //
    ...le16(6), ...le16(24),
  ];
  return Uint8List.fromList([
    ...ascii.encode('RIFF'),
    ...le32(0),
    ...ascii.encode('WAVE'),
    ...ascii.encode('fmt '),
    ...le32(fmt.length),
    ...fmt,
    ...ascii.encode('LIST'),
    ...le32(info.length),
    ...info,
    ...ascii.encode('data'),
    ...le32(48000 * 6 * 2),
    0,
    0,
  ]);
}

List<int> box(String type, List<int> body) =>
    [...be32(body.length + 8), ...latin1.encode(type), ...body];

Uint8List m4a() {
  final alacConfig = [
    ...be32(0), ...be32(4096), 0, 24, 40, 10, 14, 2, ...be16(255), //
    ...be32(0), ...be32(0), ...be32(192000),
  ];
  final entry = box('alac', [
    ...List.filled(6, 0), ...be16(1), ...List.filled(8, 0), //
    ...be16(2), ...be16(16), ...be16(0), ...be16(0), ...be32(0xbb800000),
    ...box('alac', alacConfig),
  ]);
  List<int> item(String type, List<int> value) =>
      box(type, box('data', [...be32(1), ...be32(0), ...value]));
  final moov = box('moov', [
    ...box('mvhd',
        [0, 0, 0, 0, ...be32(0), ...be32(0), ...be32(1000), ...be32(61000)]),
    ...box(
        'trak',
        box(
            'mdia',
            box('minf',
                box('stbl', box('stsd', [0, 0, 0, 0, ...be32(1), ...entry]))))),
    ...box(
        'udta',
        box('meta', [
          0,
          0,
          0,
          0,
          ...box('ilst', [
            ...item('\u00a9nam', utf8.encode('Apple Song')),
            ...item('\u00a9ART', utf8.encode('Some Artist')),
            ...item('trkn', [0, 0, 0, 4, 0, 10, 0, 0]),
            ...box('----', [
              ...box('mean', [0, 0, 0, 0, ...ascii.encode('com.apple.iTunes')]),
              ...box('name',
                  [0, 0, 0, 0, ...ascii.encode('replaygain_track_gain')]),
              ...box('data',
                  [...be32(1), ...be32(0), ...ascii.encode('-3.00 dB')]),
            ]),
          ]),
        ])),
  ]);
  return Uint8List.fromList([
    ...box('ftyp', ascii.encode('M4A ')),
    ...box('mdat', List.filled(32, 0)),
    ...moov,
  ]);
}

List<int> oggPage(List<int> packet, int sequence) {
  final laces = <int>[];
  var left = packet.length;
  while (left >= 255) {
    laces.add(255);
    left -= 255;
  }
  laces.add(left);
  return [
    ...ascii.encode('OggS'), 0, sequence == 0 ? 2 : 0, ...List.filled(8, 0), //
    ...le32(1), ...le32(sequence), ...le32(0), laces.length, ...laces,
    ...packet,
  ];
}

Uint8List opus() {
  final head = [
    ...ascii.encode('OpusHead'), 1, 2, ...le16(312), ...le32(44100), //
    ...le16(0), 0,
  ];
  final tags = [
    ...ascii.encode('OpusTags'),
    ...vorbisComments([
      'TITLE=${'Long ' * 80}',
      'ARTIST=Opus Artist',
      'R128_TRACK_GAIN=-1280',
    ]),
  ];
  return Uint8List.fromList([...oggPage(head, 0), ...oggPage(tags, 1)]);
}

Future<AudioTags?> read(Uint8List bytes, {bool picture = false}) =>
    AudioTagReader.read(MemoryByteSource(bytes), picture: picture);

void main() {
  test('FLAC: stream info, Vorbis comments, ReplayGain and the cover',
      () async {
    final tags = (await read(flac(), picture: true))!;
    expect(tags.codec, 'FLAC');
    expect(tags.sampleRate, 96000);
    expect(tags.bitDepth, 24);
    expect(tags.durationMs, 200000);
    expect(tags.title, 'Lossless Song');
    expect(tags.artist, 'Some Artist');
    expect(tags.album, 'Some Album');
    expect(tags.track, 3);
    expect(tags.disc, 2);
    expect(tags.order, 2003);
    expect(tags.trackGainDb, -6.5);
    expect(tags.albumGainDb, -7.0);
    // −18 LUFS + 6.5 dB = −11.5 LUFS, 2.5 dB above YouTube's −14.
    expect(tags.loudnessDb, closeTo(2.5, 1e-9));
    expect(tags.picture, [1, 2, 3]);
    expect(tags.format.quality, AudioQuality.hiRes);
    expect((await read(flac()))!.picture, isNull);
  });

  test('MP3: ID3v2.3 text encodings, TXXX, APIC and the Info frame count',
      () async {
    final tags = (await read(mp3(), picture: true))!;
    expect(tags.codec, 'MP3');
    expect(tags.title, 'Caf\u00e9');
    expect(tags.artist, 'Bj\u00f6rk');
    expect(tags.album, 'Album \u2013 One');
    expect(tags.track, 7);
    expect(tags.trackGainDb, 1.25);
    expect(tags.picture, [9, 8, 7]);
    expect(tags.sampleRate, 44100);
    // 1000 frames × 1152 samples at 44.1 kHz.
    expect(tags.durationMs, 26122);
    expect(tags.format.lossless, isFalse);
  });

  test('WAV: format chunk, length and LIST INFO', () async {
    final tags = (await read(wav()))!;
    expect(tags.codec, 'WAV');
    expect(tags.sampleRate, 48000);
    expect(tags.bitDepth, 24);
    expect(tags.durationMs, 2000);
    expect(tags.title, 'Wave');
    expect(tags.format.quality, AudioQuality.hiRes);
  });

  test('M4A: moov after mdat, ALAC config, ilst and freeform ReplayGain',
      () async {
    final tags = (await read(m4a()))!;
    expect(tags.codec, 'ALAC');
    expect(tags.bitDepth, 24);
    expect(tags.sampleRate, 192000);
    expect(tags.durationMs, 61000);
    expect(tags.title, 'Apple Song');
    expect(tags.artist, 'Some Artist');
    expect(tags.track, 4);
    expect(tags.trackGainDb, -3.0);
  });

  test('Ogg Opus: comments across pages and R128 gain', () async {
    final tags = (await read(opus()))!;
    expect(tags.codec, 'Opus');
    expect(tags.sampleRate, 44100);
    expect(tags.artist, 'Opus Artist');
    // −1280 / 256 = −5 dB to −23 LUFS, which is 0 dB to −18 LUFS.
    expect(tags.trackGainDb, 0);
  });

  test('unknown or broken files read as null, never throw', () async {
    expect(
        await read(Uint8List.fromList(ascii.encode('hello world!'))), isNull);
    expect(await read(Uint8List(0)), isNull);
    final cut = flac().sublist(0, 30);
    expect(await read(Uint8List.fromList(cut)), isNull);
  });
}
