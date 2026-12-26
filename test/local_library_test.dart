import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aria/main.dart';

/// Library ▸ On this device (docs/AUDIO_HIFI.md H4a).
class FakeLocalFiles implements LocalLibrarySource {
  FakeLocalFiles({this.granted = false, this.allow = true, this.fail = false});
  bool granted, allow, fail;
  int scans = 0, prompts = 0;
  Map<String, String> covers = const {};
  List<Song> extra = const [];
  Map<String, String>? asked;

  @override
  Future<Map<String, String>> artwork(Map<String, String> albums) async {
    asked = albums;
    return {
      for (final id in albums.keys)
        if (covers[id] != null) id: covers[id]!
    };
  }

  AudioTags? fileTags;
  int tagReads = 0;

  @override
  Future<AudioTags?> tags(Song song) async {
    tagReads++;
    return fileTags;
  }

  @override
  Future<bool> hasAccess() async => granted;

  @override
  Future<bool> requestAccess() async {
    prompts++;
    granted = allow;
    return granted;
  }

  @override
  Future<List<Song>> scan() async {
    scans++;
    if (fail) throw StateError('scan');
    return [flac, mp3, ...extra];
  }
}

class NoRemote implements PlaybackResolver {
  int calls = 0;
  @override
  Future<List<AudioSourceCandidate>> resolve(Song song) async {
    calls++;
    return const [];
  }
}

final flac = Song.fromLocalRow({
  'id': '42',
  'uri': 'content://media/external/audio/media/42',
  'name': 'track.flac',
  'title': 'Lossless Song',
  'artist': 'Some Artist',
  'album': 'Some Album',
  'albumId': '5',
  'durationMs': 245600,
  'mime': 'audio/flac',
  'bitrate': 2400000,
  'sampleRate': 96000,
  'bitDepth': 24,
})!;

final mp3 = Song.fromLocalRow({
  'id': '7',
  'uri': 'content://media/external/audio/media/7',
  'name': 'Untitled File.mp3',
  'artist': '<unknown>',
  'mime': 'audio/mpeg',
  'bitrate': 320000,
})!;

void main() {
  group('AudioFormatInfo', () {
    test('labels lossless and hi-res files from what is known', () {
      const cd =
          AudioFormatInfo(codec: 'FLAC', sampleRate: 44100, bitDepth: 16);
      expect(cd.quality, AudioQuality.lossless);
      expect(cd.badge, 'Lossless');
      expect(cd.resolution, '16-bit / 44.1 kHz');
      const hiRes =
          AudioFormatInfo(codec: 'ALAC', sampleRate: 96000, bitDepth: 24);
      expect(hiRes.quality, AudioQuality.hiRes);
      expect(hiRes.badge, 'Hi-Res');
      // Unknown depth and rate: lossless, never a guessed Hi-Res.
      expect(
          const AudioFormatInfo(codec: 'FLAC').quality, AudioQuality.lossless);
      expect(const AudioFormatInfo(codec: 'FLAC').resolution, '');
      expect(const AudioFormatInfo(codec: 'MP3', sampleRate: 96000).badge, '');
    });

    test('reads the codec from the MIME type or the file name', () {
      expect(AudioFormatInfo.codecFor('audio/flac'), 'FLAC');
      expect(AudioFormatInfo.codecFor('audio/x-flac'), 'FLAC');
      expect(AudioFormatInfo.codecFor('', 'song.FLAC'), 'FLAC');
      expect(AudioFormatInfo.codecFor('audio/x-wav'), 'WAV');
      expect(AudioFormatInfo.codecFor('audio/mpeg'), 'MP3');
      expect(AudioFormatInfo.codecFor('audio/ogg', 'a.opus'), 'Opus');
      expect(AudioFormatInfo.codecFor('audio/ogg', 'a.ogg'), 'Vorbis');
      expect(AudioFormatInfo.codecFor('audio/opus'), 'Opus');
      expect(AudioFormatInfo.codecFor('audio/mp4', 'a.m4a'), 'AAC');
      expect(AudioFormatInfo.codecFor('application/octet-stream'), '');
    });
  });

  group('local songs', () {
    test('come from MediaStore rows without inventing data', () {
      expect(flac.id, 'local:42');
      expect(flac.isLocal, isTrue);
      expect(flac.isStream, isFalse);
      expect(flac.hasBundledArtwork, isFalse);
      expect(flac.duration, 246);
      expect(flac.albumId, 'local-album:5');
      expect(mp3.localAlbumId, isNull);
      expect(flac.format!.quality, AudioQuality.hiRes);
      // Missing title and placeholder artist.
      expect(mp3.title, 'Untitled File');
      expect(mp3.artist, 'Unknown artist');
      expect(mp3.album, 'Untitled File');
      expect(mp3.format!.codec, 'MP3');
      expect(mp3.format!.sampleRate, isNull);
      expect(Song.fromLocalRow({'id': '1'}), isNull);
      expect(Song.fromLocalRow({'id': '1', 'uri': 'content://x'}), isNull);
    });

    test('survive the snapshot; older songs load unchanged', () {
      final restored = Song.fromJson(flac.toJson());
      expect(restored.localUri, flac.localUri);
      expect(restored.format, flac.format);
      expect(restored.albumId, flac.albumId);
      expect(flac.withArtwork('file:///a.jpg').artworkUrl, 'file:///a.jpg');
      expect(flac.withArtwork('file:///a.jpg').localUri, flac.localUri);
      expect(restored.isLocal, isTrue);
      final stream = Song.fromJson({
        'id': 'yt:abc',
        'title': 'T',
        'artist': 'A',
        'videoId': 'abc',
      });
      expect(stream.isLocal, isFalse);
      expect(stream.format, isNull);
      expect(stream.toJson().containsKey('localUri'), isFalse);
      expect(Song.fromJson(songs.first.toJson()), same(songs.first));
    });

    test('play from their content URI, offline too, without the network',
        () async {
      final remote = NoRemote();
      final downloads = DownloadsViewModel(
          ChannelDownloadsGateway(const MethodChannelDownloads()));
      final resolver = LocalPlaybackResolver(remote, downloads, () => true);
      final sources = await resolver.resolve(flac);
      expect(sources.single.uri.toString(), flac.localUri);
      expect(sources.single.localFile, isTrue);
      expect(sources.single.sampleRate, 96000);
      final fresh = await resolver.resolveFresh(flac, sources);
      expect(fresh.single.uri.toString(), flac.localUri);
      expect(remote.calls, 0);
      expect(describeStream(sources.single),
          'FLAC · 24-bit / 96 kHz · Hi-Res · On this device');
      expect(describeStream(LocalPlaybackResolver.localSource(mp3)),
          'MP3 · 320 kbps · On this device');
      await downloads.close();
    });

    test('are playable in offline mode', () async {
      final s = MusicSession(persist: false);
      s.setOffline(true);
      expect(s.isPlayable(flac), isTrue);
      s.dispose();
    });
  });

  test('tags fill in ReplayGain and what MediaStore left out, read once',
      () async {
    final files = FakeLocalFiles(granted: true)
      ..fileTags =
          const AudioTags(codec: 'MP3', sampleRate: 48000, trackGainDb: -4);
    final vm = LocalLibraryViewModel(source: files);
    final resolver = LocalPlaybackResolver(
        NoRemote(),
        DownloadsViewModel(
            ChannelDownloadsGateway(const MethodChannelDownloads())),
        () => false,
        localTags: vm.tagsFor);
    final source = (await resolver.resolve(mp3)).single;
    expect(source.sampleRate, 48000);
    expect(source.bitrate, 320000);
    expect(source.loudnessDb, closeTo(0, 1e-9));
    await resolver.resolve(mp3);
    expect(files.tagReads, 1);
    await vm.close();
  });

  group('LocalLibraryViewModel', () {
    test('adds album covers after the list, once per album', () async {
      final files = FakeLocalFiles(granted: true)
        ..covers = {'5': 'file:///cache/local_art/5.jpg'};
      final found = <List<Song>>[];
      final vm = LocalLibraryViewModel(source: files, onTracks: found.add);
      await vm.refresh();
      expect(files.asked, {'5': flac.localUri});
      expect(vm.state.tracks.first.artworkUrl, 'file:///cache/local_art/5.jpg');
      expect(vm.state.tracks.last.artworkUrl, isNull);
      expect(found, hasLength(2));
      expect(found.last.first.artworkUrl, isNotNull);
      await vm.close();
    });

    test('never prompts on refresh and scans only with access', () async {
      final files = FakeLocalFiles();
      final found = <Song>[];
      final vm = LocalLibraryViewModel(source: files, onTracks: found.addAll);
      await vm.refresh();
      expect(vm.state.access, LocalLibraryAccess.denied);
      expect(files.prompts, 0);
      expect(files.scans, 0);
      await vm.requestAccess();
      expect(files.prompts, 1);
      expect(vm.state.access, LocalLibraryAccess.granted);
      expect(vm.state.tracks, [flac, mp3]);
      expect(vm.state.losslessCount, 1);
      expect(found, [flac, mp3]);
      await vm.close();
    });

    test('a refused prompt leaves the library empty', () async {
      final files = FakeLocalFiles(allow: false);
      final vm = LocalLibraryViewModel(source: files);
      await vm.requestAccess();
      expect(vm.state.access, LocalLibraryAccess.denied);
      expect(files.scans, 0);
      await vm.close();
    });

    test('a failed scan reports an error and keeps going', () async {
      final files = FakeLocalFiles(granted: true, fail: true);
      final vm = LocalLibraryViewModel(source: files);
      await vm.refresh();
      expect(vm.state.scanning, isFalse);
      expect(vm.state.error, isNotEmpty);
      files.fail = false;
      await vm.refresh();
      expect(vm.state.error, isEmpty);
      expect(vm.state.tracks, hasLength(2));
      await vm.close();
    });
  });

  test('Library lists the albums and artists in the files, in track order',
      () async {
    final second = Song.fromLocalRow({
      'id': '43',
      'uri': 'content://media/external/audio/media/43',
      'title': 'Opening',
      'artist': 'Some Artist',
      'album': 'Some Album',
      'albumId': '5',
      'track': 1,
      'mime': 'audio/flac',
    })!;
    final files = FakeLocalFiles(granted: true)..extra = [second];
    final s = MusicSession(persist: false, localFiles: files);
    await s.localLibrary.refresh();
    final feed = s.libraryFeed;
    final album = feed.collections
        .where((item) => item.id == 'album:local-album:5')
        .single;
    expect(album.kind, 'Album');
    expect(album.title, 'Some Album');
    expect(album.hint, 'Some Artist');
    expect(album.providerId, isNull);
    expect(
        album.tracks.map((song) => song.title), ['Opening', 'Lossless Song']);
    final artist = feed.collections
        .where((item) => item.id == 'artist:some artist')
        .single;
    expect(artist.tracks, hasLength(2));
    // A placeholder artist gets no page.
    expect(feed.collections.where((item) => item.title == 'Unknown artist'),
        isEmpty);
    s.dispose();
  });

  test('Search finds files on this device and keeps their albums', () async {
    final files = FakeLocalFiles(granted: true);
    final s = MusicSession(persist: false, localFiles: files);
    await s.localLibrary.refresh();
    final mine = s.libraryMatches('lossless song');
    expect(mine.songs, [flac]);
    final album = s.libraryMatches('some album');
    expect(album.collections.map((item) => item.id),
        contains('album:local-album:5'));
    final hits = [
      SearchHit(kind: 'album', id: 'MPRE1', title: 'Some Album', subtitle: '')
    ];
    expect(withoutProviderHits(album, hits).collections.map((item) => item.id),
        contains('album:local-album:5'));
    expect(flac.localLabel, 'Hi-Res');
    expect(mp3.localLabel, 'MP3');
    s.dispose();
  });

  testWidgets('On this device asks for access, then lists the files',
      (tester) async {
    final files = FakeLocalFiles();
    final s = MusicSession(persist: false, localFiles: files);
    await tester.pumpWidget(MaterialApp(
        theme: ariaTheme(Brightness.dark), home: LocalFilesPage(s: s)));
    await tester.pumpAndSettle();
    expect(find.text('Allow access'), findsOneWidget);
    expect(files.prompts, 0);
    await tester.tap(find.text('Allow access'));
    await tester.pumpAndSettle();
    expect(files.prompts, 1);
    expect(find.text('2 songs · 1 lossless'), findsOneWidget);
    expect(find.text('Lossless Song'), findsOneWidget);
    expect(s.catalog.lookup(flac.id), flac);
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });
}
