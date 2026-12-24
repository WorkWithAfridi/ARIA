import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stillwave/main.dart';

Song _yt(String id, String title, String artist,
        {int seconds = 200, bool explicit = false}) =>
    Song('yt:$id', title, artist, 'Album', Colors.black, Icons.music_note,
        seconds,
        videoId: id, explicit: explicit);

String _embed(List<Map<String, Object?>> rows,
        {String name = 'Road trip', String type = 'playlist'}) =>
    '<html><script id="__NEXT_DATA__" type="application/json">'
    '${jsonEncode({
          'props': {
            'pageProps': {
              'state': {
                'data': {
                  'entity': {'type': type, 'name': name, 'trackList': rows}
                }
              }
            }
          }
        })}</script></html>';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('matcher', () {
    TrackMatch best(SourceTrack source, List<Song> songs) =>
        TrackMatcher.best(source, songs);

    test('picks the studio recording over live, cover and sped-up uploads', () {
      const source =
          SourceTrack('Mr. Brightside', ['The Killers'], durationMs: 222000);
      final match = best(source, [
        _yt('live', 'Mr. Brightside (Live)', 'The Killers', seconds: 240),
        _yt('cover', 'Mr. Brightside (Cover)', 'Some Band', seconds: 220),
        _yt('fast', 'Mr. Brightside (Sped Up)', 'The Killers', seconds: 180),
        _yt('real', 'Mr. Brightside', 'The Killers', seconds: 223),
      ]);
      expect(match.song?.videoId, 'real');
      expect(match.confidence, MatchConfidence.sure);
    });

    test('ignores remaster tags, features and upload decorations', () {
      expect(
          best(
              const SourceTrack(
                  'Bohemian Rhapsody - Remastered 2011', ['Queen'],
                  durationMs: 354000),
              [
                _yt('a', 'Bohemian Rhapsody (Official Video Remastered)',
                    'Queen',
                    seconds: 359),
              ]).confidence,
          MatchConfidence.sure);
      expect(
          best(
              const SourceTrack('Stay (with Justin Bieber)',
                  ['The Kid LAROI', 'Justin Bieber'],
                  durationMs: 141000),
              [
                _yt('b', 'STAY', 'The Kid LAROI & Justin Bieber', seconds: 142),
              ]).confidence,
          MatchConfidence.sure);
      expect(
          best(
              const SourceTrack('Señorita', ['Shawn Mendes', 'Camila Cabello'],
                  durationMs: 191000),
              [
                _yt('c', 'Senorita', 'Shawn Mendes, Camila Cabello',
                    seconds: 191),
              ]).confidence,
          MatchConfidence.sure);
    });

    test('finds the artist inside a video title', () {
      final match = best(
          const SourceTrack('Digital Love', ['Daft Punk'], durationMs: 301000),
          [
            _yt('d', 'Daft Punk - Digital Love', 'Daft Punk Official',
                seconds: 300)
          ]);
      expect(match.confidence, MatchConfidence.sure);
    });

    test('a different song by the same artist is not a match', () {
      final match = best(
          const SourceTrack('Reckoner', ['Radiohead'], durationMs: 290000),
          [_yt('e', 'Creep', 'Radiohead', seconds: 238)]);
      expect(match.confidence, MatchConfidence.none);
    });

    test('the same title by another artist is at most uncertain', () {
      final match = best(
          const SourceTrack('Hello', ['Adele'], durationMs: 295000),
          [_yt('f', 'Hello', 'Lionel Richie', seconds: 250)]);
      expect(match.confidence, isNot(MatchConfidence.sure));
    });

    test('songs without a video id are never chosen', () {
      final match = best(const SourceTrack('Song', ['Artist']), [
        const Song('local', 'Song', 'Artist', 'Album', Colors.black,
            Icons.music_note, 200)
      ]);
      expect(match.song, isNull);
    });

    test('artist lists keep "&" inside band names', () {
      expect(TrackMatcher.splitArtists('Derek & The Dominos'),
          ['Derek & The Dominos']);
      expect(TrackMatcher.splitArtists('Gwen Stefani,\u00a0Akon'),
          ['Gwen Stefani', 'Akon']);
      expect(TrackMatcher.splitArtists('Drake feat. Rihanna'),
          ['Drake', 'Rihanna']);
    });
  });

  group('pasted lists', () {
    test('reads an Exportify CSV with quoted artist lists', () {
      const csv =
          '"Track URI","Track Name","Artist Name(s)","Album Name","Track Duration (ms)","Explicit"\n'
          '"spotify:track:1","Under Pressure","Queen,David Bowie","Hot Space","248440","false"\n'
          '"spotify:track:2","Say ""Hi""","Someone","Album","1000","true"\n';
      final list = parsePastedTrackList(csv);
      expect(list.tracks, hasLength(2));
      expect(list.tracks.first.title, 'Under Pressure');
      expect(list.tracks.first.artists, ['Queen', 'David Bowie']);
      expect(list.tracks.first.durationMs, 248440);
      expect(list.tracks.last.title, 'Say "Hi"');
      expect(list.tracks.last.explicit, isTrue);
    });

    test('reads "Artist – Title" and "Title by Artist" lines', () {
      final list = parsePastedTrackList('''
1. Daft Punk – Digital Love
Radiohead - Reckoner

# a comment
Hey Jude by The Beatles
Just a title
''');
      expect([
        for (final t in list.tracks) '${t.title} | ${t.artists.join(', ')}'
      ], [
        'Digital Love | Daft Punk',
        'Reckoner | Radiohead',
        'Hey Jude | The Beatles',
        'Just a title | ',
      ]);
      expect(list.tracks.first.loose, isTrue);
    });

    test('a swapped "Title – Artist" line still matches', () {
      final line =
          parsePastedTrackList('Digital Love - Daft Punk').tracks.single;
      final match = TrackMatcher.best(
          line, [_yt('d', 'Digital Love', 'Daft Punk', seconds: 301)]);
      expect(match.confidence, MatchConfidence.sure);
    });
  });

  group('Spotify embed', () {
    test('reads titles, artists, durations and the 100-song cap', () {
      final list = parseSpotifyEmbed(_embed([
        {
          'title': 'Stop The Wedding!',
          'subtitle': 'Ashe',
          'duration': 198840,
          'isExplicit': false,
          'entityType': 'track',
        },
        {
          'title': 'Hey Ya!',
          'subtitle': 'Outkast,\u00a0André 3000',
          'duration': 235000,
          'isExplicit': true,
        },
        {'title': 'An episode', 'entityType': 'episode'},
        {'subtitle': 'No title'},
      ]))!;
      expect(list.title, 'Road trip');
      expect(list.capped, isFalse);
      expect(list.tracks.map((t) => t.title), ['Stop The Wedding!', 'Hey Ya!']);
      expect(list.tracks.last.artists, ['Outkast', 'André 3000']);
      expect(list.tracks.last.explicit, isTrue);
      expect(list.tracks.first.durationMs, 198840);

      final full = parseSpotifyEmbed(_embed([
        for (var i = 0; i < 100; i++) {'title': 'Song $i', 'subtitle': 'A'}
      ]))!;
      expect(full.capped, isTrue);
      final album = parseSpotifyEmbed(_embed([
        for (var i = 0; i < 100; i++) {'title': 'Song $i', 'subtitle': 'A'}
      ], type: 'album'))!;
      expect(album.capped, isFalse);
    });

    test('a page without a track list is not guessed', () {
      expect(parseSpotifyEmbed('<html>nothing</html>'), isNull);
      expect(
          parseSpotifyEmbed(
              '<script id="__NEXT_DATA__" type="application/json">'
              '{"props":{}}</script>'),
          isNull);
    });
  });

  group('import flow', () {
    final catalog = [
      _yt('dl', 'Digital Love', 'Daft Punk', seconds: 301),
      _yt('rk', 'Reckoner', 'Radiohead', seconds: 290),
      _yt('he', 'Hello', 'Lionel Richie', seconds: 250),
    ];
    // Like a real search: anything whose title is in the query.
    Future<List<Song>> search(String query) async => [
          for (final song in catalog)
            if (query.toLowerCase().contains(song.title.toLowerCase())) song
        ];

    PlaylistImportViewModel model(
            List<(String, List<Song>, PlaylistSource)> created,
            {Future<SourceTrackList> Function(PlaylistImportLink)? spotify}) =>
        PlaylistImportViewModel(
            load: (kind, id, {pageToken}) async => null,
            search: search,
            fetchSpotify: spotify,
            create: (title, songs, source) {
              created.add((title, songs, source));
              return title.isEmpty ? 'Imported playlist' : title;
            });

    test('all sure matches create the playlist straight away', () async {
      final created = <(String, List<Song>, PlaylistSource)>[];
      final import = model(created,
          spotify: (_) async => const SourceTrackList('Night', [
                SourceTrack('Digital Love', ['Daft Punk'], durationMs: 301000),
                SourceTrack('Reckoner', ['Radiohead'], durationMs: 290000),
              ]));
      await import
          .start('https://open.spotify.com/playlist/37i9dQZF1DXcBWIGoYBM5M');
      expect(import.state.status, PlaylistImportStatus.done);
      expect(created.single.$1, 'Night');
      expect(created.single.$2.map((s) => s.videoId), ['dl', 'rk']);
      expect(created.single.$3.kind, 'spotifyPlaylist');
      expect(created.single.$3.total, 2);
      await import.close();
    });

    test('uncertain and missing songs wait for review', () async {
      final created = <(String, List<Song>, PlaylistSource)>[];
      final import = model(created,
          spotify: (_) async => const SourceTrackList(
              'Mixed',
              [
                SourceTrack('Digital Love', ['Daft Punk'], durationMs: 301000),
                SourceTrack('Hello', ['Adele'], durationMs: 295000),
                SourceTrack('Nowhere', ['Nobody']),
              ],
              capped: true));
      await import.start('spotify:playlist:37i9dQZF1DXcBWIGoYBM5M');
      final state = import.state;
      expect(state.status, PlaylistImportStatus.review);
      expect(state.capped, isTrue);
      expect(state.sureCount, 1);
      expect(state.missing.single.source.title, 'Nowhere');
      expect(created, isEmpty);
      final uncertain = state.unsure;
      if (uncertain.isNotEmpty) {
        // Reject the uncertain match: only the sure one is kept.
        import.confirm(rejected: {state.matches.indexOf(uncertain.single)});
      } else {
        import.confirm();
      }
      expect(import.state.status, PlaylistImportStatus.done);
      expect(created.single.$2.map((s) => s.videoId), ['dl']);
      expect(import.state.total, 3);
      await import.close();
    });

    test('a pasted list is matched the same way', () async {
      final created = <(String, List<Song>, PlaylistSource)>[];
      final import = model(created);
      await import
          .startPasted('Daft Punk – Digital Love\nRadiohead – Reckoner');
      expect(import.state.status, PlaylistImportStatus.done);
      expect(created.single.$1, '');
      expect(created.single.$3.kind, 'pasted');
      await import.close();
    });

    test('an empty paste and an unreachable Spotify fail clearly', () async {
      final import = model([], spotify: (_) async => throw StateError('404'));
      await import.startPasted('   \n  ');
      expect(import.state.status, PlaylistImportStatus.failed);
      await import
          .start('https://open.spotify.com/album/4aawyAB9vmqN3uQ7FjRGTy');
      expect(import.state.error, contains('Spotify album'));
      await import.close();
    });

    test('nothing found creates nothing', () async {
      final created = <(String, List<Song>, PlaylistSource)>[];
      final import = model(created);
      await import.startPasted('Nobody – Nowhere');
      expect(import.state.status, PlaylistImportStatus.review);
      import.confirm();
      expect(import.state.status, PlaylistImportStatus.failed);
      expect(created, isEmpty);
      await import.close();
    });
  });
}
