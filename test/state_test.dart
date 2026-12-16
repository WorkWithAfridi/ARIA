import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stillwave/main.dart';

void main() {
  test(
      'queue preserves ordering and selecting a collection changes playback context',
      () {
    final s = MusicSession(persist: false);
    s.playCollection([songs[0], songs[1], songs[2]]);
    s.addToQueue(songs[4], next: true);
    s.next();
    expect(s.current, songs[4]);
    s.next();
    expect(s.current, songs[1]);
    s.reorderQueue(3, 2);
    expect(s.queue[2], songs[2]);
    s.removeFromQueue(s.queue.indexOf(s.current));
    expect(s.current, songs[2]);
    s.dispose();
  });
  test('playlist rename keeps identity and editing cannot duplicate a track',
      () {
    final s = MusicSession(persist: false);
    expect(s.createPlaylist('Night drive'), isNull);
    final id = s.playlistIds['Night drive'];
    s.addPlaylistTrack('Night drive', songs[1]);
    s.addPlaylistTrack('Night drive', songs[1]);
    expect(s.playlistTracks['Night drive'], ['after']);
    expect(s.renamePlaylist('Night drive', 'Evening rotation'), isNotNull);
    expect(s.renamePlaylist('Night drive', 'Midnight'), isNull);
    expect(s.playlistIds['Midnight'], id);
    expect(s.playlistTracks.containsKey('Night drive'), false);
    s.removePlaylistTrack('Midnight', songs[1]);
    expect(s.tracksForPlaylist('Midnight'), isEmpty);
    s.deletePlaylist('Midnight');
    expect(s.playlists.contains('Midnight'), false);
    s.dispose();
  });
  test('offline catalog and playback reject unavailable tracks', () {
    final s = MusicSession(persist: false);
    s.setOffline(true);
    s.downloads.restore({
      'downloads': ['after']
    });
    expect(s.availableTracks, [songs[1]]);
    s.play(songs.first);
    expect(s.playbackError, true);
    expect(s.playing, false);
    s.play(songs[1]);
    expect(s.playbackError, false);
    expect(s.playing, true);
    s.dispose();
  });
  test('search history is trimmed, unique, and separate from recent playback',
      () {
    final s = MusicSession(persist: false);
    s.rememberSearch(' Nora Vale ');
    s.rememberSearch('nora vale');
    expect(s.recent, ['nora vale']);
    s.play(songs[2]);
    expect(s.recent, ['nora vale']);
    expect(s.recentlyPlayed.first, 'lunar');
    s.dispose();
  });
  test('custom equalizer survives switching away from it', () {
    final s = MusicSession(persist: false);
    s.adjustBand(0, 7);
    s.saveCustom();
    s.selectPreset('Jazz');
    expect(s.bands.first, 3);
    s.selectPreset('Custom');
    expect(s.bands.first, 7);
    s.dispose();
  });
  testWidgets('cancelled downloads never complete and timers end on disposal',
      (tester) async {
    final s = MusicSession(persist: false);
    s.download(songs.first);
    await tester.pump(const Duration(milliseconds: 600));
    expect(s.downloading['glass'], greaterThan(0));
    s.download(songs.first);
    await tester.pump(const Duration(seconds: 3));
    expect(s.downloaded, isEmpty);
    s.download(songs[1]);
    s.dispose();
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
  });
  test('damaged preferences do not prevent startup', () async {
    SharedPreferences.setMockInitialValues({'stillwave': 'invalid json'});
    final s = MusicSession(persist: false);
    await s.restore();
    expect(s.current, songs.first);
    s.dispose();
  });
  test('all catalog relationships have unique consistent IDs', () {
    const repo = MockMusicRepository();
    expect(repo.tracks.map((x) => x.id).toSet().length, repo.tracks.length);
    for (final a in albums) {
      expect(a.trackIds, isNotEmpty);
      expect(a.tracks.every((x) => x.albumId == a.id), true);
    }
    for (final a in artists) {
      expect(a.tracks.every((x) => x.artistId == a.id), true);
    }
  });

  testWidgets('playback stops at queue end unless repeat is enabled',
      (tester) async {
    final s = MusicSession(persist: false);
    s.playCollection([songs.first]);
    s.seek(s.current.duration - 1);
    await tester.pump(const Duration(seconds: 1));
    expect(s.playing, false);
    expect(s.position, s.current.duration);
    s.setRepeat(true);
    s.play(songs.first);
    s.seek(s.current.duration - 1);
    await tester.pump(const Duration(seconds: 1));
    expect(s.playing, true);
    expect(s.position, 0);
    s.dispose();
  });
}
