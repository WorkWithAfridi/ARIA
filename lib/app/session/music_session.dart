part of '../app.dart';

class LibraryImportResult {
  const LibraryImportResult(
      {this.likes = 0, this.playlists = 0, this.tracks = 0, this.saved = 0});
  final int likes, playlists, tracks, saved;
  bool get isEmpty => likes + playlists + tracks + saved == 0;
  String get summary => isEmpty
      ? 'Everything in this backup is already in your library.'
      : [
          if (likes > 0) '$likes liked',
          if (playlists > 0) '$playlists playlist${playlists == 1 ? '' : 's'}',
          if (tracks > 0) '$tracks playlist song${tracks == 1 ? '' : 's'}',
          if (saved > 0) '$saved saved',
        ].join(', ');
}

/// Coordinates feature Cubits and storage; it does not own mutable UI state.
class MusicSession {
  MusicSession(
      {this.persist = true,
      this.repository = const MockMusicRepository(),
      AudioEngine? audioEngine,
      WidgetBridge? widgets,
      PreviewEngine Function()? previewEngine,
      UpdateInstaller? updateInstaller,
      ReleaseFeed? releaseFeed,
      DiscordPresence? discord,
      LocalLibrarySource? localFiles,
      DownloadsGateway? downloadGateway,
      List<StreamProvider>? streamProviders,
      IntroStore introStore = const SharedPreferencesIntroStore(),
      SettingsStore settingsStore = const SharedPreferencesSettingsStore('aria'),
      DateTime Function()? clock})
      : _settingsStore = settingsStore,
        _clock = clock ?? DateTime.now {
    catalog = CatalogViewModel(repository);
    downloads = DownloadsViewModel(downloadGateway ?? ChannelDownloadsGateway(
        Features.current.has(Feature.desktopDownloads)
            ? DesktopDownloads()
            : const MethodChannelDownloads()));
    localLibrary = LocalLibraryViewModel(
        source: localFiles ??
            (Features.current.has(Feature.localFolders)
                ? FolderLocalLibrary()
                : Features.current.has(Feature.filesAppLibrary)
                    ? FilesAppLocalLibrary()
                    : const MethodChannelLocalLibrary()),
        onTracks: catalog.register);
    _setUpProviders(streamProviders);
    homeChips = HomeChipViewModel(repository,
        clock: _clock, tasteSections: _tasteChipSections);
    search = SearchViewModel(
        repository: repository,
        register: catalog.register,
        canSearch: () => !offline);
    library = LibraryViewModel(seed: !repository.isOnline, clock: _clock);
    _engine = audioEngine;
    if (audioEngine is EqualizerAudioEngine) {
      _applyEngineEqualizer();
      _subscriptions.add(
          audioEngine.equalizerStatuses.listen(equalizer.setProcessingStatus));
    }
    _subscriptions.add(equalizer.stream.listen((_) => _applyEngineEqualizer()));
    if (audioEngine is OutputAwareAudioEngine) {
      _subscriptions.add(audioEngine.outputs.listen(equalizer.setOutput));
    }
    playback = PlaybackViewModel(
        streaming: audioEngine == null
            ? null
            : StreamingPlaybackController(
                LocalPlaybackResolver(
                    providerChain ?? repository as PlaybackResolver,
                    downloads,
                    () => offline,
                    localTags: localLibrary.tagsFor),
                audioEngine),
        initialQueue: repository.isOnline ? [] : null,
        clock: _clock,
        canPlay: isPlayable);
    autoplay = AutoplayViewModel(
        repository: repository,
        playback: playback,
        canFetch: () => !offline && !_closed,
        excluded: () => (
              songs: library.state.hiddenTracks.keys.toSet(),
              artists: library.state.hiddenArtists.keys.toSet()
            ),
        offlinePool: _offlineAutoplayPool,
        relatedFor: (seed) => _relatedTracksBySeed[seed.id] ?? const [],
        register: catalog.register,
        avoidedArtists: _sessionSkippedArtists,
        ranker: _autoplayScorer,
        onPage: _rememberRadioPage);
    sleepTimer = SleepTimerViewModel(playback, clock: _clock);
    playback.onQueueLow = () {
      if (!_closed && !_restoring) unawaited(autoplay.request());
    };
    if (audioEngine is RemoteTransportAudioEngine) {
      _subscriptions.add(audioEngine.remoteCommands.listen((command) {
        if (!_closed)
          playback.next(command == RemoteTransportCommand.next ? 1 : -1);
      }));
      void updateTransport(PlaybackState state) {
        final signature = (
          state.queue.length > 1 || state.autoplay && repository.isOnline,
          state.queue.isNotEmpty
        );
        if (_transportAvailability == signature) return;
        _transportAvailability = signature;
        audioEngine.updateTransport(
            canNext: signature.$1, canPrevious: signature.$2);
      }

      updateTransport(playback.state);
      _subscriptions.add(playback.stream.listen(updateTransport));
    }
    _subscriptions.add(playback.stream.listen((state) {
      _learnFromEvents(state);
      if (state.playing && state.current.id != _lastRelatedSeedId) {
        _lastRelatedSeedId = state.current.id;
        unawaited(_learnRelatedTracks(state.current));
      }
    }));
    intro = IntroViewModel(
        repository: repository,
        store: introStore,
        country: ui.PlatformDispatcher.instance.locale.countryCode,
        seedTaste: seedTaste,
        onFinished: () {
          _exploreHintPending = true;
          if (persist) unawaited(save());
        });
    explore = ExploreViewModel(
        host: _SessionExploreHost(this),
        sources: ExploreSources(repository, register: catalog.register),
        clock: _clock,
        engine: previewEngine ??
            () => !repository.isOnline
                ? DemoPreviewEngine()
                : Features.current.has(Feature.nativePreview)
                    ? NativePreviewEngine()
                    : Features.current.has(Feature.pooledPreview)
                        ? MediaKitPreviewEngine(
                            handOverOutput: Features.current
                                .has(Feature.exclusiveAudioOutput))
                        : JustAudioPreviewEngine());
    if (updateInstaller != null) {
      updates = UpdateViewModel(
          feed: releaseFeed ?? ReleaseFeed(),
          installer: updateInstaller,
          wifiOnly: () => wifiOnly,
          canCheck: () => repository.isOnline && !offline && !_closed,
          clock: _clock);
    }
    updates?.onManifest = _applyProviderSwitch;
    ready = _initialize();
    _widgets = widgets;
    if (widgets != null) {
      final sync = _widgetSync = WidgetSync(this, widgets);
      unawaited(ready.then((_) => sync.start()));
    }
    if (discord != null) {
      final sync = _discordSync = DiscordSync(this, discord);
      unawaited(ready.then((_) {
        if (!_closed) sync.start();
      }));
    }
    if (persist) {
      for (final stream in <Stream<Object?>>[
        playback.stream,
        library.stream,
        downloads.stream,
        preferences.stream,
        equalizer.stream,
        search.stream,
        libraryBrowse.stream
            .map((v) => (v.filter, v.sort, v.listLayout))
            .distinct(),
        catalog.stream,
        explore.stream,
        providers.stream,
        lyricsTiming.stream,
        if (updates != null)
          updates!.stream
              .map((v) => (v.autoCheck, v.lastCheckAt, v.skipped))
              .distinct()
      ]) {
        _subscriptions.add(stream.listen((event) {
          if (_restoring || _closed) return;
          // Position ticks change nothing that is persisted; skip the encode.
          if (event is PlaybackState && !_persistedPlaybackChanged(event)) {
            return;
          }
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
  final SettingsStore _settingsStore;
  final DateTime Function() _clock;
  WidgetSync? _widgetSync;
  DiscordSync? _discordSync;

  /// The Discord presence, when this build and platform have one
  /// (docs/DISCORD_PRESENCE.md).
  DiscordPresence? get discordPresence => _discordSync?.presence;
  void setDiscordPresence(bool value) =>
      preferences.setDiscordPresence(value);
  void setDiscordHideTitles(bool value) =>
      preferences.setDiscordHideTitles(value);
  WidgetBridge? _widgets;

  Future<void> attachDesktop({bool dockable = true}) =>
      desktopController.attach(_engine, dockable: dockable);

  /// True when home screen widgets exist on this platform. The desktop host
  /// is a widget bridge too (media controls), but has no home screen.
  bool get hasWidgets =>
      _widgets != null && Features.current.has(Feature.homeWidgets);

  /// Asks the launcher to add a widget (`nowPlaying` or `start`).
  Future<bool> pinWidget(String widget) async =>
      await _widgets?.pin(widget) ?? false;

  /// Pin confirmations and counts for the Widgets page; null off Android.
  WidgetPinning? get widgetPinning =>
      _widgets is WidgetPinning ? _widgets as WidgetPinning : null;

  /// Tints the home screen widgets with the playing artwork's colour.
  void setWidgetSeedColor(Color? color) =>
      _widgetSync?.setSeedColor(color?.toARGB32());

  /// Registers where taps on a widget that open the app navigate to.
  void setWidgetOpenHandler(void Function(String target)? handler) =>
      _widgetSync?.setOpenHandler(handler);
  final MusicRepository repository;
  PlaybackState? _lastPersistedPlayback;

  /// True when playback state changed in a way that is saved to disk.
  bool _persistedPlaybackChanged(PlaybackState next) {
    final previous = _lastPersistedPlayback;
    _lastPersistedPlayback = next;
    return previous == null ||
        !identical(previous.queue, next.queue) ||
        !identical(previous.recentlyPlayed, next.recentlyPlayed) ||
        !identical(previous.playCounts, next.playCounts) ||
        !identical(previous.events, next.events) ||
        previous.current.id != next.current.id ||
        previous.shuffle != next.shuffle ||
        previous.repeatMode != next.repeatMode ||
        previous.autoplay != next.autoplay ||
        previous.source != next.source ||
        !identical(previous.userQueued, next.userQueued) ||
        !identical(previous.autoplayIds, next.autoplayIds) ||
        !identical(previous.history, next.history) ||
        // Pausing saves the resume point; progress ticks alone do not.
        previous.playing != next.playing ||
        previous.device != next.device;
  }

  late final LibraryViewModel library;
  late final SearchViewModel search;
  late final CatalogViewModel catalog;
  late final HomeChipViewModel homeChips;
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

  factory MusicSession.live({bool persist = true}) {
    MusicSession? session;
    final features = Features.current;
    final installer = features.has(Feature.packageUpdates)
        ? AndroidUpdateInstaller()
        : features.has(Feature.installerUpdates)
            ? WindowsUpdateInstaller(beforeExit: () async => session?.prepareToQuit())
            : null;
    return session = MusicSession(
      updateInstaller: installer,
      persist: persist,
      repository: YoutubeMusicRepository(),
      discord: features.has(Feature.discordPresence) &&
              DiscordPresence.configuredClientId.isNotEmpty
          ? DiscordPresence(clientId: DiscordPresence.configuredClientId)
          : null,
      widgets: AndroidWidgetBridge.available
          ? AndroidWidgetBridge()
          : Features.current.has(Feature.systemMediaControls)
              ? DesktopPlatform.instance
              : null,
      audioEngine: Features.current.has(Feature.nativePlayback)
          ? NativeMedia3AudioEngine()
          : Features.current.has(Feature.mpvEngine)
              ? MpvAudioEngine()
              : JustAudioEngine());
  }
  /// In-app updates; null in demo mode and on platforms without them.
  UpdateViewModel? updates;
  Timer? _updateTimer;

  /// Looks for a release shortly after launch, once the first screens have
  /// their data, and not more than once a day.
  void _scheduleUpdateCheck() {
    final updates = this.updates;
    if (updates == null) return;
    unawaited(updates.cleanup());
    _updateTimer = Timer(const Duration(seconds: 12), () {
      if (!_closed) unawaited(updates.checkIfDue());
    });
  }

  /// Stops the music and saves everything before a Windows setup replaces
  /// the app's files.
  Future<void> prepareToQuit() async {
    if (playing) toggle();
    if (persist) await save();
  }

  Future<void> _initialize() async {
    if (persist) await restore();
    _scheduleUpdateCheck();
    // Rescan only when access was given before; this never prompts.
    if (!_closed && repository.isOnline) unawaited(localLibrary.refresh());
    if (!_closed && repository.isOnline) unawaited(_checkProviderSwitch());
    if (persist &&
        repository.isOnline &&
        !await intro.hasCompleted())
      return;
    if (!_closed && !offline) {
      unawaited(refreshHome());
    }
  }

  static const relatedRefreshAge = Duration(days: 3);
  static const maxWarmedSeeds = 8;
  static const maxRelatedSeeds = 30;

  bool _relatedIsFresh(String seedId) {
    final fetched = _relatedFetchedAt[seedId];
    return _relatedTracksBySeed[seedId]?.isNotEmpty == true &&
        fetched != null &&
        _clock().millisecondsSinceEpoch - fetched <
            relatedRefreshAge.inMilliseconds;
  }

  Future<void> _warmRelatedTracks() async {
    if (_closed || offline) return;
    final profile = _listeningProfile(_clock());
    final hiddenArtists = library.state.hiddenArtists.keys.toSet();
    final hiddenTracks = library.state.hiddenTracks.keys.toSet();
    final representative = <String>[];
    for (final key in profile.rankedArtists().take(3)) {
      for (final id in profile.rankedTrackIds()) {
        final song = catalog.lookup(id);
        if (song != null && homeArtistKey(song) == key) {
          representative.add(id);
          break;
        }
      }
    }
    // One song from the most recently changed playlist, rotating daily, so
    // its vibe has related candidates before it is ever played.
    String? playlistSeed;
    final edited = [...playlists]..sort((a, b) =>
        library.metaFor(b).updatedAt.compareTo(library.metaFor(a).updatedAt));
    final vibeIds = edited.isEmpty
        ? const <String>[]
        : playlistTracks[edited.first] ?? const <String>[];
    if (vibeIds.length >= HomeFeedSession.minVibeSongs) {
      playlistSeed = vibeIds[stableHash(homeDayKey(_clock())) % vibeIds.length];
    }
    final seedIds = <String>{
      if (tasteSeed != null) tasteSeed!.id,
      ..._extraSeeds.take(3).map((song) => song.id),
      if (playlistSeed != null) playlistSeed,
      ...recentlyPlayed.take(3),
      ...profile.rankedTrackIds().take(3),
      ...representative.take(2),
      ...likes.take(2),
    }.where((id) {
      if (hiddenTracks.contains(id)) return false;
      final song = catalog.lookup(id);
      return song == null || !hiddenArtists.contains(homeArtistKey(song));
    });
    await Future.wait(seedIds.take(maxWarmedSeeds).map((id) async {
      final seed = catalog.lookup(id);
      if (seed != null && !_relatedIsFresh(id)) {
        await _learnRelatedTracks(seed, register: false);
      }
    }));
    final warmedTracks = seedIds
        .expand((id) => _relatedTracksBySeed[id] ?? const <Song>[])
        .toList();
    if (!_closed && warmedTracks.isNotEmpty) catalog.register(warmedTracks);
  }

  ListeningProfile _listeningProfile(DateTime now) {
    final artists = {
      for (final song in catalog.state.tracks) song.id: homeArtistKey(song)
    };
    return ListeningProfile(
        events: playback.state.events,
        playCounts: playCounts,
        recentlyPlayed: recentlyPlayed,
        likes: likes,
        seedId: tasteSeed?.id,
        followedArtists: [
          for (final item in savedCollections)
            if (item.kind == 'Artist') item.title.trim().toLowerCase()
        ],
        now: now,
        artistOf: (id) {
          final known = artists[id];
          if (known != null) return known;
          final song = catalog.lookup(id);
          return song == null ? null : homeArtistKey(song);
        });
  }

  // Songs shown on Home during the three days before today, by identity.
  final Map<String, List<String>> _shownByDay = {};
  Map<String, int> _recentShownCounts(DateTime now) {
    final counts = <String, int>{};
    for (var back = 1; back <= 3; back++) {
      final day = homeDayKey(DateTime(now.year, now.month, now.day - back));
      for (final id in _shownByDay[day] ?? const <String>[]) {
        counts.update(id, (value) => value + 1, ifAbsent: () => 1);
      }
    }
    return counts;
  }

  /// Radio pages autoplay fetched, by seed: more "goes together" evidence for
  /// the taste model. Bounded and saved.
  final Map<String, List<String>> _radioBySeed = {};
  int _radioVersion = 0;
  static const maxRadioSeeds = 24, maxRadioSongs = 50;

  void _rememberRadioPage(Song seed, List<Song> page) {
    final ids = [
      ...?_radioBySeed.remove(seed.id),
      for (final song in page)
        if (song.id.isNotEmpty && song.id != seed.id) song.id
    ];
    if (ids.isEmpty) return;
    _radioBySeed[seed.id] = ids.toSet().take(maxRadioSongs).toList();
    while (_radioBySeed.length > maxRadioSeeds) {
      _radioBySeed.remove(_radioBySeed.keys.first);
    }
    _radioVersion++;
  }

  /// A playlist's vibe that the current queue follows ([playVibe]).
  ({String source, TasteVector vibe})? _vibe;

  /// Scores autoplay candidates for one batch: closeness to the playlist
  /// vibe when one is playing, otherwise to this session and long-term
  /// taste, plus artist affinity, minus recent skips of the artist.
  double Function(Song) _autoplayScorer() {
    final taste = tasteModel;
    final profile = _listeningProfile(_clock());
    final vibe = _vibe;
    final source = playback.state.source;
    final followsVibe = vibe != null &&
        source != null &&
        source.kind == vibeSourceKind &&
        source.title == vibe.source;
    if (!followsVibe) _vibe = null;
    final target = followsVibe
        ? TasteVector.blend(vibe.vibe, _sessionTaste(taste), .6)
        : TasteVector.blend(
            _sessionTaste(taste),
            taste.centroid({
              for (final id in profile.rankedTrackIds().take(40))
                id: profile.trackScore(id)
            }),
            .6);
    return (song) {
      final key = homeArtistKey(song);
      return .6 * max(0, taste.fit(song.id, target)) +
          .25 * min(profile.artistAffinity(key), 40) / 40 -
          .5 * min(profile.skipPressure(key), 3) / 3;
    };
  }

  static const vibeSourceKind = 'Vibe';

  /// Starts an endless radio in the vibe of a local playlist: its songs
  /// shuffled with the closest songs the taste model knows, then autoplay
  /// keeps going, ranked toward the playlist's vibe (docs/TASTE_ENGINE.md
  /// T3). Returns false when the playlist has nothing playable.
  bool playVibe(String playlist) {
    final own = tracksForPlaylist(playlist)
        .where((song) => availableTracks.contains(song))
        .toList();
    if (own.isEmpty) return false;
    final taste = tasteModel;
    final vibe = taste.centroid({
      for (final song in own)
        if (taste.knows(song.id)) song.id: 1
    });
    final inside = own.map((song) => song.id).toSet();
    final hidden = library.state.hiddenTracks.keys.toSet();
    final hiddenArtists = library.state.hiddenArtists.keys.toSet();
    final neighbours = vibe == null
        ? <Song>[]
        : (availableTracks
                .where((song) =>
                    !inside.contains(song.id) &&
                    !hidden.contains(song.id) &&
                    !hiddenArtists.contains(homeArtistKey(song)) &&
                    taste.fit(song.id, vibe) >= HomeFeedSession.minVibeFit)
                .toList()
              ..sort((a, b) =>
                  taste.fit(b.id, vibe).compareTo(taste.fit(a.id, vibe))))
            .take(20)
            .toList();
    final random = Random(stableHash('${homeDayKey(_clock())}|$playlist'));
    final shuffled = [...own]..shuffle(random);
    final queue = <Song>[
      for (var i = 0; i < max(shuffled.length, neighbours.length * 2); i++) ...[
        if (i < shuffled.length) shuffled[i],
        if (i.isOdd && i ~/ 2 < neighbours.length) neighbours[i ~/ 2],
      ]
    ].take(60).toList();
    _vibe = vibe == null ? null : (source: playlist, vibe: vibe);
    catalog.register(queue);
    autoplay.reset();
    playback.startContext(queue,
        start: queue.first,
        source: QueueSource(vibeSourceKind, playlist),
        shuffled: false);
    return true;
  }

  /// The learned Home ranker and the suggestions it is waiting to hear back
  /// about (docs/TASTE_ENGINE.md T2).
  final HomeLearning _homeLearning = HomeLearning();
  HomeLearning get homeLearning => _homeLearning;
  List<ListeningEvent>? _learnedEvents;

  /// Teaches the ranker from new listening events; runs when the event log
  /// changes (a listen ended), never on progress ticks.
  void _learnFromEvents(PlaybackState state) {
    if (identical(state.events, _learnedEvents) || _restoring) return;
    _learnedEvents = state.events;
    _homeLearning.learn(state.events, _clock().millisecondsSinceEpoch);
  }

  TasteModel _tasteModel = TasteModel.empty;
  List<Object?>? _tasteKey;
  int _tasteVersion = 0, _tasteGeneration = 0;

  /// The on-device taste model (docs/TASTE_ENGINE.md). Retrained only when
  /// listening events, playlists or related music change. Live sessions train
  /// in an isolate and keep the previous model until the new one is ready;
  /// demo sessions train inline so tests stay deterministic.
  TasteModel get tasteModel {
    final key = <Object?>[
      playback.state.events,
      library.state.playlistTracks,
      _relatedVersion,
      _radioVersion,
    ];
    final previous = _tasteKey;
    if (previous != null &&
        previous.length == key.length &&
        Iterable.generate(key.length).every((i) => previous[i] == key[i])) {
      return _tasteModel;
    }
    _tasteKey = key;
    final input = TasteModel.input(
      events: playback.state.events,
      playlists: library.state.playlistTracks.values,
      related: {
        for (final entry in _radioBySeed.entries) entry.key: entry.value,
        for (final entry in _relatedTracksBySeed.entries)
          entry.key: [for (final song in entry.value) song.id]
      },
    );
    if (!repository.isOnline) {
      _tasteModel = TasteModel.train(input);
      _tasteVersion++;
    } else {
      final generation = ++_tasteGeneration;
      unawaited(compute(_trainTasteVectors, input).then((vectors) {
        if (_closed || generation != _tasteGeneration) return;
        // Still no evidence: nothing for Home to re-rank.
        if (vectors.isEmpty && _tasteModel.isEmpty) return;
        _tasteModel = TasteModel.fromVectors(vectors);
        _tasteVersion++;
        // Re-emit the catalog so Home re-ranks with the new model.
        catalog.refreshProjections();
      }).catchError((Object _) {
        // Taste is an enhancement; the feed works without the model.
      }));
    }
    return _tasteModel;
  }

  List<Object?>? _homeFeedKey;
  HomeFeed? _homeFeedCache;

  /// Home's projection, recomputed only when its inputs change: plays,
  /// skips, likes, hides, catalog, related music, downloads, offline mode or
  /// the calendar day. Position ticks and typing in Search never rebuild it.
  HomeFeed get homeFeed {
    final now = _clock();
    final today = homeDayKey(now);
    tasteModel; // Retrain first when its inputs changed (bumps the version).
    final key = <Object?>[
      _tasteVersion,
      _homeLearning.ranker.updates,
      catalog.state,
      playback.state.playCounts,
      playback.state.recentlyPlayed,
      playback.state.events,
      playback.state.queue,
      library.state,
      downloads.state.completed,
      offline,
      _tasteSeed,
      _relatedVersion,
      today,
    ];
    final cached = _homeFeedCache;
    final previous = _homeFeedKey;
    if (cached != null && previous != null) {
      var same = true;
      for (var i = 0; i < key.length && same; i++) {
        same = previous[i] == key[i];
      }
      if (same) return cached;
    }
    final feed = _computeHomeFeed(now);
    _homeFeedKey = key;
    _homeFeedCache = feed;
    if (!_restoring) {
      _homeLearning.show(feed.impressions, now.millisecondsSinceEpoch);
    }
    // Today's list is overwritten on each recompute; only earlier days are
    // read for rotation, so the feed cannot penalise itself within a day.
    _shownByDay[today] = feed.shown.toList();
    final keep = {
      for (var back = 0; back <= 3; back++)
        homeDayKey(DateTime(now.year, now.month, now.day - back))
    };
    _shownByDay.removeWhere((day, _) => !keep.contains(day));
    return feed;
  }

  List<Object?>? _chipPageKey;
  HomeChipPage? _chipPageCache;

  /// The active chip's shelves, filtered and ordered for this listener.
  /// Memoised like [homeFeed] so Home rebuilds don't re-rank it.
  HomeChipPage get chipPage {
    final now = _clock();
    final key = <Object?>[
      homeChips.state.sections,
      library.state,
      playback.state.playCounts,
      playback.state.events,
      homeDayKey(now),
    ];
    final cached = _chipPageCache, previous = _chipPageKey;
    if (cached != null && previous != null) {
      var same = true;
      for (var i = 0; i < key.length && same; i++) {
        same = previous[i] == key[i];
      }
      if (same) return cached;
    }
    final page = _computeChipPage(homeChips.state.sections, now);
    _chipPageKey = key;
    return _chipPageCache = page;
  }

  void hideTrack(Song song) {
    library.hideTrack(song);
    _relatedVersion++;
  }

  void hideArtist(Song song) {
    if (library.hideArtist(song)) _relatedVersion++;
  }

  void unhideTrack(String id) => library.unhideTrack(id);
  void unhideArtist(String key) => library.unhideArtist(key);

  late final DownloadsViewModel downloads;
  final preferences = PreferencesViewModel(),
      equalizer = EqualizerViewModel(),
      navigation = NavigationViewModel(),
      libraryBrowse = LibraryBrowseViewModel();
  late final IntroViewModel intro;
  late final ExploreViewModel explore;

  /// Library ▸ On this device (docs/AUDIO_HIFI.md H4a).
  late final LocalLibraryViewModel localLibrary;

  /// Lyric offsets, one per version of a song (docs/LYRICS.md).
  final LyricsTimingViewModel lyricsTiming = LyricsTimingViewModel();

  /// Which version of [song] the lyric offset belongs to. Every YouTube
  /// source plays the same video, so the song id; a catalog or owned source
  /// plays another recording, so it gets its own.
  String lyricsTimingKey(Song song) {
    final source = playback.activeSource;
    final providerId = source?.providerId;
    if (providerId == null || song.id != current.id) return song.id;
    final provider =
        providers.providers.where((p) => p.id == providerId).firstOrNull;
    return provider == null || provider.kind == ProviderKind.youtube
        ? song.id
        : '${song.id}@$providerId';
  }

  /// The offset for what is playing now, in ms (positive: lyrics later).
  int get lyricsOffset =>
      hasCurrent ? lyricsTiming.state.offsetFor(lyricsTimingKey(current)) : 0;

  /// The listener's music sources (docs/PROVIDERS.md). Empty when this build
  /// resolves through the repository alone (demo, or no provider chain).
  late final ProvidersViewModel providers;

  /// Resolves through every enabled provider, with failover. Null without
  /// [Feature.providerChain] or a live YouTube repository.
  ProviderChainResolver? providerChain;

  /// The same chain for downloads: no catalog providers, which may find a
  /// different recording.
  ProviderChainResolver? _downloadChain;
  final ProviderMatchCache matchCache = ProviderMatchCache();

  /// [given] replaces the built-in providers (tests).
  void _setUpProviders(List<StreamProvider>? given) {
    final youtube = repository;
    final chain = Features.current.has(Feature.providerChain) &&
        (given != null || youtube is YoutubeMusicRepository);
    providers = ProvidersViewModel(
        given ?? (chain && youtube is YoutubeMusicRepository
            ? [
                SubsonicProvider(matchCache),
                JellyfinProvider(matchCache),
                InnerTubeProvider(youtube),
                NewPipeProvider(youtube),
                PipedProvider(),
                InvidiousProvider(),
                YtDlpProvider(),
                BuiltInYoutubeProvider(youtube),
                AudiusProvider(matchCache),
                InternetArchiveProvider(matchCache),
              ]
            : const []),
        clock: _clock,
        secrets: persist ? const SharedPreferencesProviderSecretStore() : null);
    if (!chain) return;
    providerChain =
        ProviderChainResolver(providers.orderFor, health: providers.health);
    _downloadChain = ProviderChainResolver(providers.orderFor,
        health: providers.health,
        kinds: const [ProviderKind.owned, ProviderKind.youtube]);
  }

  /// The release manifest's provider kill switch. Only a signed manifest
  /// may turn providers off.
  void _applyProviderSwitch(ReleaseInfo release) {
    if (_closed || providerChain == null || !release.signed) return;
    providers.applyRemote(
        disabled: release.disabledProviders, order: release.providerOrder);
  }

  /// Platforms without in-app updates still read the manifest for the kill
  /// switch, once per launch.
  Future<void> _checkProviderSwitch() async {
    if (updates != null || providerChain == null || offline) return;
    final release = await ReleaseFeed().latest();
    if (release != null) _applyProviderSwitch(release);
  }

  /// Other providers that might play [song], for "Try another source":
  /// each with its match when it searches its own catalog.
  Future<List<({StreamProvider provider, ProviderMatch? match})>>
      sourceAlternatives(Song song) async {
    final current = playback.activeSource?.providerId;
    final rows = <({StreamProvider provider, ProviderMatch? match})>[];
    for (final provider in providers.orderFor(song)) {
      if (provider.id == current || !provider.handles(song)) continue;
      if (provider is MatchingStreamProvider) {
        try {
          final match = await provider
              .match(song)
              .timeout(const Duration(seconds: 8));
          if (match != null) rows.add((provider: provider, match: match));
        } catch (_) {}
      } else {
        rows.add((provider: provider, match: null));
      }
    }
    return rows;
  }

  /// Plays the current song again from [providerId], where it was. With
  /// [always] the song keeps using that provider.
  void playFromSource(Song song, String providerId, {bool always = false}) {
    final chain = providerChain;
    if (chain == null) return;
    chain.preferOnce(song.id, providerId, allowUnsure: true);
    if (always) providers.pin(song.id, providerId);
    playback.restartCurrent();
  }
  final LyricsRepository _exploreLyrics = LyricsRepository();
  Song? _tasteSeed;
  Song? get tasteSeed => _tasteSeed;

  /// More starting songs picked during onboarding, after [tasteSeed].
  List<Song> get extraTasteSeeds => List.unmodifiable(_extraSeeds);
  List<Song> _extraSeeds = const [];

  /// Every onboarding seed, primary first.
  List<Song> get tasteSeeds => [if (tasteSeed != null) tasteSeed!, ..._extraSeeds];

  static const maxExtraSeeds = 7;

  /// Seeds Home and Explore from onboarding picks: picked songs, then the top
  /// songs of picked artists taken in turn, so no single pick dominates.
  /// Picked artists are followed when [TasteSelection.follow] is on.
  Future<void> seedTaste(
      TasteSelection selection, void Function(int step) progress) async {
    if (_closed) return;
    if (selection.follow) {
      for (final artist in selection.artists) {
        if (artist.id.isEmpty) continue;
        library.saveCollection(SavedCollection(
            kind: 'Artist',
            providerId: artist.id,
            title: artist.title,
            artworkUrl: artist.artworkUrl));
      }
    }
    final perArtist = await Future.wait(selection.artists.map((artist) async {
      final known = selection.artistSongs[artist.id];
      if (known != null && known.isNotEmpty) return known;
      try {
        final page = await loadProviderCollection('artist', artist.id)
            .timeout(const Duration(seconds: 8));
        return page?.tracks.where((t) => t.isStream).take(3).toList() ??
            const <Song>[];
      } catch (_) {
        return const <Song>[];
      }
    }));
    if (_closed) return;
    progress(1);
    final seeds = <String, Song>{
      for (final song in selection.songs) song.id: song,
    };
    for (var round = 0; round < 3; round++) {
      for (final songs in perArtist) {
        if (round < songs.length) seeds.putIfAbsent(songs[round].id, () => songs[round]);
      }
    }
    final ordered = seeds.values.toList();
    if (ordered.isEmpty) {
      // Followed artists alone still shape Home and Explore.
      if (persist) await save();
      progress(2);
      return;
    }
    _extraSeeds = ordered.skip(1).take(maxExtraSeeds).toList();
    catalog.register(ordered);
    await _seedHome(ordered.first);
    progress(2);
  }

  /// Seeds Home from a single song (older callers and tests).
  Future<void> seedHomeFromSong(Song song) async {
    _extraSeeds = const [];
    await _seedHome(song);
  }

  Future<void> _seedHome(Song song) async {
    if (_closed) return;
    if (tasteSeed?.id != song.id) catalog.resetHome();
    _tasteSeed = song;
    catalog.register([song]);
    if (!hasCurrent) playback.prepare(song);
    await refreshHome();
    if (persist && !_closed) await save();
  }

  late final PlaybackViewModel playback;

  /// Keeps the queue going with similar music (radio continuation).
  late final AutoplayViewModel autoplay;
  late final SleepTimerViewModel sleepTimer;

  /// Downloaded songs for autoplay in offline mode, the listener's strongest
  /// artists first. Empty in demo mode so its queue ends as before.
  List<Song> _offlineAutoplayPool() {
    if (!repository.isOnline || !offline) return const [];
    final profile = _listeningProfile(_clock());
    final pool = resolveIds(downloads.state.completed).toList();
    pool.sort((a, b) => profile
        .artistAffinity(homeArtistKey(b))
        .compareTo(profile.artistAffinity(homeArtistKey(a))));
    return pool;
  }

  /// Artists skipped at least twice in the last three hours.
  Set<String> _sessionSkippedArtists() {
    final since = _clock()
        .subtract(const Duration(hours: 3))
        .millisecondsSinceEpoch;
    final counts = <String, int>{};
    for (final event in playback.state.events.reversed) {
      if (event.startedAt < since) break;
      if (event.outcome == ListeningOutcome.skipped &&
          event.artistKey.isNotEmpty) {
        counts.update(event.artistKey, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    return {
      for (final entry in counts.entries)
        if (entry.value >= 2) entry.key
    };
  }
  late final Future<void> ready;
  final List<StreamSubscription<Object?>> _subscriptions = [];
  Timer? _saveTimer;
  bool _closed = false, _restoring = false;
  String? _lastScheduled;
  String? _lastRelatedSeedId;
  final Map<String, List<Song>> _relatedTracksBySeed = {};
  final Map<String, int> _relatedFetchedAt = {};

  /// Provider "similar artists" and recommended albums/playlists from each
  /// seed's Related page. Kept beside, and trimmed with, the related songs.
  final Map<String, List<SearchHit>> _relatedArtistsBySeed = {};
  final Map<String, List<SearchHit>> _relatedCollectionsBySeed = {};
  int _relatedVersion = 0;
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
  int get duration => max(1,
      playback.state.duration > 0 ? playback.state.duration : current.duration);
  bool get busy => playback.state.busy;
  bool get hasCurrent => !repository.isOnline || queue.isNotEmpty;
  bool get supportsEqualizer =>
      !repository.isOnline ||
      (_engine is EqualizerAudioEngine &&
          (_engine as EqualizerAudioEngine).supportsEqualizer);
  String get playbackMessage => playback.state.message;

  /// While a song loads after its source failed: which source is tried next
  /// ("Couldn't play from YouTube Music. Trying NewPipe…"). Empty otherwise.
  String get sourceNote => playback.state.busy && !playback.state.error
      ? playback.state.message
      : '';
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
  StreamQuality get streamQuality => preferences.state.streamQuality;
  bool get wifiOnly => preferences.state.wifiOnly;
  bool get eq => equalizer.state.enabled;
  String get preset => equalizer.state.preset;
  List<double> get bands => equalizer.state.bands;
  List<double> get customBands => equalizer.state.customBands;
  List<String> get recent => search.state.history;
  int get tab => navigation.state;

  /// Whether [song] can play now. Online sessions play streams and files on
  /// this device; demo sessions play their bundled songs. Offline mode
  /// leaves downloads and files on this device.
  bool isPlayable(Song song) =>
      (!repository.isOnline || song.isStream || song.isLocal) &&
      (!offline || song.isLocal || downloaded.contains(song.id));

  List<Song> get availableTracks => knownTracks.where(isPlayable).toList();
  List<Song> get recentTracks =>
      resolveIds(recentlyPlayed).where(isPlayable).toList();
  List<Song> get favoriteTracks => resolveIds(likes).where(isPlayable).toList()
    ..sort((a, b) => (playCounts[b.id] ?? 0).compareTo(playCounts[a.id] ?? 0));
  bool get hasListeningTaste =>
      tasteSeed != null ||
      savedCollections.any((item) => item.kind == 'Artist') ||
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
            (artist) => artist.trim().isNotEmpty && !isPlaceholderArtist(artist))
        .take(3)
        .toList();
  }

  Song? get listeningAnchor {
    final played = playCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    for (final entry in played) {
      final song = catalog.lookup(entry.key);
      if (song != null &&
          (!repository.isOnline || song.isStream || song.isLocal)) {
        return song;
      }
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
        // A stale list is shown now and refreshed below; a fresh one is done.
        if (_relatedIsFresh(seed.id)) return;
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
      if (repository is RelatedPageRepository) {
        try {
          final page = await (repository as RelatedPageRepository)
              .relatedPage(seed)
              .timeout(const Duration(seconds: 15));
          // Alternate radio songs with the page's curated similar songs.
          final curated = page.sections.expand((section) => section.tracks).toList();
          tracks = usable([
            for (var i = 0; i < max(page.tracks.length, curated.length); i++) ...[
              if (i < page.tracks.length) page.tracks[i],
              if (i < curated.length) curated[i],
            ]
          ]);
          List<SearchHit> distinctHits(Iterable<SearchHit> hits) {
            final seen = <String>{};
            return hits.where((hit) => seen.add('${hit.kind}:${hit.id}')).take(12).toList();
          }

          final artists = distinctHits(page.sections.expand((s) => s.artists));
          final collections =
              distinctHits(page.sections.expand((s) => s.collections));
          if (!_closed && !offline) {
            if (artists.isNotEmpty) _relatedArtistsBySeed[seed.id] = artists;
            if (collections.isNotEmpty) {
              _relatedCollectionsBySeed[seed.id] = collections;
            }
          }
        } catch (_) {
          // Fall back to the plain radio below.
        }
      }
      if (tracks.isEmpty && repository is RelatedTracksRepository) {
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
          if (seed.artist.trim().isNotEmpty && !isPlaceholderArtist(seed.artist))
            seed.artist,
          seed.title,
        ].join(' ');
        tracks = usable(await repository
            .search('$context similar songs')
            .timeout(const Duration(seconds: 12)));
      }
      if (_closed || offline || tracks.isEmpty) return;
      _relatedTracksBySeed[seed.id] = tracks;
      _relatedFetchedAt[seed.id] = _clock().millisecondsSinceEpoch;
      _relatedVersion++;
      _trimRelatedCache();
      if (register) catalog.register(tracks);
    } catch (_) {
      // Related music is optional; keep the cached feed usable on failure.
    } finally {
      _relatedFetches.remove(seed.id);
    }
  }

  /// Keeps the newest [maxRelatedSeeds] related lists so the cache (and the
  /// saved snapshot) cannot grow with every song ever played.
  void _trimRelatedCache() {
    if (_relatedTracksBySeed.length <= maxRelatedSeeds) return;
    final oldest = _relatedTracksBySeed.keys.toList()
      ..sort((a, b) =>
          (_relatedFetchedAt[a] ?? 0).compareTo(_relatedFetchedAt[b] ?? 0));
    for (final id
        in oldest.take(_relatedTracksBySeed.length - maxRelatedSeeds)) {
      _relatedTracksBySeed.remove(id);
      _relatedFetchedAt.remove(id);
      _relatedArtistsBySeed.remove(id);
      _relatedCollectionsBySeed.remove(id);
    }
  }

  Future<void> refreshHome() async {
    if (_closed || offline) return;
    await Future.wait([
      catalog
          .discover(
              query: homeDiscoveryQuery,
              personalized: hasListeningTaste,
              seeded: tasteSeed != null)
          .then((_) async {
        if (_closed || offline || !homeChips.supported) return;
        homeChips.setChips((repository as HomeChipsRepository).homeChips);
        // Pull to refresh also reloads the shelf the listener is looking at.
        if (homeChips.state.selected != null) await homeChips.reload();
      }),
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

  void playCollection(List<Song> tracks,
      {bool shuffled = false, QueueSource? source}) {
    catalog.register(tracks);
    autoplay.reset();
    playback.playCollection(tracks, shuffled: shuffled, source: source);
  }

  /// Plays [song] with [tracks] as the queue context; autoplay continues with
  /// similar music when the context runs out.
  void playFromCollection(Song song, List<Song> tracks, {QueueSource? source}) {
    catalog.register(tracks);
    autoplay.reset();
    playback.startContext(
        tracks.any((x) => x.id == song.id) ? tracks : [...tracks, song],
        start: song,
        source: source);
  }

  /// A queue of just [song] followed by its radio.
  void startRadio(Song song) {
    catalog.register([song]);
    autoplay.reset();
    playback.startContext([song],
        start: song,
        source: QueueSource('Radio', song.title, id: song.id),
        shuffled: false);
    playback.setAutoplay(true);
  }

  void setAutoplay(bool value) => playback.setAutoplay(value);
  void cycleRepeat() => playback.cycleRepeat();
  QueueRepeat get repeatMode => playback.state.repeatMode;
  QueueSource? get queueSource => playback.state.source;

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

  PlaylistImportViewModel? _playlistImport;

  /// Imports playlist and album links (docs/TASTE_ENGINE.md, section 5).
  PlaylistImportViewModel get playlistImport =>
      _playlistImport ??= PlaylistImportViewModel(
          load: loadProviderCollection,
          search: repository.search,
          fetchSpotify: Features.current.has(Feature.spotifyImport)
              ? (link) => (_spotify ??= SpotifyEmbedSource()).load(link)
              : null,
          create: _createImportedPlaylist,
          clock: _clock);
  SpotifyEmbedSource? _spotify;

  /// Importing needs a repository that can load provider collections.
  bool get canImportPlaylists => repository is ProviderCollectionRepository;

  String _createImportedPlaylist(
      String title, List<Song> songs, PlaylistSource source) {
    final name = library.availablePlaylistName(title);
    library.createPlaylist(name);
    catalog.register(songs);
    library.addPlaylistTracks(name, songs);
    library.setPlaylistDescription(
        name,
        switch (source.kind) {
          'youtubeAlbum' => 'Imported from a YouTube Music album.',
          'youtubePlaylist' => 'Imported from YouTube.',
          'spotifyPlaylist' || 'spotifyAlbum' => 'Imported from Spotify.',
          _ => 'Imported from a song list.',
        });
    library.setPlaylistSource(name, source);
    // The newest playlist seeds related music, so its vibe fills in soon.
    if (!offline) unawaited(_warmRelatedTracks());
    return name;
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
  int addPlaylistTracks(String name, Iterable<Song> songs) {
    catalog.register(songs.toList());
    return library.addPlaylistTracks(name, songs);
  }

  void removePlaylistTracks(String name, Iterable<String> ids) =>
      library.removePlaylistTracks(name, ids);
  void insertPlaylistTrack(String name, Song song, int index) =>
      library.insertPlaylistTrack(name, song, index);
  void reorderPlaylistTrack(String name, int from, int to) =>
      library.reorderPlaylistTrack(name, from, to);
  void setPlaylistDescription(String name, String text) =>
      library.setPlaylistDescription(name, text);
  void setPlaylistCover(String name, String? songId) =>
      library.setPlaylistCover(name, songId);
  PlaylistMeta playlistMeta(String name) => library.metaFor(name);
  void unlikeMany(Iterable<String> ids) => library.unlikeMany(ids);

  /// Creates an editable local playlist from [songs] (for example a provider
  /// playlist or album). The name gets a numeric suffix if already taken.
  /// Returns the final playlist name.
  String copyToPlaylist(String title, Iterable<Song> songs) {
    final base = title.trim().isEmpty ? 'Playlist' : title.trim();
    var name = base, n = 1;
    while (playlists.any((p) => p.toLowerCase() == name.toLowerCase())) {
      n++;
      name = '$base ($n)';
    }
    library.createPlaylist(name);
    addPlaylistTracks(name, songs);
    return name;
  }

  /// Everything the library holds, as JSON text the listener can keep. Plays,
  /// taste history and the Home cache are not included.
  String exportLibrary() => jsonEncode(_libraryBackup());

  static Song? _tryParseSong(Map row) {
    try {
      return Song.fromJson(Map<String, dynamic>.from(row));
    } catch (_) {
      return null;
    }
  }

  /// Android 13+ hides download progress without the notification
  /// permission. It is asked once, when the first download starts, where the
  /// reason is plain; playback controls show either way.
  bool _notificationsAsked = false;
  Future<void> _askForDownloadNotifications() async {
    if (_notificationsAsked || !AppPermissions.available) return;
    _notificationsAsked = true;
    if (persist) unawaited(save());
    if (await AppPermissions.notificationStatus() == 'denied') {
      await AppPermissions.requestNotifications();
    }
  }

  /// A one-time hint on Home that points new listeners to Explore.
  bool get showExploreHint => _exploreHintPending;
  bool _exploreHintPending = false;

  void dismissExploreHint() {
    if (!_exploreHintPending) return;
    _exploreHintPending = false;
    if (persist) unawaited(save());
  }

  /// Runs onboarding again with the current picks pre-selected.
  void replayIntro() => intro.replay(songs: tasteSeeds, artists: [
        for (final item in savedCollections)
          if (item.kind == 'Artist' && item.providerId.isNotEmpty)
            SearchHit(
                kind: 'artist',
                id: item.providerId,
                title: item.title,
                artworkUrl: item.artworkUrl)
      ]);

  /// When a backup was last copied or saved; null if never.
  DateTime? get lastBackupAt => _lastBackupAt;
  DateTime? _lastBackupAt;

  void markBackedUp() {
    _lastBackupAt = _clock();
    if (persist) unawaited(save());
  }

  /// Library backups this build reads: its own, and those written before the
  /// app was renamed from Stillwave, so a library carries over to ARIA.
  static const _backupFormats = {'aria-library', 'stillwave-library'};

  /// What a backup holds, read without changing anything. Null when [text]
  /// is not a ARIA backup.
  static ({
    DateTime? exportedAt,
    int likes,
    int playlists,
    int saved,
    int hidden
  })? previewBackup(String text) {
    try {
      final decoded = jsonDecode(text);
      if (decoded is! Map ||
          !_backupFormats.contains(decoded['format']) ||
          decoded['version'] is! int ||
          (decoded['version'] as int) > 1) {
        return null;
      }
      int count(Object? value) => value is List
          ? value.length
          : value is Map
              ? value.length
              : 0;
      return (
        exportedAt: DateTime.tryParse('${decoded['exportedAt']}'),
        likes: count(decoded['likes']),
        playlists: count(decoded['playlists']),
        saved: count(decoded['savedCollections']),
        hidden: count(decoded['hiddenTracks']) + count(decoded['hiddenArtists']),
      );
    } catch (_) {
      return null;
    }
  }

  Map<String, Object?> _libraryBackup() {
    final ids = <String>{
      ...likes,
      ...playlistTracks.values.expand((ids) => ids),
    };
    return {
      'format': 'aria-library',
      'version': 1,
      'exportedAt': _clock().toIso8601String(),
      'likes': likes.toList(),
      'playlists': [
        for (final name in playlists)
          {
            'name': name,
            'id': playlistIds[name],
            'tracks': playlistTracks[name] ?? const <String>[],
            ...library.metaFor(name).toJson(),
          }
      ],
      'savedCollections':
          savedCollections.map((collection) => collection.toJson()).toList(),
      'hiddenTracks': library.state.hiddenTracks,
      'hiddenArtists': library.state.hiddenArtists,
      'songs': [
        for (final song in resolveIds(ids))
          if (song.isStream) song.toJson()
      ],
    };
  }

  /// Merges a backup into the library; nothing is removed or replaced.
  /// Returns a summary, or null when [text] is not a ARIA backup.
  LibraryImportResult? importLibrary(String text) {
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } catch (_) {
      return null;
    }
    if (decoded is! Map ||
        !_backupFormats.contains(decoded['format']) ||
        decoded['version'] is! int ||
        (decoded['version'] as int) > 1) {
      return null;
    }
    final songsJson = (decoded['songs'] as List? ?? const [])
        .whereType<Map>()
        .map((row) {
          try {
            return Song.fromJson(Map<String, dynamic>.from(row));
          } catch (_) {
            return null;
          }
        })
        .whereType<Song>()
        .toList();
    catalog.register(songsJson);
    var likesAdded = 0, playlistsAdded = 0, tracksAdded = 0, savedAdded = 0;
    for (final id in (decoded['likes'] as List? ?? const []).whereType<String>()) {
      final song = catalog.lookup(id);
      if (song != null && !likes.contains(id)) {
        library.like(song);
        likesAdded++;
      }
    }
    for (final row in (decoded['playlists'] as List? ?? const []).whereType<Map>()) {
      final name = row['name']?.toString().trim() ?? '';
      if (name.isEmpty) continue;
      final ids = (row['tracks'] as List? ?? const []).whereType<String>();
      final existing = playlists.any((p) => p.toLowerCase() == name.toLowerCase());
      final target = existing
          ? playlists.firstWhere((p) => p.toLowerCase() == name.toLowerCase())
          : name;
      if (!existing) {
        library.createPlaylist(name);
        playlistsAdded++;
        final description = row['description']?.toString() ?? '';
        if (description.isNotEmpty) library.setPlaylistDescription(name, description);
        final cover = row['cover']?.toString();
        if (cover != null) library.setPlaylistCover(name, cover);
      }
      tracksAdded += library.addPlaylistTracks(
          target, ids.map(catalog.lookup).whereType<Song>());
    }
    for (final row in (decoded['savedCollections'] as List? ?? const []).whereType<Map>()) {
      final item = SavedCollection.fromJson(Map<String, dynamic>.from(row));
      if (item.providerId.isEmpty || item.title.isEmpty) continue;
      if (!library.hasSavedCollection(item.kind, item.providerId)) {
        library.saveCollection(item);
        savedAdded++;
      }
    }
    for (final entry in ((decoded['hiddenTracks'] as Map?) ?? const {}).entries) {
      if (!library.state.hiddenTracks.containsKey(entry.key.toString())) {
        library.restoreHiddenTrack(entry.key.toString(), entry.value.toString());
      }
    }
    for (final entry in ((decoded['hiddenArtists'] as Map?) ?? const {}).entries) {
      if (!library.state.hiddenArtists.containsKey(entry.key.toString())) {
        library.restoreHiddenArtist(entry.key.toString(), entry.value.toString());
      }
    }
    _relatedVersion++;
    return LibraryImportResult(
        likes: likesAdded,
        playlists: playlistsAdded,
        tracks: tracksAdded,
        saved: savedAdded);
  }
  List<Song> tracksForPlaylist(String name) =>
      resolveIds(playlistTracks[name] ?? []);
  void download(Song song) {
    catalog.register([song]);
    final starting = !downloads.state.progress.containsKey(song.id) &&
        !downloads.state.files.containsKey(song.id);
    if (starting) unawaited(_askForDownloadNotifications());
    final remote = repository;
    unawaited(downloads.toggle(
        song,
        _downloadChain ??
            (remote is YoutubeMusicRepository
                ? _YoutubeDownloadResolver(remote)
                : remote is PlaybackResolver ? remote as PlaybackResolver : null),
        wifiOnly));
  }

  void setTheme(ThemeMode value) => preferences.setTheme(value);
  void setDynamicTheme(bool value) => preferences.setDynamicTheme(value);
  void setOffline(bool value) {
    preferences.setOffline(value);
    if (value) unawaited(homeChips.select(null));
    if (value && repository.isOnline) playback.fail();
    if (!value && repository.isOnline) unawaited(refreshHome());
    search.query(search.state.query);
  }

  void setQuality(bool value) {
    preferences.setQuality(value);
    _applyStreamQuality();
  }

  void setStreamQuality(StreamQuality value) {
    preferences.setStreamQuality(value);
    _applyStreamQuality();
  }

  /// Pushes the quality choice to the repository. Auto asks the engine about
  /// a metered connection at each resolve; engines that can't tell get high.
  void _applyStreamQuality() {
    final repo = repository;
    if (repo is! YoutubeMusicRepository) return;
    final mode = Features.current.has(Feature.audioQuality)
        ? streamQuality
        : (quality ? StreamQuality.high : StreamQuality.dataSaver);
    repo.highQuality = mode != StreamQuality.dataSaver;
    final engine = _engine;
    repo.meteredCheck = mode == StreamQuality.auto &&
            engine is NetworkAwareAudioEngine
        ? engine.isMetered
        : null;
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
  static Map<String, Object?> _hitJson(SearchHit hit) => {
        'kind': hit.kind,
        'id': hit.id,
        'title': hit.title,
        'subtitle': hit.subtitle,
        'artworkUrl': hit.artworkUrl,
      };

  static const maxPersistedCatalog = 600;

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
        .take(maxPersistedCatalog)
        .toList()
        .reversed;
    final keep = {...recentOthers.map((s) => s.id)};
    return [
      ...streamed
          .where((s) => referenced.contains(s.id) || keep.contains(s.id)),
      ...local,
    ];
  }

  Map<String, Object> get _payload => {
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
        'relatedFetchedAt': _relatedFetchedAt,
        'relatedExtras': {
          for (final id in {
            ..._relatedArtistsBySeed.keys,
            ..._relatedCollectionsBySeed.keys
          })
            id: {
              'artists': [
                for (final hit in _relatedArtistsBySeed[id] ?? const <SearchHit>[])
                  _hitJson(hit)
              ],
              'collections': [
                for (final hit
                    in _relatedCollectionsBySeed[id] ?? const <SearchHit>[])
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
        'relatedTracks': _relatedTracksBySeed.map((seed, tracks) =>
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
  Future<void> save() {
    _saveTimer?.cancel();
    final value = jsonEncode(_payload);
    _writes = _writes.catchError((Object _) {}).then((_) => _settingsStore.write(value));
    return _writes;
  }

  Future<void> restore() async {
    _restoring = true;
    try {
      final raw = await _settingsStore.read();
      if (raw == null || _closed) return;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      catalog.register((data['catalog'] as List? ?? [])
          .map((e) => Song.fromJson(Map<String, dynamic>.from(e as Map))));
      final seed = data['tasteSeed'];
      if (seed is Map) {
        _tasteSeed = Song.fromJson(Map<String, dynamic>.from(seed));
        catalog.register([tasteSeed!]);
      }
      _extraSeeds = [
        for (final row in (data['tasteSeeds'] as List? ?? const []).whereType<Map>())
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
      final related = data['relatedTracks'] as Map? ?? const {};
      for (final entry in related.entries) {
        final tracks = (entry.value as List? ?? const [])
            .map((e) => Song.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        if (tracks.isEmpty) continue;
        _relatedTracksBySeed[entry.key.toString()] = tracks;
        catalog.register(tracks);
      }
      final fetched = data['relatedFetchedAt'];
      if (fetched is Map) {
        for (final entry in fetched.entries) {
          if (entry.value is num) {
            _relatedFetchedAt[entry.key.toString()] =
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
            _relatedArtistsBySeed[entry.key.toString()] = artists;
          }
          if (collections.isNotEmpty) {
            _relatedCollectionsBySeed[entry.key.toString()] = collections;
          }
        }
      }
      homeChips.restore(data);
      _homeLearning.restore(data['homeLearning']);
      final radios = data['radioLists'];
      if (radios is Map) {
        for (final entry in radios.entries) {
          if (entry.value is List) {
            _radioBySeed[entry.key.toString()] = List<String>.from(
                (entry.value as List).whereType<String>().take(maxRadioSongs));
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
      _applyEngineEqualizer();
      search.restore(data, lookup: catalog.lookup);
      playback.restore(data);
      explore.restore(data);
      final backedUp = data['lastBackupAt'];
      if (backedUp is int) {
        _lastBackupAt = DateTime.fromMillisecondsSinceEpoch(backedUp);
      }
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
    _updateTimer?.cancel();
    await _widgetSync?.close();
    // Stop periodic callbacks synchronously before awaiting stream teardown.
    playback.stopClock();
    // Clearing the Discord profile is best effort; quitting closes the pipe,
    // which clears it too.
    unawaited(_discordSync?.close());
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    if (persist) await save();
    await sleepTimer.close();
    await autoplay.close();
    await playback.close();
    await library.close();
    await localLibrary.close();
    await downloads.close();
    await preferences.close();
    await equalizer.close();
    await search.close();
    await navigation.close();
    await libraryBrowse.close();
    await _playlistImport?.close();
    _spotify?.close();
    await intro.close();
    await explore.close();
    await updates?.close();
    await providers.close();
    await lyricsTiming.close();
    await homeChips.close();
    await catalog.close();
    final engine = _engine;
    if (engine != null) await engine.dispose();
    repository.close();
  }

  void dispose() => unawaited(close());

  /// Runs when the app is asked to quit, before the Dart isolate goes away.
  /// Saves, then releases the audio engines: libmpv calls back into Dart from
  /// its own threads, and a handle still running at isolate shutdown aborts
  /// the process (docs/MACOS.md log 12). Bounded, so a stuck engine can
  /// never hold the quit.
  Future<void> prepareExit(
      {Duration limit = const Duration(seconds: 2)}) async {
    _saveTimer?.cancel();
    playback.stopClock();
    Future<void> quiet(Future<void> Function() step) async {
      try {
        await step();
      } catch (_) {}
    }

    final engine = _engine;
    await Future.wait([
      if (persist) quiet(save),
      quiet(explore.releasePreview),
      if (engine != null) quiet(engine.dispose),
    ]).timeout(limit, onTimeout: () => const []);
  }
}

/// Explore's view of the session: taste, hidden lists, playback hooks.
class _SessionExploreHost implements ExploreHost {
  _SessionExploreHost(this.s);
  final MusicSession s;

  @override
  ListeningProfile tasteProfile() => s._listeningProfile(s._clock());

  @override
  Set<String> get hiddenTrackIds => s.library.state.hiddenTracks.keys.toSet();

  @override
  Set<String> get hiddenArtistKeys =>
      s.library.state.hiddenArtists.keys.toSet();

  @override
  Set<String> get knownTrackIds =>
      {...s.playCounts.keys, ...s.likes, ...s.recentlyPlayed};

  @override
  List<SavedCollection> get followedArtists => [
        for (final item in s.savedCollections)
          if (item.kind == 'Artist' && item.providerId.isNotEmpty) item
      ];

  @override
  List<(Song, double)> tasteSeeds() {
    final profile = tasteProfile();
    final ids = <String>[
      ...profile.rankedTrackIds().take(20),
      ...s.likes.take(20),
      for (final seed in s.tasteSeeds) seed.id,
    ];
    final seen = <String>{};
    final seeds = <(Song, double)>[];
    var top = 0.0;
    for (final id in ids) {
      if (!seen.add(id)) continue;
      final song = s.catalog.lookup(id);
      if (song == null || (s.repository.isOnline && !song.isStream)) continue;
      final score = max(profile.trackScore(id), 0.0);
      top = max(top, score);
      seeds.add((song, score));
    }
    return [
      for (final (song, score) in seeds)
        (song, top <= 0 ? .5 : (score / top).clamp(.1, 1.0))
    ];
  }

  @override
  bool get isOffline => s.offline;

  @override
  Future<AudioSourceCandidate?> resolvePreview(Song song) async {
    final repository = s.repository;
    if (!repository.isOnline) {
      return AudioSourceCandidate(
          uri: Uri.parse('demo://${song.id}'),
          container: 'demo',
          codec: 'demo',
          bitrate: 0);
    }
    if (repository is! PlaybackResolver) return null;
    final sources = await (repository as PlaybackResolver).resolve(song);
    return sources.isEmpty ? null : sources.first;
  }

  @override
  Future<Duration?> hookFor(Song song) async {
    final videoId = song.videoId;
    if (videoId != null) {
      try {
        final hook = await CatalogPlatform.hook(videoId);
        if (hook != null) return hook;
      } catch (_) {}
    }
    if (!s.repository.isOnline) return null;
    final lyrics = await s._exploreLyrics.forSong(song);
    if (lyrics == null || !lyrics.synced) return null;
    return ExploreEngine.chorusStart(
        [for (final line in lyrics.lines) (at: line.at, text: line.text)],
        durationSeconds: song.duration);
  }

  @override
  void recordExploreListen(
          Song song, int listenedMs, ListeningOutcome outcome) =>
      s.playback.recordListening(ListeningEvent(
          songId: song.id,
          artistKey: homeArtistKey(song),
          startedAt: s._clock().millisecondsSinceEpoch - listenedMs,
          listenedMs: listenedMs,
          durationMs: song.duration * 1000,
          outcome: outcome,
          explore: true));

  @override
  bool get mainPlaying => s.playing;

  @override
  void pauseMainPlayback() {
    if (s.playing) s.toggle();
  }
}

