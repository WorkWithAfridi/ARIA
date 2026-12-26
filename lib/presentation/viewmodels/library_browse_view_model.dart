import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart';

import '../../domain/domain.dart';

enum LibraryFilter { all, playlists, albums, artists }

enum LibrarySort { libraryOrder, recentlyAdded, recentlyPlayed, mostPlayed, title }

extension LibrarySortLabel on LibrarySort {
  String get label => switch (this) {
        LibrarySort.libraryOrder => 'Library order',
        LibrarySort.recentlyAdded => 'Recently added',
        LibrarySort.recentlyPlayed => 'Recently played',
        LibrarySort.mostPlayed => 'Most played',
        LibrarySort.title => 'A–Z',
      };
}

/// Listening and date data the browse view model needs to order collections.
/// Plain data so ordering stays pure and testable.
class LibrarySignals {
  const LibrarySignals(
      {this.playCounts = const {},
      this.recentlyPlayed = const [],
      this.addedAt = const {}});
  final Map<String, int> playCounts;

  /// Song ids, newest play first.
  final List<String> recentlyPlayed;

  /// Collection id → epoch milliseconds it was created or saved.
  final Map<String, int> addedAt;
}

@immutable
class LibraryBrowseState {
  const LibraryBrowseState(
      {this.filter = LibraryFilter.all,
      this.query = '',
      this.sort = LibrarySort.libraryOrder,
      this.listLayout = false,
      this.pinned = const []});
  final LibraryFilter filter;
  final String query;
  final LibrarySort sort;

  /// Rows instead of the cover grid.
  final bool listLayout;

  /// Collection ids pinned to the desktop rail, in order.
  final List<String> pinned;
  bool get sortByTitle => sort == LibrarySort.title;
  LibraryBrowseState copyWith(
          {LibraryFilter? filter,
          String? query,
          LibrarySort? sort,
          bool? listLayout,
          List<String>? pinned}) =>
      LibraryBrowseState(
          filter: filter ?? this.filter,
          query: query ?? this.query,
          sort: sort ?? this.sort,
          listLayout: listLayout ?? this.listLayout,
          pinned: pinned ?? this.pinned);
}

class LibraryBrowseViewModel extends Cubit<LibraryBrowseState> {
  LibraryBrowseViewModel() : super(const LibraryBrowseState());
  void filter(LibraryFilter value) => emit(state.copyWith(filter: value));
  void query(String value) => emit(state.copyWith(query: value));
  void sort(LibrarySort value) => emit(state.copyWith(sort: value));
  void toggleSort() => emit(state.copyWith(
      sort: state.sort == LibrarySort.title
          ? LibrarySort.libraryOrder
          : LibrarySort.title));
  void setListLayout(bool value) => emit(state.copyWith(listLayout: value));

  /// Most collections the desktop rail shows.
  static const maxPinned = 5;

  bool isPinned(String id) => state.pinned.contains(id);

  /// Pins [id] to the end of the rail (dropping the oldest past
  /// [maxPinned]), or unpins it.
  void togglePin(String id) {
    final next = [...state.pinned];
    if (!next.remove(id)) {
      next.add(id);
      while (next.length > maxPinned) {
        next.removeAt(0);
      }
    }
    emit(state.copyWith(pinned: List.unmodifiable(next)));
  }

  Map<String, Object> toJson() => {
        'filter': state.filter.index,
        'sort': state.sort.index,
        'list': state.listLayout,
        if (state.pinned.isNotEmpty) 'pinned': state.pinned,
      };

  /// Restores filter, sort and layout; the search text is never saved.
  void restore(Map<String, dynamic> data) {
    final saved = data['libraryView'];
    if (saved is! Map) return;
    LibraryFilter? filter;
    LibrarySort? sort;
    final f = saved['filter'], o = saved['sort'];
    if (f is int && f >= 0 && f < LibraryFilter.values.length) {
      filter = LibraryFilter.values[f];
    }
    if (o is int && o >= 0 && o < LibrarySort.values.length) {
      sort = LibrarySort.values[o];
    }
    emit(LibraryBrowseState(
        filter: filter ?? LibraryFilter.all,
        sort: sort ?? LibrarySort.libraryOrder,
        listLayout: saved['list'] == true,
        pinned: [
          for (final id in saved['pinned'] as List? ?? const [])
            if (id is String) id
        ]));
  }

  List<CollectionPreview> visible(Iterable<CollectionPreview> items,
      {LibrarySignals signals = const LibrarySignals()}) {
    final query = state.query.trim().toLowerCase();
    final kind = switch (state.filter) {
      LibraryFilter.all => null,
      LibraryFilter.playlists => 'Playlist',
      LibraryFilter.albums => 'Album',
      LibraryFilter.artists => 'Artist',
    };
    final result = items
        .where((item) =>
            (kind == null || item.kind == kind) &&
            (query.isEmpty ||
                '${item.title} ${item.hint}'.toLowerCase().contains(query)))
        .toList();
    return sortCollections(result, state.sort, signals);
  }

  /// Stable ordering: ties keep the incoming order.
  static List<CollectionPreview> sortCollections(
      List<CollectionPreview> items, LibrarySort sort, LibrarySignals signals) {
    if (sort == LibrarySort.libraryOrder) return items;
    final order = {for (var i = 0; i < items.length; i++) items[i]: i};
    final recentRank = {
      for (var i = 0; i < signals.recentlyPlayed.length; i++)
        signals.recentlyPlayed[i]: i
    };
    int plays(CollectionPreview item) => item.tracks
        .fold(0, (sum, song) => sum + (signals.playCounts[song.id] ?? 0));
    int recent(CollectionPreview item) {
      var best = 1 << 30;
      for (final song in item.tracks) {
        final rank = recentRank[song.id];
        if (rank != null && rank < best) best = rank;
      }
      return best;
    }

    int cmp(CollectionPreview a, CollectionPreview b) => switch (sort) {
          LibrarySort.title =>
            a.title.toLowerCase().compareTo(b.title.toLowerCase()),
          LibrarySort.mostPlayed => plays(b).compareTo(plays(a)),
          LibrarySort.recentlyPlayed => recent(a).compareTo(recent(b)),
          LibrarySort.recentlyAdded =>
            (signals.addedAt[b.id] ?? 0).compareTo(signals.addedAt[a.id] ?? 0),
          LibrarySort.libraryOrder => 0,
        };
    items.sort((a, b) {
      final byKey = cmp(a, b);
      return byKey != 0 ? byKey : order[a]!.compareTo(order[b]!);
    });
    return items;
  }
}
