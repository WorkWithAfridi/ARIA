import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stillwave/main.dart';

Song track(int i) => Song('yt:$i', 'Song $i', 'Artist ${i % 7}', 'Album $i',
    Colors.black, Icons.music_note, 200,
    videoId: '$i');
List<Song> batch(int start, int count) =>
    List.generate(count, (i) => track(start + i));

class PagingRepository
    implements
        MusicRepository,
        TypedMusicSearchRepository,
        PaginatedRecommendationsRepository {
  final requested = <String?>[];
  bool fail = false;
  Completer<RecommendationPage>? pending;
  @override
  bool get isOnline => true;
  @override
  List<Song> get tracks => [];
  @override
  Future<List<Song>> search(String query) async => batch(0, 10);
  @override
  Future<SearchSuggestionData> searchSuggestions(String query) async =>
      const SearchSuggestionData();
  @override
  Future<SearchItemsPage> searchItems(String query, String category) async =>
      page(0, '10');
  SearchItemsPage page(int start, String? next) => SearchItemsPage(
      items: batch(start, 10)
          .map(
              (s) => SearchHit(kind: 'song', id: s.id, title: s.title, song: s))
          .toList(),
      nextPageToken: next);
  @override
  Future<SearchItemsPage> searchMore(String token) async {
    if (fail) throw StateError('offline');
    final start = int.parse(token);
    return page(start, start >= 50 ? null : '${start + 10}');
  }

  @override
  Future<RecommendationPage> recommendations(Song seed,
      {String? pageToken}) async {
    requested.add(pageToken);
    if (pending != null) return pending!.future;
    if (fail) throw StateError('offline');
    final start = pageToken == null ? 0 : int.parse(pageToken);
    return RecommendationPage(batch(start, 20),
        nextPageToken: start >= 60 ? null : '${start + 20}');
  }

  @override
  void close() {}
}

void main() {
  test(
      'generated playlists fill 30 unique songs then paginate without replacing the snapshot',
      () async {
    final repo = PagingRepository();
    final registered = <Song>[];
    final vm = GeneratedPlaylistViewModel(repo, batch(0, 6),
        register: registered.addAll);
    await vm.loadMore(fillInitial: true);
    expect(vm.state.tracks, hasLength(30));
    expect(repo.requested, [null, '20']);
    expect(vm.state.tracks.map((s) => s.id).toSet(), hasLength(30));
    final first = vm.state.tracks.first;
    await vm.loadMore();
    expect(vm.state.tracks, hasLength(60));
    expect(vm.state.tracks.first, first);
    expect(registered, isNotEmpty);
    repo.fail = true;
    await vm.loadMore();
    expect(vm.state.tracks, hasLength(60));
    expect(vm.state.error, isNotEmpty);
    repo.fail = false;
    await vm.loadMore();
    expect(vm.state.error, isEmpty);
    expect(vm.state.tracks.length, greaterThan(60));
    await vm.close();
  });

  test('closing a generated playlist ignores an in-flight page', () async {
    final repo = PagingRepository()..pending = Completer<RecommendationPage>();
    final registered = <Song>[];
    final vm = GeneratedPlaylistViewModel(repo, batch(0, 6),
        register: registered.addAll);
    final request = vm.loadMore(fillInitial: true);
    await vm.close();
    repo.pending!.complete(RecommendationPage(batch(10, 30)));
    await request;
    expect(registered, isEmpty);
  });

  test(
      'search fills short first pages and retries pagination without losing results',
      () async {
    final repo = PagingRepository();
    final vm = SearchViewModel(repository: repo);
    await vm.submit('music');
    expect(vm.state.results, hasLength(30));
    expect(vm.state.nextPageToken, '30');
    repo.fail = true;
    await vm.loadMore();
    expect(vm.state.results, hasLength(30));
    expect(vm.state.nextPageToken, '30');
    expect(vm.state.error, isNotEmpty);
    repo.fail = false;
    await vm.loadMore();
    expect(vm.state.results, hasLength(40));
    expect(vm.state.error, isEmpty);
    vm.query('new search');
    expect(vm.state.loadingMore, false);
    expect(vm.state.nextPageToken, isNull);
    await vm.close();
  });
}
