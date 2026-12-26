part of '../../app/app.dart';

abstract class MusicRepository {
  List<Song> get tracks;
  bool get isOnline;
  Future<List<Song>> search(String query);
  void close();
}

abstract interface class CategorizedMusicSearchRepository {
  Future<List<Song>> searchCategory(String query, String category);
}

abstract interface class TypedMusicSearchRepository {
  Future<SearchItemsPage> searchItems(String query, String category);
  Future<SearchItemsPage> searchMore(String pageToken);
  Future<SearchSuggestionData> searchSuggestions(String query);
}

class ProviderCollectionPage {
  ProviderCollectionPage({
    required this.title,
    required Iterable<Song> tracks,
    this.description = '',
    this.subtitle = '',
    this.artist,
    this.artistId,
    this.artworkUrl,
    this.nextPageToken,
    Iterable<ProviderArtistSection> sections = const [],
  })  : tracks = List.unmodifiable(tracks),
        sections = List.unmodifiable(sections);

  final String title, description, subtitle;
  final String? artworkUrl, nextPageToken, artist, artistId;
  final List<Song> tracks;
  final List<ProviderArtistSection> sections;
}

class ProviderArtistSection {
  ProviderArtistSection(this.title, Iterable<SearchHit> items)
      : items = List.unmodifiable(items);
  final String title;
  final List<SearchHit> items;
}

abstract interface class ProviderCollectionRepository {
  Future<ProviderCollectionPage?> loadProviderCollection(
    String kind,
    String id, {
    String? pageToken,
  });
}

class DiscoverySection {
  DiscoverySection(this.id, this.title, Iterable<Song> tracks,
      {Iterable<SearchHit> artists = const [],
      Iterable<SearchHit> collections = const []})
      : tracks = List.unmodifiable(tracks),
        artists = List.unmodifiable(artists),
        collections = List.unmodifiable(collections);
  final String id, title;
  final List<Song> tracks;
  final List<SearchHit> artists;

  /// Albums and playlists the provider recommends in this section.
  final List<SearchHit> collections;
}

/// A mood or activity filter offered by the provider's Home page.
@immutable
class HomeChip {
  const HomeChip(this.title, this.params);
  final String title, params;
  @override
  bool operator ==(Object other) =>
      other is HomeChip && other.params == params && other.title == title;
  @override
  int get hashCode => Object.hash(title, params);
}

/// A mood or genre tile from the provider's Explore page.
@immutable
class MoodTile {
  const MoodTile(this.title, this.browseId, {this.params, this.color});
  final String title, browseId;
  final String? params;

  /// ARGB colour hint from the provider, when present.
  final int? color;
}

/// A titled group of mood and genre tiles ("Moods & moments", "Genres").
@immutable
class MoodGroup {
  const MoodGroup(this.title, this.tiles);
  final String title;
  final List<MoodTile> tiles;
}

abstract interface class MoodsRepository {
  Future<List<MoodGroup>> moodGroups();
  Future<List<DiscoverySection>> moodSections(MoodTile tile);
}

/// The provider's "Top artists" chart for each market, plus the countries
/// the chart offers. `ZZ` is Global.
class ChartArtists {
  ChartArtists(
      {Map<String, List<SearchHit>> markets = const {},
      Map<String, String> countries = const {}})
      : markets = Map.unmodifiable(markets.map((code, hits) =>
            MapEntry(code, List<SearchHit>.unmodifiable(hits)))),
        countries = Map.unmodifiable(countries);

  /// Artists by market code, in chart order.
  final Map<String, List<SearchHit>> markets;

  /// Country names by code, as the chart lists them.
  final Map<String, String> countries;

  bool get isEmpty => markets.values.every((hits) => hits.isEmpty);
}

abstract interface class ChartArtistsRepository {
  /// Top artists for each of [countries] (ISO codes; `ZZ` is Global). A
  /// market that fails is missing from the result.
  Future<ChartArtists> chartArtists(List<String> countries);
}

abstract interface class HomeDiscoveryRepository {
  Future<List<DiscoverySection>> homeSections(
      {String query = '', bool personalized = false});
}

abstract interface class RelatedTracksRepository {
  Future<List<Song>> relatedTracks(Song seed);
}

/// A song's provider Related page: radio songs plus similar songs, artists
/// and playlists (each as a section).
class RelatedPage {
  RelatedPage(Iterable<Song> tracks, {Iterable<DiscoverySection> sections = const []})
      : tracks = List.unmodifiable(tracks),
        sections = List.unmodifiable(sections);
  final List<Song> tracks;
  final List<DiscoverySection> sections;
}

abstract interface class RelatedPageRepository {
  Future<RelatedPage> relatedPage(Song seed);
}

/// Provider mood/activity chips on Home. [homeChips] reflects the most
/// recent Home load; [homeChipSections] loads one chip's shelves.
abstract interface class HomeChipsRepository {
  List<HomeChip> get homeChips;
  Future<List<DiscoverySection>> homeChipSections(HomeChip chip);
}

class RecommendationPage {
  RecommendationPage(Iterable<Song> tracks, {this.nextPageToken})
      : tracks = List.unmodifiable(tracks);
  final List<Song> tracks;
  final String? nextPageToken;
}

abstract interface class PaginatedRecommendationsRepository {
  Future<RecommendationPage> recommendations(Song seed, {String? pageToken});
}
