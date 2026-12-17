import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stillwave/main.dart';

const track = Song(
    'yt:test', 'Title', 'Artist', 'Album', Colors.black, Icons.music_note, 180,
    videoId: 'test');
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test(
      'successful timed lyrics survive a new repository without a network request',
      () async {
    final repo = LyricsRepository(client: MockClient((request) async {
      expect(request.url.queryParameters['artist_name'], 'Artist');
      return http.Response(
          jsonEncode({'syncedLyrics': '[00:01.25]Complete lyric line'}), 200);
    }));
    await repo.forSong(track);
    var calls = 0;
    final restarted = LyricsRepository(client: MockClient((_) async {
      calls++;
      throw Exception('offline');
    }));
    final lyrics = await restarted.forSong(Song.fromJson(track.toJson()));
    expect(calls, 0);
    expect(lyrics!.lines.single.text, 'Complete lyric line');
    expect(lyrics.lines.single.at.inMilliseconds, 1250);
  });
  test('transient failures do not poison subsequent attempts', () async {
    var calls = 0;
    final repo = LyricsRepository(client: MockClient((_) async {
      calls++;
      if (calls == 1) throw Exception('network unavailable');
      return http.Response(
          jsonEncode({'plainLyrics': 'Recovered lyrics'}), 200);
    }));
    expect(await repo.forSong(track), isNull);
    expect((await repo.forSong(track))!.lines.single.text, 'Recovered lyrics');
    expect(calls, 2);
  });
  test('same track with corrected artist uses a new lookup', () async {
    final artists = <String>[];
    final repo = LyricsRepository(client: MockClient((request) async {
      artists.add(request.url.queryParameters['artist_name']!);
      return http.Response(jsonEncode({'plainLyrics': 'Lyrics'}), 200);
    }));
    await repo.forSong(track);
    await repo.forSong(
        Song.fromJson({...track.toJson(), 'artist': 'Correct Artist'}));
    expect(artists, ['Artist', 'Correct Artist']);
  });
}
