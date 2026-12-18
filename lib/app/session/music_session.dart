part of '../app.dart';

/// Coordinates feature Cubits and storage; it does not own mutable UI state.
class MusicSession {
  MusicSession(
      {this.persist = true,
      this.repository = const MockMusicRepository(),
      AudioEngine? audioEngine}) {
    catalog = CatalogViewModel(repository);
    search = SearchViewModel(
        repository: repository,
        register: catalog.register,
        canSearch: () => !offline);
    library = LibraryViewModel(seed: !repository.isOnline);
    _engine = audioEngine;
    if (audioEngine is EqualizerAudioEngine) {
      _applyEngineEqualizer();
      _subscriptions.add(
          audioEngine.equalizerStatuses.listen(equalizer.setProcessingStatus));
    }
    _subscriptions.add(equalizer.stream.listen((_) => _applyEngineEqualizer()));
    playback = PlaybackViewModel(
        streaming: audioEngine == null
            ? null
            : StreamingPlaybackController(
                LocalPlaybackResolver(
                    repository as PlaybackResolver, downloads, () => offline),
                audioEngine),
        initialQueue: repository.isOnline ? [] : null,
        canPlay: (song) =>
            (!repository.isOnline || song.isStream) &&
            (!preferences.state.offline ||
                downloads.state.completed.contains(song.id)));
    if (audioEngine is RemoteTransportAudioEngine) {
      _subscriptions.add(audioEngine.remoteCommands.listen((command) {
        if (!_closed)
          playback.next(command == RemoteTransportCommand.next ? 1 : -1);
      }));
      void updateTransport(PlaybackState state) {
        final signature = (state.queue.length > 1, state.queue.isNotEmpty);
        if (_transportAvailability == signature) return;
        _transportAvailability = signature;
        audioEngine.updateTransport(
            canNext: signature.$1, canPrevious: signature.$2);
      }

      updateTransport(playback.state);
      _subscriptions.add(playback.stream.listen(updateTransport));
    }
    _subscriptions.add(playback.stream.listen((state) {
      if (state.playing && state.current.id != _lastRelatedSeedId) {
        _lastRelatedSeedId = state.current.id;
        unawaited(_learnRelatedTracks(state.current));
      }
    }));
    intro = IntroViewModel(repository: repository, seedHome: seedHomeFromSong);
    ready = _initialize();
    if (persist) {
      for (final stream in <Stream<Object?>>[
        playback.stream,
        library.stream,
        downloads.stream,
        preferences.stream,
        equalizer.stream,
        search.stream,
        catalog.stream
      ]) {
        _subscriptions.add(stream.listen((_) {
          if (_restoring || _closed) return;
          final json = jsonEncode(_payload);
          if (json == _lastScheduled) return;
          _lastScheduled = json;
          _saveTimer?.cancel();
          _saveTimer =
              Timer(const Duration(milliseconds: 180), () => unawaited(save()));
        }));
      }
    }
  }
  final bool persist;
  final MusicRepository repository;
  late final LibraryViewModel library;
  late final SearchViewModel search;
  late final CatalogViewModel catalog;
  AudioEngine? _engine;
  (bool, bool)? _transportAvailability;
  AudioEqualizerSettings? _appliedEqualizer;
  void _applyEngineEqualizer() {
    final engine = _engine;
    if (engine is! EqualizerAudioEngine) return;
    final settings = equalizer.state.settings;
    if (_appliedEqualizer == settings) return;
    _appliedEqualizer = settings;
    engine.updateEqualizer(settings);
  }

  factory MusicSession.live({bool persist = true}) => MusicSession(
      persist: persist,
      repository: YoutubeMusicRepository(),
      audioEngine: defaultTargetPlatform == TargetPlatform.android
          ? NativeMedia3AudioEngine()
          : JustAudioEngine());
  Future<void> _initialize() async {
    if (persist) await restore();
    if (persist &&
        repository.isOnline &&
        !IntroViewModel.wasCompleted(await SharedPreferences.getInstance()))
      return;
    if (!_closed && !offline) {
      unawaited(refreshHome());
    }
  }

  Future<void> _warmRelatedTracks() async {
    if (_closed || offline) return;
    final frequent = playCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final seedIds = <String>{
      if (tasteSeed != null) tasteSeed!.id,
      ...recentlyPlayed.take(3),
      ...frequent.take(3).map((entry) => entry.key),
      ...likes.take(3),
    };
    await Future.wait(seedIds.take(5).map((id) async {
      final seed = catalog.lookup(id);
      if (seed != null && !_relatedTracksBySeed.containsKey(id)) {
        await _learnRelatedTracks(seed, register: false);
      }
    }));
    final warmedTracks = seedIds
        .expand((id) => _relatedTracksBySeed[id] ?? const <Song>[])
        .toList();
    if (!_closed && warmedTracks.isNotEmpty) catalog.register(warmedTracks);
  }

  final downloads = DownloadsViewModel(),
      preferences = PreferencesViewModel(),
      equalizer = EqualizerViewModel(),
      navigation = NavigationViewModel();
  late final IntroViewModel intro;
  Song? _tasteSeed;
  Song? get tasteSeed => _tasteSeed;

  Future<void> seedHomeFromSong(Song song) async {
    if (_closed) return;
    if (tasteSeed?.id != song.id) catalog.resetHome();
    _tasteSeed = song;
    catalog.register([song]);
    if (!hasCurrent) playback.prepare(song);
    await refreshHome();
    if (persist && !_closed) await save();
  }

  late final PlaybackViewModel playback;
  late final Future<void> ready;
  final List<StreamSubscription<Object?>> _subscriptions = [];
  Timer? _saveTimer;
  bool _closed = false, _restoring = false;
  String? _lastScheduled;
  String? _lastRelatedSeedId;
  final Map<String, List<Song>> _relatedTracksBySeed = {};
  final Set<String> _relatedFetches = {};
  Future<void> _writes = Future<void>.value();
  Song get current => playback.state.current;
  bool get playing => playback.state.playing;
  bool get shuffle => playback.state.shuffle;
  bool get repeat => playback.state.repeat;
  bool get playbackError => playback.state.error;
  int get index => queue.indexOf(current);
  int get position => playback.state.position;
  int get positionMilliseconds => playback.state.positionMilliseconds;
  Stream<List<double>> get waveformLevels =>
      _engine is PlaybackWaveformAudioEngine
          ? (_engine as PlaybackWaveformAudioEngine).waveformLevels
          : const Stream<List<double>>.empty();
  bool get hasLiveWaveform => _engine is PlaybackWaveformAudioEngine;
  int get duration => max(1,
      playback.state.duration > 0 ? playback.state.duration : current.duration);
  bool get busy => playback.state.busy;
  bool get hasCurrent => !repository.isOnline || queue.isNotEmpty;
  bool get supportsEqualizer =>
      !repository.isOnline ||
      (_engine is EqualizerAudioEngine &&
          (_engine as EqualizerAudioEngine).supportsEqualizer);
  String get playbackMessage => playback.state.message;
  List<Song> get knownTracks => catalog.state.tracks;
  List<DiscoverySection> get homeSections => catalog.state.sections;
  List<MusicAlbum> get albumGroups =>
      {for (final song in knownTracks) song.albumId: song}
          .values
          .map((song) => MusicAlbum(
              song.albumId,
              song.album,
              song.artist,
              knownTracks
                  .where((s) => s.albumId == song.albumId)
                  .map((s) => s.id)
                  .toList(),
              source: knownTracks))
          .toList();
  List<MusicArtist> get artistGroups =>
      {for (final song in knownTracks) song.artistId: song.artist}
          .entries
          .map((e) => MusicArtist(e.key, e.value, source: knownTracks))
          .toList();
  List<Song> resolveIds(Iterable<String> ids) =>
      ids.map(catalog.lookup).whereType<Song>().toList();
  String get device => playback.state.device;
  List<Song> get queue => playback.state.queue;
  List<String> get recentlyPlayed => playback.state.recentlyPlayed;
  Map<String, int> get playCounts => playback.state.playCounts;
  Set<String> get likes => library.state.likes;
  bool get liked => likes.contains(current.id);
  List<String> get playlists => library.state.playlists;
  Map<String, List<String>> get playlistTracks => library.state.playlistTracks;
  Map<String, String> get playlistIds => library.state.playlistIds;
  List<SavedCollection> get savedCollections => library.state.savedCollections;
  Set<String> get downloaded => downloads.state.completed;
  Map<String, double> get downloading => downloads.state.progress;
  ThemeMode get theme => preferences.state.theme;
  bool get dynamicTheme => preferences.state.dynamicTheme;
  bool get offline => preferences.state.offline;
  bool get quality => preferences.state.quality;
  bool get wifiOnly => preferences.state.wifiOnly;
  bool get eq => equalizer.state.enabled;
  String get preset => equalizer.state.preset;
  List<double> get bands => equalizer.state.bands;
  List<double> get customBands => equalizer.state.customBands;
  List<String> get recent => search.state.history;
  int get tab => navigation.state;
  List<Song> get availableTracks => knownTracks
      .where((s) =>
          (!repository.isOnline || s.isStream) &&
          (!offline || downloaded.contains(s.id)))
      .toList();
  List<Song> get recentTracks => resolveIds(recentlyPlayed)
      .where((song) =>
          (!repository.isOnline || song.isStream) &&
          (!offline || downloaded.contains(song.id)))
      .toList();
  List<Song> get favoriteTracks => resolveIds(likes)
      .where((song) =>
          (!repository.isOnline || song.isStream) &&
          (!offline || downloaded.contains(song.id)))
      .toList()
    ..sort((a, b) => (playCounts[b.id] ?? 0).compareTo(playCounts[a.id] ?? 0));
  bool get hasListeningTaste =>
      tasteSeed != null ||
      likes.isNotEmpty ||
      playCounts.values.fold<int>(0, (sum, count) => sum + count) >= 2;

  Map<String, int> get artistTasteScores {
    final scores = <String, int>{};
    if (tasteSeed case final seed?) scores[seed.artistId] = 12;
    for (final entry in playCounts.entries) {
      final song = catalog.lookup(entry.key);
      if (song != null) {
        scores[song.artistId] =
            (scores[song.artistId] ?? 0) + min(entry.value, 20) * 3;
      }
    }
    for (var i = 0; i < recentlyPlayed.length; i++) {
      final song = catalog.lookup(recentlyPlayed[i]);
      if (song != null) {
        scores[song.artistId] = (scores[song.artistId] ?? 0) + max(1, 8 - i);
      }
    }
    for (final id in likes) {
      final song = catalog.lookup(id);
      if (song != null)
        scores[song.artistId] = (scores[song.artistId] ?? 0) + 6;
    }
    return scores;
  }

  List<String> get topTasteArtists {
    final artistsById = {
      for (final song in knownTracks) song.artistId: song.artist,
      for (final song in songs) song.artistId: song.artist,
    };
    final ranked = artistTasteScores.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return ranked
        .map((entry) => artistsById[entry.key])
        .whereType<String>()
        .where(
            (artist) => artist.trim().isNotEmpty && artist != 'YouTube Music')
        .take(3)
        .toList();
  }

  Song? get listeningAnchor {
    final played = playCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    for (final entry in played) {
      final song = catalog.lookup(entry.key);
      if (song != null && (!repository.isOnline || song.isStream)) return song;
    }
    if (recentTracks.isNotEmpty) return recentTracks.first;
    if (favoriteTracks.isNotEmpty) return favoriteTracks.first;
    return tasteSeed;
  }

  String get homeRecommendationTitle {
    final anchor = listeningAnchor;
    if (anchor?.id == tasteSeed?.id &&
        anchor != null &&
        !recentlyPlayed.contains(anchor.id) &&
        (playCounts[anchor.id] ?? 0) == 0) {
      return 'Inspired by ${anchor.title}';
    }
    if (anchor != null) return 'Because you listened to ${anchor.artist}';
    if (favoriteTracks.isNotEmpty) return 'From your favorites';
    if (recent.isNotEmpty) return 'Based on your recent searches';
    return 'Fresh discoveries';
  }

  String get homeRecommendationHint {
    if (hasListeningTaste) {
      return 'Your plays and likes are shaping these picks.';
    }
    if (listeningAnchor case final anchor?) {
      final count = playCounts[anchor.id] ?? 0;
      return count > 1
          ? 'Your repeat listens are shaping this mix.'
          : 'More music with a familiar feel.';
    }
    if (favoriteTracks.isNotEmpty) return 'A little more of what you saved.';
    if (recent.isNotEmpty) return 'Inspired by ${recent.first}.';
    return 'A new set to help you find your next favorite.';
  }

  String get homeDiscoveryQuery {
    final anchor = listeningAnchor;
    if (hasListeningTaste && anchor != null) {
      return '${anchor.artist} ${anchor.title} similar songs';
    }
    if (hasListeningTaste && topTasteArtists.isNotEmpty) {
      return '${topTasteArtists.take(2).join(' ')} similar songs';
    }
    if (anchor != null) return '${anchor.artist} ${anchor.title} similar songs';
    if (favoriteTracks.isNotEmpty) {
      final favorite = favoriteTracks.first;
      return '${favorite.artist} similar songs music';
    }
    if (recent.isNotEmpty) return '${recent.first} similar music';
    return 'new music discoveries indie pop electronic';
  }

  List<Song> get homeRecommendations => homeFeed.discoveries;
  List<Song> get quickPicks => homeFeed.quickPicks;

  Future<void> _learnRelatedTracks(Song seed, {bool register = true}) async {
    if (_closed ||
        offline ||
        !repository.isOnline ||
        seed.videoId == null ||
        !_relatedFetches.add(seed.id)) return;
    try {
      final cached = _relatedTracksBySeed[seed.id];
      if (cached?.isNotEmpty == true) {
        if (register) catalog.register(cached!);
        return;
      }
      List<Song> usable(Iterable<Song> tracks) {
        final unique = <String, Song>{};
        for (final song in tracks) {
          if (song.id.trim().isNotEmpty &&
              song.title.trim().isNotEmpty &&
              song.videoId?.trim().isNotEmpty == true &&
              song.id != seed.id &&
              song.videoId != seed.videoId) {
            unique.putIfAbsent(song.videoId!, () => song);
          }
        }
        return unique.values.take(24).toList();
      }

      var tracks = <Song>[];
      if (repository is RelatedTracksRepository) {
        try {
          tracks = usable(await (repository as RelatedTracksRepository)
              .relatedTracks(seed)
              .timeout(const Duration(seconds: 12)));
        } catch (_) {
          // Try contextual song search when radio recommendations are unavailable.
        }
      }
      if (_closed || offline) return;
      if (tracks.isEmpty) {
        final context = [
          if (seed.artist.trim().isNotEmpty && seed.artist != 'YouTube Music')
            seed.artist,
          seed.title,
        ].join(' ');
        tracks = usable(await repository
            .search('$context similar songs')
            .timeout(const Duration(seconds: 12)));
      }
      if (_closed || offline || tracks.isEmpty) return;
      _relatedTracksBySeed[seed.id] = tracks;
      if (register) catalog.register(tracks);
    } catch (_) {
      // Related music is optional; keep the cached feed usable on failure.
    } finally {
      _relatedFetches.remove(seed.id);
    }
  }

  Future<void> refreshHome() async {
    if (_closed || offline) return;
    await Future.wait([
      catalog.discover(
          query: homeDiscoveryQuery,
          personalized: hasListeningTaste,
          seeded: tasteSeed != null),
      _warmRelatedTracks(),
      catalog.discoverItems(topTasteArtists.firstOrNull ??
          tasteSeed?.title ??
          (recent.isNotEmpty ? recent.first : 'new music')),
    ]);
  }

  Future<ProviderCollectionPage?> loadProviderCollection(
    String kind,
    String id, {
    String? pageToken,
  }) async {
    if (repository is! ProviderCollectionRepository) return null;
    final page = await (repository as ProviderCollectionRepository)
        .loadProviderCollection(kind, id, pageToken: pageToken);
    if (page != null) catalog.register(page.tracks);
    return page;
  }

  void play(Song song) {
    catalog.register([song]);
    playback.play(song);
  }

  void playCollection(List<Song> tracks, {bool shuffled = false}) {
    catalog.register(tracks);
    playback.playCollection(tracks, shuffled: shuffled);
  }

  void playFromCollection(Song song, List<Song> tracks) {
    catalog.register(tracks);
    playback.replaceQueue(tracks);
    playback.play(song);
  }

  void toggle() => playback.toggle();
  void next([int step = 1]) => playback.next(step);
  void seek(int position) => playback.seek(position);
  void setShuffle(bool value) => playback.setShuffle(value);
  void setRepeat(bool value) => playback.setRepeat(value);
  void selectDevice(String value) => playback.selectDevice(value);
  void failPlayback() => playback.fail();
  void addToQueue(Song song, {bool next = false}) =>
      playback.addToQueue(song, next: next);
  void reorderQueue(int from, int to) => playback.reorderQueue(from, to);
  void reorderUpcoming(int from, int to) => playback.reorderUpcoming(from, to);
  void clearUpcoming() => playback.clearUpcoming();
  void moveInQueue(Song song, int delta) => playback.moveInQueue(song, delta);
  void removeFromQueue(int index) => playback.removeFromQueue(index);
  void selectTab(int value) => navigation.select(value);
  void exploreSearch(String query, {String? category}) {
    if (category != null) search.category(category);
    unawaited(search.submit(query));
    navigation.select(1);
  }

  void like(Song song) {
    catalog.register([song]);
    library.like(song);
    if (likes.contains(song.id)) unawaited(_learnRelatedTracks(song));
  }

  String? createPlaylist(String name) => library.createPlaylist(name);
  String? renamePlaylist(String old, String name) =>
      library.renamePlaylist(old, name);
  void deletePlaylist(String name) => library.deletePlaylist(name);
  void addPlaylistTrack(String name, Song song) {
    catalog.register([song]);
    library.addPlaylistTrack(name, song);
  }

  void removePlaylistTrack(String name, Song song) =>
      library.removePlaylistTrack(name, song);
  List<Song> tracksForPlaylist(String name) =>
      resolveIds(playlistTracks[name] ?? []);
  void download(Song song) {
    catalog.register([song]);
    unawaited(downloads.toggle(
        song,
        repository is PlaybackResolver ? repository as PlaybackResolver : null,
        wifiOnly));
  }

  void setTheme(ThemeMode value) => preferences.setTheme(value);
  void setDynamicTheme(bool value) => preferences.setDynamicTheme(value);
  void setOffline(bool value) {
    preferences.setOffline(value);
    if (value && repository.isOnline) playback.fail();
    if (!value && repository.isOnline) unawaited(refreshHome());
    search.query(search.state.query);
  }

  void setQuality(bool value) {
    preferences.setQuality(value);
    if (repository is YoutubeMusicRepository)
      (repository as YoutubeMusicRepository).highQuality = value;
  }

  void setWifiOnly(bool value) => preferences.setWifiOnly(value);
  void setEq(bool value) => equalizer.setEnabled(value);
  void selectPreset(String name) => equalizer.selectPreset(name);
  void adjustBand(int index, double value) =>
      equalizer.adjustBand(index, value);
  void saveCustom() => equalizer.saveCustom();
  void rememberSearch(String text) => search.remember(text);
  void clearHistory() => search.clearHistory();
  void removeRecent(String value) => search.removeRecent(value);
  Map<String, Object> get _payload => {
        'catalog': knownTracks
            .where((s) => s.isStream)
            .map((s) => s.toJson())
            .toList(),
        'homeSections': homeSections
            .take(12)
            .map((section) => {
                  'id': section.id,
                  'title': section.title,
                  'tracks':
                      section.tracks.take(30).map((song) => song.id).toList(),
                })
            .toList(),
        'homeDiscoveryItems': catalog.state.discoveryItems
            .take(24)
            .map((item) => {
                  'kind': item.kind,
                  'id': item.id,
                  'title': item.title,
                  'subtitle': item.subtitle,
                  'artworkUrl': item.artworkUrl,
                })
            .toList(),
        'likes': likes.toList(),
        if (tasteSeed != null) 'tasteSeed': tasteSeed!.toJson(),
        'downloads': downloaded.toList(),
        'downloadFiles': downloads.state.files,
        'playlists': playlists,
        'tracks': playlistTracks,
        'playlistIds': playlistIds,
        'savedCollections':
            savedCollections.map((collection) => collection.toJson()).toList(),
        'recent': recent,
        'recentlyPlayed': recentlyPlayed,
        'playCounts': playCounts,
        if (hasCurrent) 'playbackCurrent': current.toJson(),
        'playbackQueue': queue.map((song) => song.toJson()).toList(),
        'relatedTracks': _relatedTracksBySeed.map((seed, tracks) =>
            MapEntry(seed, tracks.map((song) => song.toJson()).toList())),
        'theme': theme.index,
        'appearanceVersion': 1,
        'dynamicTheme': dynamicTheme,
        'bands': bands,
        'customBands': customBands,
        'preset': preset,
        'eq': eq,
        'preampDb': equalizer.state.preampDb,
        'autoHeadroom': equalizer.state.autoHeadroom,
        'equalizerPresets': equalizer.state.savedPresets,
        'device': device,
        'quality': quality,
        'wifiOnly': wifiOnly,
        'offline': offline,
        'shuffle': shuffle,
        'repeat': repeat
      };
  Future<void> save() {
    _saveTimer?.cancel();
    final value = jsonEncode(_payload);
    _writes = _writes.catchError((Object _) {}).then((_) async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('stillwave', value);
    });
    return _writes;
  }

  Future<void> restore() async {
    _restoring = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('stillwave');
      if (raw == null || _closed) return;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      catalog.register((data['catalog'] as List? ?? [])
          .map((e) => Song.fromJson(Map<String, dynamic>.from(e as Map))));
      final seed = data['tasteSeed'];
      if (seed is Map) {
        _tasteSeed = Song.fromJson(Map<String, dynamic>.from(seed));
        catalog.register([tasteSeed!]);
      }
      catalog.restoreSections((data['homeSections'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e)));
      catalog.restoreDiscoveryItems((data['homeDiscoveryItems'] as List? ?? [])
          .whereType<Map>()
          .map((row) => SearchHit.fromMap(Map<Object?, Object?>.from(row))));
      final related = data['relatedTracks'] as Map? ?? const {};
      for (final entry in related.entries) {
        final tracks = (entry.value as List? ?? const [])
            .map((e) => Song.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        if (tracks.isEmpty) continue;
        _relatedTracksBySeed[entry.key.toString()] = tracks;
        catalog.register(tracks);
      }
      library.restore(data);
      await downloads.restore(data);
      preferences.restore(data);
      setQuality(quality);
      equalizer.restore(data);
      _applyEngineEqualizer();
      search.restore(data);
      playback.restore(data);
      _lastScheduled = jsonEncode(_payload);
    } catch (_) {
      /* Keep startup usable if old local data is damaged. */
    } finally {
      _restoring = false;
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _saveTimer?.cancel();
    // Stop periodic callbacks synchronously before awaiting stream teardown.
    playback.stopClock();
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    if (persist) await save();
    await playback.close();
    await library.close();
    await downloads.close();
    await preferences.close();
    await equalizer.close();
    await search.close();
    await navigation.close();
    await intro.close();
    await catalog.close();
    final engine = _engine;
    if (engine != null) await engine.dispose();
    repository.close();
  }

  void dispose() => unawaited(close());
}
