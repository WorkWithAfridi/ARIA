part of '../app.dart';

extension _SessionSnapshot on MusicSession {
  static Song? _tryParseSong(Map row) {
    try {
      return Song.fromJson(Map<String, dynamic>.from(row));
    } catch (_) {
      return null;
    }
  }

  static Map<String, Object?> _hitJson(SearchHit hit) => {
        'kind': hit.kind,
        'id': hit.id,
        'title': hit.title,
        'subtitle': hit.subtitle,
        'artworkUrl': hit.artworkUrl,
      };

  /// Streamed tracks the app still has a reason to know: anything the
  /// listener played, liked, saved, queued or downloaded, plus what Home is
  /// showing, plus the newest others. Old search results age out.
  List<Song> _persistedCatalog() {
    final referenced = <String>{
      ...playCounts.keys,
      ...recentlyPlayed,
      ...likes,
      ...downloaded,
      ...playlistTracks.values.expand((ids) => ids),
      ...queue.map((song) => song.id),
      current.id,
      ...homeSections.expand((section) => section.tracks).map((s) => s.id),
      ...playback.state.events.map((event) => event.songId),
      if (tasteSeed != null) tasteSeed!.id,
    };
    final streamed = knownTracks.where((s) => s.isStream).toList();
    // Files on this device come back with a scan; keep only those in use.
    final local = knownTracks
        .where((s) => s.isLocal && referenced.contains(s.id))
        .toList();
    final recentOthers = streamed
        .where((s) => !referenced.contains(s.id))
        .toList()
        .reversed
        .take(MusicSession.maxPersistedCatalog)
        .toList()
        .reversed;
    final keep = {...recentOthers.map((s) => s.id)};
    return [
      ...streamed
          .where((s) => referenced.contains(s.id) || keep.contains(s.id)),
      ...local,
    ];
  }

  Map<String, Object> get _sessionSnapshot => {
        'catalog': _persistedCatalog().map((s) => s.toJson()).toList(),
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
        if (_extraSeeds.isNotEmpty)
          'tasteSeeds': [for (final song in _extraSeeds) song.toJson()],
        if (_exploreHintPending) 'exploreHint': true,
        if (_notificationsAsked) 'notificationsAsked': true,
        if (updates != null) 'updates': updates!.persisted,
        'downloads': downloaded.toList(),
        'downloadFiles': downloads.state.files,
        ...downloads.persisted,
        'playlists': playlists,
        'tracks': playlistTracks,
        'playlistIds': playlistIds,
        'savedCollections':
            savedCollections.map((collection) => collection.toJson()).toList(),
        'recent': recent,
        'recentItems': [
          for (final hit in search.state.recentItems)
            SearchViewModel.hitToJson(hit)
        ],
        'recentlyPlayed': recentlyPlayed,
        'playCounts': playCounts,
        'listeningEvents':
            playback.state.events.map((event) => event.toJson()).toList(),
        ...library.persistedExtras,
        'hiddenTracks': library.state.hiddenTracks,
        'hiddenArtists': library.state.hiddenArtists,
        'relatedFetchedAt': _related.fetchedAt,
        'relatedExtras': {
          for (final id in {
            ..._related.artists.keys,
            ..._related.collections.keys
          })
            id: {
              'artists': [
                for (final hit in _related.artists[id] ?? const <SearchHit>[])
                  _hitJson(hit)
              ],
              'collections': [
                for (final hit
                    in _related.collections[id] ?? const <SearchHit>[])
                  _hitJson(hit)
              ],
            }
        },
        'homeChips': homeChips.toJson(),
        'libraryView': libraryBrowse.toJson(),
        'shownHistory': _shownByDay,
        'homeLearning': _homeLearning.toJson(),
        'radioLists': _radioBySeed,
        if (hasCurrent) 'playbackCurrent': current.toJson(),
        'playbackQueue': queue.map((song) => song.toJson()).toList(),
        'relatedTracks': _related.tracks.map((seed, tracks) =>
            MapEntry(seed, tracks.map((song) => song.toJson()).toList())),
        'theme': theme.index,
        'appearanceVersion': 1,
        'dynamicTheme': dynamicTheme,
        ...equalizer.persisted,
        'device': device,
        'quality': quality,
        'streamQuality': streamQuality.name,
        'wifiOnly': wifiOnly,
        'offline': offline,
        'discordPresence': preferences.state.discordPresence,
        'discordHideTitles': preferences.state.discordHideTitles,
        'interfaceMode': preferences.state.interfaceMode.name,
        'shuffle': shuffle,
        'repeat': repeat,
        ...playback.persistedQueue,
        ...explore.persisted,
        ...providers.persisted,
        ...lyricsTiming.persisted,
        'providerMatches': matchCache.toJson(),
        if (_lastBackupAt != null)
          'lastBackupAt': _lastBackupAt!.millisecondsSinceEpoch,
      };
  Future<void> _restoreSnapshot() async {
    _restoring = true;
    try {
      final data = await _persistence.read();
      if (data == null || _closed) return;
      catalog.register((data['catalog'] as List? ?? [])
          .map((e) => Song.fromJson(Map<String, dynamic>.from(e as Map))));
      final seed = data['tasteSeed'];
      if (seed is Map) {
        _tasteSeed = Song.fromJson(Map<String, dynamic>.from(seed));
        catalog.register([tasteSeed!]);
      }
      _extraSeeds = [
        for (final row
            in (data['tasteSeeds'] as List? ?? const []).whereType<Map>())
          if (_tryParseSong(row) case final song?) song
      ];
      catalog.register(_extraSeeds);
      _exploreHintPending = data['exploreHint'] == true;
      _notificationsAsked = data['notificationsAsked'] == true;
      await providers.restore(data);
      lyricsTiming.restore(data);
      matchCache.restore(data['providerMatches']);
      final savedUpdates = data['updates'];
      if (savedUpdates is Map) {
        updates?.restore(Map<String, dynamic>.from(savedUpdates));
      }
      catalog.restoreSections((data['homeSections'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e)));
      catalog.restoreDiscoveryItems((data['homeDiscoveryItems'] as List? ?? [])
          .whereType<Map>()
          .map((row) => SearchHit.fromMap(Map<Object?, Object?>.from(row))));
      final restoredTracks = <String, List<Song>>{};
      final restoredFetchedAt = <String, int>{};
      final restoredArtists = <String, List<SearchHit>>{};
      final restoredCollections = <String, List<SearchHit>>{};
      final related = data['relatedTracks'] as Map? ?? const {};
      for (final entry in related.entries) {
        final tracks = (entry.value as List? ?? const [])
            .map((e) => Song.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        if (tracks.isEmpty) continue;
        restoredTracks[entry.key.toString()] = tracks;
        catalog.register(tracks);
      }
      final fetched = data['relatedFetchedAt'];
      if (fetched is Map) {
        for (final entry in fetched.entries) {
          if (entry.value is num) {
            restoredFetchedAt[entry.key.toString()] =
                (entry.value as num).toInt();
          }
        }
      }
      final extras = data['relatedExtras'];
      if (extras is Map) {
        List<SearchHit> hits(Object? rows) => (rows as List? ?? const [])
            .whereType<Map>()
            .map((row) => SearchHit.fromMap(Map<Object?, Object?>.from(row)))
            .where((hit) => hit.id.isNotEmpty && hit.title.isNotEmpty)
            .toList();
        for (final entry in extras.entries) {
          if (entry.value is! Map) continue;
          final artists = hits((entry.value as Map)['artists']);
          final collections = hits((entry.value as Map)['collections']);
          if (artists.isNotEmpty) {
            restoredArtists[entry.key.toString()] = artists;
          }
          if (collections.isNotEmpty) {
            restoredCollections[entry.key.toString()] = collections;
          }
        }
      }
      _related.restore(
        tracks: restoredTracks,
        fetchedAt: restoredFetchedAt,
        artists: restoredArtists,
        collections: restoredCollections,
      );
      homeChips.restore(data);
      _homeLearning.restore(data['homeLearning']);
      final radios = data['radioLists'];
      if (radios is Map) {
        for (final entry in radios.entries) {
          if (entry.value is List) {
            _radioBySeed[entry.key.toString()] = List<String>.from(
                (entry.value as List)
                    .whereType<String>()
                    .take(MusicSession.maxRadioSongs));
          }
        }
        _radioVersion++;
      }
      final shown = data['shownHistory'];
      if (shown is Map) {
        for (final entry in shown.entries) {
          if (entry.value is List) {
            _shownByDay[entry.key.toString()] =
                List<String>.from((entry.value as List).whereType<String>());
          }
        }
      }
      _relatedVersion++;
      library.restore(data);
      libraryBrowse.restore(data);
      await downloads.restore(data);
      preferences.restore(data);
      _applyStreamQuality();
      equalizer.restore(data);
      _engineBindings.applyEqualizer(equalizer.state.settings);
      search.restore(data, lookup: catalog.lookup);
      playback.restore(data);
      explore.restore(data);
      final backedUp = data['lastBackupAt'];
      if (backedUp is int) {
        _lastBackupAt = DateTime.fromMillisecondsSinceEpoch(backedUp);
      }
      _persistence.markRestored(_sessionSnapshot);
    } catch (_) {
      /* Keep startup usable if old local data is damaged. */
    } finally {
      _restoring = false;
    }
  }
}
