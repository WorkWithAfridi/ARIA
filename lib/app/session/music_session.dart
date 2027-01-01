part of '../app.dart';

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
      SettingsStore learningStore =
          const SharedPreferencesSettingsStore('aria.learning'),
      DateTime Function()? clock})
      : _persistence = SessionPersistence(settingsStore),
        _learningPersistence = SessionPersistence(learningStore),
        _clock = clock ?? DateTime.now {
    catalog = CatalogViewModel(repository);
    _related = RelatedTrackCache(
      repository,
      canLoad: () => !_closed && !offline,
      clock: _clock,
      register: catalog.register,
      onChange: () => _relatedVersion++,
      refreshAge: relatedRefreshAge,
      maxSeeds: maxRelatedSeeds,
    );
    downloads = DownloadsViewModel(downloadGateway ??
        ChannelDownloadsGateway(Features.current.has(Feature.desktopDownloads)
            ? DesktopDownloads()
            : Features.current.has(Feature.containerDownloads)
                ? IosDownloads()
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
    _engineBindings = PlaybackEngineBindings(audioEngine);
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
        relatedFor: relatedTracksFor,
        register: catalog.register,
        listener: _queueListener,
        seedDoubt: _resemblesSkips,
        extraLists: _localCandidates,
        fallbackSeeds: _fallbackSeeds,
        likes: () => likes,
        lookup: catalog.lookup,
        cachedRadio: _cachedRadio,
        onPage: _rememberRadioPage,
        onPlan: _onPlanned,
        clock: _clock);
    playback.pickerOf = autoplay.sourceFor;
    sleepTimer = SleepTimerViewModel(playback, clock: _clock);
    playback.onQueueLow = () {
      if (!_closed && !_restoring) unawaited(autoplay.request());
    };
    TransportAvailability transportFor(PlaybackState state) => (
          canNext: state.queue.length > 1 || state.autoplay && repository.isOnline,
          canPrevious: state.queue.isNotEmpty,
        );
    _engineBindings.bind(
      initialEqualizer: equalizer.state.settings,
      equalizerSettings: equalizer.stream.map((state) => state.settings),
      onEqualizerStatus: equalizer.setProcessingStatus,
      onOutput: equalizer.setOutput,
      initialTransport: transportFor(playback.state),
      transportAvailability: playback.stream.map(transportFor),
      onRemoteCommand: (command) {
        if (!_closed) {
          playback.next(command == RemoteTransportCommand.next ? 1 : -1);
        }
      },
    );
    _subscriptions.add(playback.stream.listen((state) {
      _learnFromEvents(state);
      _watchSound(state);
      if (state.playing && state.current.id != _lastRelatedSeedId) {
        _lastRelatedSeedId = state.current.id;
        unawaited(_related.learn(state.current));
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
        listener: (landed) => _listenerModel.view(_learning.ranker,
            session: tasteModel.centroid({for (final s in landed) s.id: 1})),
        learning: _learning,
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
    if (Features.current.showsInstallApp) {
      install = InstallViewModel(
          store: const SharedPreferencesSettingsStore('aria.installHint'),
          releasePage: releasePageUrl,
          openUrl: DesktopPlatform.instance.openUrl);
    }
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
    _subscriptions.add(library.stream
        .map((state) =>
            (state.likes, state.hiddenTracks.length, state.hiddenArtists.length))
        .distinct()
        .listen((_) {
      if (!_restoring && !_closed) autoplay.refresh();
    }));
    if (persist) {
      for (final stream in <Stream<Object?>>[
        playback.stream,
        library.stream,
        downloads.stream
            .map((state) => (state.files, state.format))
            .distinct((previous, current) =>
                previous.$2 == current.$2 &&
                mapEquals(previous.$1, current.$1)),
        preferences.stream,
        equalizer.stream,
        search.stream
            .map((state) => (state.history, state.recentItems))
            .distinct((previous, current) =>
                listEquals(previous.$1, current.$1) &&
                listEquals(previous.$2, current.$2)),
        libraryBrowse.stream
            .map((v) => (v.filter, v.sort, v.listLayout))
            .distinct(),
        catalog.stream,
        explore.stream,
        autoplay.stream.map((state) => state.mix).distinct(),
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
          _persistence.schedule(() => _sessionSnapshot);
          _learningPersistence.schedule(() => _learningSnapshot);
        }));
      }
    }
  }
  final bool persist;
  final SessionPersistence _persistence;

  /// What ranking learned, under its own key: it changes with every listen
  /// and can always be rebuilt, unlike the library.
  final SessionPersistence _learningPersistence;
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
  late final PlaybackEngineBindings _engineBindings;

  factory MusicSession.live(
      {bool persist = true,
      IntroStore introStore = const SharedPreferencesIntroStore()}) {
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
      introStore: introStore,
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

  /// "Install app"; only in a browser.
  InstallViewModel? install;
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
  static const maxWarmedSeeds = 10;
  static const maxRelatedSeeds = 30;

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

  /// Radios fetched lately, by seed: candidates for the next queue and
  /// "goes together" evidence for the taste model. Bounded and saved.
  final Map<String, ({int at, List<String> ids})> _radioLists = {};
  int _radioVersion = 0;
  static const maxRadioSeeds = 48, maxRadioSongs = 50;

  /// The ranker every surface shares, and what it waits to hear back about
  /// (docs/RECOMMENDER.md §5.5).
  final RecLearning _learning = RecLearning();
  RecLearning get learning => _learning;
  List<ListeningEvent>? _learnedEvents;

  /// The listener's tastes as last grouped; keeps names and ids stable.
  List<Taste> _tastes = const [];
  int _tasteEdits = 0;
  final SoundLibrary _sounds = SoundLibrary();

  /// Experiment: order autoplay by how songs sound (off by default).
  final ValueNotifier<bool> soundOrder = ValueNotifier(false);
  Timer? _soundTimer;
  String? _soundKey;
  _ListenerModel? _listenerCache;
  List<Object?>? _listenerKey;

  /// A playlist's vibe that the current queue follows ([playVibe]).
  ({String source, List<String> songs})? _vibe;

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
    _vibe = vibe == null ? null : (source: playlist, songs: [...inside]);
    catalog.register(queue);
    autoplay.reset();
    playback.startContext(queue,
        start: queue.first,
        source: QueueSource(vibeSourceKind, playlist),
        shuffled: false);
    return true;
  }

  TasteModel _tasteModel = TasteModel.empty;
  List<Object?>? _tasteKey;
  int _tasteVersion = 0;

  /// One training at a time: songs, radios and related lists often arrive
  /// together, and the last state is the one that counts.
  bool _tasteTraining = false;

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
    if (_tasteTraining) return _tasteModel;
    _tasteKey = key;
    final input = TasteModel.input(
      events: playback.state.events,
      playlists: library.state.playlistTracks.values,
      related: {
        for (final entry in _radioLists.entries) entry.key: entry.value.ids,
        for (final entry in _related.tracks.entries)
          entry.key: [for (final song in entry.value) song.id]
      },
    );
    if (!repository.isOnline) {
      _tasteModel = TasteModel.train(input);
      _tasteVersion++;
    } else {
      _tasteTraining = true;
      unawaited(compute(trainTasteVectors, input).then((vectors) {
        _tasteTraining = false;
        if (_closed) return;
        // Still no evidence: nothing for Home to re-rank.
        if (vectors.isEmpty && _tasteModel.isEmpty) return;
        _tasteModel = TasteModel.fromVectors(vectors);
        _tasteVersion++;
        // Re-emit the catalog so Home re-ranks with the new model.
        catalog.refreshProjections();
        // The queue's direction is measured with the same model. This also
        // trains again when something arrived in the meantime.
        autoplay.refresh();
        tasteModel;
      }).catchError((Object _) {
        _tasteTraining = false;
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
      _learning.ranker.updates,
      _tasteEdits,
      _radioVersion,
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
      _learning.show(feed.impressions, now.millisecondsSinceEpoch);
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

  late final Future<void> ready;
  final List<StreamSubscription<Object?>> _subscriptions = [];
  bool _closed = false, _restoring = false;
  String? _lastRelatedSeedId;
  late final RelatedTrackCache _related;
  int _relatedVersion = 0;

  List<Song> relatedTracksFor(Song song) =>
      _related.tracks[song.id] ?? const [];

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
  InterfaceMode get interfaceMode => preferences.state.interfaceMode;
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

  Future<void> refreshHome() => _refreshHome();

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
    if (likes.contains(song.id)) unawaited(_related.learn(song));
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
  String exportLibrary() => LibraryBackupCodec.encode(_libraryBackup(), _clock());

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

  /// Reads a backup summary without changing the listener's library.
  static LibraryBackupPreview? previewBackup(String text) =>
      LibraryBackupCodec.preview(text);

  /// Merges a valid backup without replacing existing library entries.
  LibraryImportResult? importLibrary(String text) => _mergeLibraryBackup(text);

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
        remote is YoutubeMusicRepository
            ? _YoutubeDownloadResolver(remote, _downloadChain)
            : _downloadChain ??
                (remote is PlaybackResolver ? remote as PlaybackResolver : null),
        wifiOnly));
  }

  void setTheme(ThemeMode value) => preferences.setTheme(value);
  void setDynamicTheme(bool value) => preferences.setDynamicTheme(value);
  void setInterfaceMode(InterfaceMode value) =>
      preferences.setInterfaceMode(value);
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
  static const maxPersistedCatalog = 600;

  Future<void> save() async {
    final learning =
        _learningPersistence.save(_learningSnapshot).catchError((Object _) {});
    await _persistence.save(_sessionSnapshot);
    await learning;
  }

  Future<void> restore() => _restoreSnapshot();

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _persistence.cancelScheduled();
    _learningPersistence.cancelScheduled();
    _soundTimer?.cancel();
    _updateTimer?.cancel();
    await _widgetSync?.close();
    // Stop periodic callbacks synchronously before awaiting stream teardown.
    playback.stopClock();
    // Clearing the Discord profile is best effort; quitting closes the pipe,
    // which clears it too.
    unawaited(_discordSync?.close());
    await _engineBindings.close();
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
    await install?.close();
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
    _persistence.cancelScheduled();
    _learningPersistence.cancelScheduled();
    _soundTimer?.cancel();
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
