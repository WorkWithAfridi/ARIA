// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:convert';
// Only provider_transport.dart starts a process with it; never read the
// platform from it (test/platform_guard_test.dart enforces that).
import 'dart:io' as io;
import 'dart:math';
import 'dart:typed_data' show BytesBuilder;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:cryptography/cryptography.dart' as cryptography;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart'
    show CustomSemanticsAction, SemanticsBinding, SemanticsHandle;
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart' as ja;
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'package:material_color_utilities/quantize/quantizer_celebi.dart';
import 'package:material_color_utilities/score/score.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:qr/qr.dart';
import 'package:media_kit/media_kit.dart' as mk;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart' as yt;

import '../core/platform/features.dart';
import '../data/datasources/phone_relay.dart';
import '../data/datasources/preferences_stores.dart';
import '../data/datasources/tv_device.dart';
import '../data/datasources/web_core_bridge.dart';
import '../domain/domain.dart';
import '../presentation/desktop/desktop_controller.dart';
import '../presentation/tv/tv_layout.dart';
import '../presentation/viewmodels/autoplay_view_model.dart';
import '../presentation/viewmodels/catalog_view_model.dart';
import '../presentation/viewmodels/downloads_view_model.dart';
import '../presentation/viewmodels/embed_view_model.dart';
import '../presentation/viewmodels/home_chip_view_model.dart';
import '../presentation/viewmodels/install_view_model.dart';
import '../presentation/viewmodels/intro_view_model.dart';
import '../presentation/viewmodels/library_browse_view_model.dart';
import '../presentation/viewmodels/library_view_model.dart';
import '../presentation/viewmodels/local_library_view_model.dart';
import '../presentation/viewmodels/playback_view_model.dart';
import '../presentation/viewmodels/providers_view_model.dart';
import '../presentation/viewmodels/search_view_model.dart';
import '../presentation/viewmodels/sleep_timer_view_model.dart';
import 'contracts/downloads_gateway.dart';
import 'contracts/settings_store.dart';
import 'embed/embed_protocol.dart';
import 'playback/local_playback_resolver.dart';
import 'playback/playback_engine_bindings.dart';
import 'playback/provider_chain.dart';
import 'playback/streaming_controller.dart';
import 'recommend/recommend.dart';
import 'session/library_backup_codec.dart';
import 'session/listening_profile.dart';
import 'session/related_track_cache.dart';
import 'session/session_persistence.dart';

export '../core/platform/features.dart';
export '../domain/domain.dart';
export '../presentation/desktop/desktop_controller.dart';
export '../presentation/tv/tv_layout.dart';
export '../presentation/viewmodels/autoplay_view_model.dart';
export '../presentation/viewmodels/catalog_view_model.dart';
export '../presentation/viewmodels/downloads_view_model.dart';
export '../presentation/viewmodels/embed_view_model.dart';
export '../presentation/viewmodels/home_chip_view_model.dart';
export '../presentation/viewmodels/install_view_model.dart';
export '../presentation/viewmodels/intro_view_model.dart';
export '../presentation/viewmodels/library_browse_view_model.dart';
export '../presentation/viewmodels/library_view_model.dart';
export '../presentation/viewmodels/local_library_view_model.dart';
export '../presentation/viewmodels/playback_view_model.dart';
export '../presentation/viewmodels/providers_view_model.dart';
export '../presentation/viewmodels/search_view_model.dart';
export '../presentation/viewmodels/sleep_timer_view_model.dart';
export 'contracts/downloads_gateway.dart';
export 'contracts/settings_store.dart';
export 'embed/embed_protocol.dart';
export 'playback/local_playback_resolver.dart';
export 'playback/provider_chain.dart';
export 'playback/streaming_controller.dart';
export 'recommend/recommend.dart';
export 'session/listening_profile.dart';

part '../core/motion/app_motion.dart';
part '../core/theme/app_theme.dart';
part '../core/theme/desktop_tokens.dart';
part '../core/theme/studio_tokens.dart';
part '../data/audio/just_audio_engine.dart';
part '../data/audio/af_chain.dart';
part '../data/audio/mpv_audio_engine.dart';
part '../data/audio/mpv_web_stub.dart';
part '../data/audio/native_media3_audio_engine.dart';
part '../data/audio/preview_engines.dart';
part '../data/datasources/desktop_downloads.dart';
part '../data/datasources/downloads_gateway.dart';
part '../data/repositories/lyrics_repository.dart';
part '../data/repositories/autoeq_repository.dart';
part '../data/datasources/catalog_platform.dart';
part '../data/datasources/backup_files.dart';
part '../data/datasources/permissions_platform.dart';
part '../data/datasources/audio_tags.dart';
part '../data/datasources/local_library_platform.dart';
part '../data/datasources/local_folders.dart';
part '../data/datasources/release_feed.dart';
part '../data/datasources/discord_ipc.dart';
part '../data/datasources/spotify_embed.dart';
part '../data/datasources/update_platform.dart';
part '../data/datasources/provider_transport.dart';
part '../data/datasources/desktop_platform.dart';
part '../data/datasources/widget_platform.dart';
part '../data/datasources/youtube_music_discovery.dart';
part '../data/providers/matching_providers.dart';
part '../data/providers/youtube_providers.dart';
part '../data/repositories/mock_music_repository.dart';
part '../data/repositories/youtube_music_repository.dart';
part '../presentation/viewmodels/equalizer_view_model.dart';
part '../presentation/viewmodels/explore_view_model.dart';
part '../presentation/viewmodels/generated_playlist_view_model.dart';
part '../presentation/viewmodels/navigation_view_model.dart';
part '../presentation/viewmodels/playlist_form_view_model.dart';
part '../presentation/viewmodels/playlist_import_view_model.dart';
part '../presentation/viewmodels/preferences_view_model.dart';
part '../presentation/viewmodels/lyrics_timing_view_model.dart';
part '../presentation/viewmodels/track_theme_view_model.dart';
part '../presentation/viewmodels/update_view_model.dart';
part '../presentation/desktop/adaptive_modal.dart';
part '../presentation/tv/tv_focus.dart';
part '../presentation/tv/tv_collection.dart';
part '../presentation/tv/tv_equalizer.dart';
part '../presentation/tv/tv_explore.dart';
part '../presentation/tv/tv_home.dart';
part '../presentation/tv/tv_intro.dart';
part '../presentation/tv/tv_library.dart';
part '../presentation/tv/tv_player.dart';
part '../presentation/tv/tv_search.dart';
part '../presentation/tv/tv_send_from_phone.dart';
part '../presentation/tv/tv_settings.dart';
part '../presentation/tv/tv_shell.dart';
part '../presentation/tv/tv_widgets.dart';
part '../presentation/desktop/compact_shell.dart';
part '../presentation/desktop/desktop_pager.dart';
part '../presentation/desktop/desktop_shortcuts.dart';
part '../presentation/desktop/hover_widgets.dart';
part '../presentation/desktop/input_modality.dart';
part '../presentation/desktop/now_playing_bar.dart';
part '../presentation/desktop/now_playing_panel.dart';
part '../presentation/desktop/output_picker.dart';
part '../presentation/desktop/player_side_panel.dart';
part '../presentation/views/audio/audio_view.dart';
part '../presentation/views/audio/eq_editor.dart';
part '../presentation/views/audio/eq_desktop.dart';
part '../presentation/views/embed/embed_frame.dart';
part '../presentation/views/explore/explore_view.dart';
part '../presentation/views/home/home_view.dart';
part '../presentation/views/intro/intro_view.dart';
part '../presentation/views/library/library_view.dart';
part '../presentation/views/library/local_files_view.dart';
part '../presentation/views/library/playlist_import_dialog.dart';
part '../presentation/views/player/player_view.dart';
part '../presentation/views/search/search_view.dart';
part '../presentation/views/settings/settings_view.dart';
part '../presentation/views/settings/sources_view.dart';
part '../presentation/views/settings/taste_view.dart';
part '../presentation/views/settings/update_view.dart';
part '../presentation/widgets/app_dialog.dart';
part '../presentation/widgets/artist_picker.dart';
part '../presentation/widgets/collection_preview_grid.dart';
part '../presentation/widgets/common_widgets.dart';
part '../presentation/widgets/page_gutter.dart';
part '../presentation/widgets/session_scope.dart';
part 'session/discord_presence.dart';
part 'session/explore_engine.dart';
part 'session/explore_host.dart';
part 'session/explore_sources.dart';
part 'session/home_feed.dart';
part 'session/home_refresh.dart';
part 'session/library_backup.dart';
part 'session/library_feed.dart';
part 'session/music_session.dart';
part 'session/search_feed.dart';
part 'session/session_snapshot.dart';
part 'session/recommender.dart';
part 'session/widget_sync.dart';
part 'session/windows_integration.dart';

final desktopController = DesktopController(
    store: const SharedPreferencesSettingsStore('aria.desktop'));

/// Artwork is fetched once and reused across screens and app launches.
/// A bounded object count and expiry keep the cache from growing indefinitely.
final CacheManager artworkCacheManager = CacheManager(Config(
  'aria-artwork-v1',
  stalePeriod: const Duration(days: 21),
  maxNrOfCacheObjects: 180,
));

ImageProvider<Object> artworkImageProvider(String url) {
  // Covers of files on this device, saved by the platform.
  if (url.startsWith('file:')) return FileImage(io.File(Uri.parse(url).toFilePath()));
  return CachedNetworkImageProvider(url, cacheManager: artworkCacheManager);
}

/// Starts the native runtimes the enabled features need. Called by `main()`
/// outside demo mode, and by integration tests that build a live session.
void initializePlatformRuntime() {
  final features = Features.current;
  if (features.has(Feature.justAudioMediaKit)) {
    // The plugin only acts on the platform it is running on.
    JustAudioMediaKit.ensureInitialized(linux: true, windows: true);
  }
  installProviderSidecar();
  if (features.has(Feature.webCore)) {
    CatalogPlatform.useTransport(WebCoreTransport(callWebCore));
    installWebHost();
  }
  if (features.has(Feature.mediaKitRuntime) ||
      features.has(Feature.mpvEngine) ||
      features.has(Feature.pooledPreview)) {
    mk.MediaKit.ensureInitialized();
  }
}

Future<void> main([List<String> arguments = const []]) async {
  WidgetsFlutterBinding.ensureInitialized();
  // A TV is settled before anything reads the features (docs/TV.md §5.2).
  if (Features.shouldDetectTv) {
    final signals = await TvDeviceSignals.read();
    Features.configureDevice(tvDevice: signals.isTv);
    TvDeviceSignals.lowRamDevice = signals.lowRam;
  }
  // Keep decoded artwork from crowding the rest of the app on image-heavy feeds.
  // Low-RAM TVs and boxes keep fewer (docs/TV.md T5).
  final lowRam = TvDeviceSignals.lowRamDevice;
  PaintingBinding.instance.imageCache
    ..maximumSize = lowRam ? 90 : 180
    ..maximumSizeBytes = (lowRam ? 24 : 48) << 20;
  const demo = bool.fromEnvironment('ARIA_DEMO');
  if (!demo) {
    initializePlatformRuntime();
    DesktopPlatform.instance.setLaunchArguments(arguments);
  }
  // Null unless another page frames this one (docs/WEB_EMBED.md).
  final embed = openEmbedPort(
      parseEmbedOrigins(const String.fromEnvironment('ARIA_EMBED_ORIGINS')));
  final introStore = embed == null
      ? const SharedPreferencesIntroStore()
      : const EmbedIntroStore();
  runApp(AriaApp(
      session: demo
          ? MusicSession(introStore: introStore)
          : MusicSession.live(introStore: introStore),
      embed: embed));
}

/// The brand ink: the Android widget's seed when no artwork colour is known,
/// so widgets stay neutral (docs/design/DESIGN_DECISIONS.md D6).
const defaultThemeSeedColor = StudioPalette.brand;

class AriaApp extends StatefulWidget {
  const AriaApp({super.key, this.session, this.embed});
  final MusicSession? session;

  /// The page ARIA is framed in, when it is (docs/WEB_EMBED.md).
  final EmbedPort? embed;
  @override
  State<AriaApp> createState() => _AriaAppState();
}

class _AriaAppState extends State<AriaApp> {
  late final state = widget.session ?? MusicSession();
  late final trackTheme = TrackThemeViewModel(state.playback, state.preferences);
  late final EmbedViewModel? embed = widget.embed == null
      ? null
      : EmbedViewModel(
          port: widget.embed!,
          playback: state.playback,
          catalog: state.catalog,
          hasTrack: () => state.hasCurrent,
          pausePreview: () {
            if (state.explore.state.playing) {
              unawaited(state.explore.togglePlay());
            }
          });
  final _navigatorKey = GlobalKey<NavigatorState>();
  final _desktopHistory = _DesktopHistory();

  /// The remote key map, the app's remote keys and the focus debug overlay
  /// (docs/TV.md §5.3–§5.4): on a TV, or wherever the TV shell shows.
  Widget _tvFrame(BuildContext context, Widget child) {
    if (!Features.current.has(Feature.tvInput) && !TvLayout.of(context)) {
      return child;
    }
    final framed = TvFocusDebug(
        child: TvKeyMap(
            child: CallbackShortcuts(
                bindings: tvAppKeys(state, _navigatorKey), child: child)));
    return TvLayout.of(context) ? TvZoom(child: framed) : framed;
  }

  /// The embedding page's mini player and keys; nothing without one.
  Widget _embedFrame(Widget child) => embed == null
      ? child
      : EmbedFrame(
          s: state, embed: embed!, navigatorKey: _navigatorKey, child: child);

  /// Desktop keyboard control, state and Windows shell integration around the
  /// app. Each layer exists only when its feature is on.
  Widget _desktopFrame(Widget child) {
    final features = Features.current;
    var framed = child;
    if (features.has(Feature.desktopInput)) {
      framed = DesktopInputHost(
          onBack: () => unawaited(_navigatorKey.currentState?.maybePop()),
          onForward: _desktopHistory.forward,
          child: framed);
    }
    if (features.has(Feature.desktopShell)) {
      framed = DesktopHost(
          s: state,
          child: DesktopShortcuts(
              s: state, navigatorKey: _navigatorKey, child: framed));
    }
    if (features.has(Feature.systemMediaControls) ||
        features.has(Feature.trayPlayback) ||
        features.has(Feature.windowChrome)) {
      framed = WindowsIntegrationHost(s: state, child: framed);
    }
    if (features.has(Feature.nativeTitleBar)) {
      framed = MacTitleBand(child: framed);
    }
    return framed;
  }
  StreamSubscription<TrackThemeState>? _seedSubscription;
  AppLifecycleListener? _exit;
  @override
  void initState() {
    super.initState();
    final features = Features.current;
    if (features.has(Feature.mpvEngine) ||
        features.has(Feature.pooledPreview)) {
      // libmpv players must stop before the isolate does (docs/MACOS.md).
      _exit = AppLifecycleListener(onExitRequested: () async {
        await state.prepareExit();
        return ui.AppExitResponse.exit;
      });
    }
    state.setWidgetSeedColor(trackTheme.state.seedColor);
    _seedSubscription = trackTheme.stream.listen((palette) => state.setWidgetSeedColor(palette.seedColor));
    state.setWidgetOpenHandler((target) => unawaited(_openFromWidget(target)));
    if (embed != null) {
      // The side panel starts closed: a visitor sees songs, not an empty panel.
      if (features.has(Feature.desktopShell)) {
        unawaited(state.attachDesktop(dockable: false));
      }
      unawaited(_announceEmbed());
    }
  }

  /// Tells the framing page that the app shows.
  Future<void> _announceEmbed() async {
    await state.ready;
    var version = '';
    try {
      // Read over the network; the page should not wait on it.
      version = (await PackageInfo.fromPlatform()
              .timeout(const Duration(seconds: 2)))
          .version;
    } catch (_) {}
    await WidgetsBinding.instance.endOfFrame;
    embed?.ready(version);
  }

  /// Opens the place a home screen widget asked for. Waits for the first
  /// route, because a tap can launch the app cold.
  Future<void> _openFromWidget(String target) async {
    for (var i = 0; i < 60 && _navigatorKey.currentState?.overlay == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (!mounted) return;
    final navigator = _navigatorKey.currentState;
    final context = navigator?.overlay?.context;
    if (navigator == null || context == null || !context.mounted) return;
    navigator.popUntil((route) => route.isFirst);
    if (target == 'player') {
      if (state.hasCurrent) unawaited(openPlayer(context, state));
    } else if (target == 'search') {
      state.selectTab(NavigationViewModel.search);
    } else if (target == 'explore') {
      state.selectTab(NavigationViewModel.explore);
    } else if (target == 'settings') {
      openSettings(context, state);
    } else if (target == 'downloads') {
      openScreen(context, CollectionPage(s: state, title: 'Downloads', items: const [], kind: 'Downloads'));
    } else if (target.startsWith('playlist:')) {
      final name = target.substring('playlist:'.length);
      if (state.library.state.playlists.contains(name)) {
        openScreen(context, CollectionPage(s: state, title: name, items: state.tracksForPlaylist(name), kind: 'Playlist'));
      }
    } else if (target.startsWith('collection:')) {
      final id = target.substring('collection:'.length);
      for (final item in state.homeFeed.collections) {
        if (item.id == id) {
          openCollectionPreview(context, state, item);
          return;
        }
      }
    }
  }

  @override
  void dispose() {
    _exit?.dispose();
    unawaited(embed?.close());
    state.setWidgetOpenHandler(null);
    unawaited(_seedSubscription?.cancel());
    unawaited(trackTheme.close());
    state.dispose();
    super.dispose();
  }

  ThemeData _theme(
          Brightness brightness, Color? seed, bool ambience, bool touch) =>
      ariaTheme(brightness,
          seedColor: seed,
          ambience: ambience,
          pointer: Features.current.has(Feature.desktopInput),
          compact: DesktopTokens.enabled,
          touch: touch);

  @override
  Widget build(BuildContext context) => embed == null
      ? _app(null)
      : BlocBuilder<EmbedViewModel, EmbedState>(
          bloc: embed,
          buildWhen: (a, b) =>
              a.dark != b.dark || a.reducedMotion != b.reducedMotion,
          builder: (_, appearance) => _app(appearance));

  /// [appearance] is the embedding page's, and wins over the saved theme
  /// without changing it.
  Widget _app(EmbedState? appearance) => SessionScope(
      session: state,
      child: BlocBuilder<PreferencesViewModel, PreferencesState>(
          bloc: state.preferences,
          builder: (context, preferences) => BlocBuilder<TrackThemeViewModel, TrackThemeState>(
              bloc: trackTheme,
              builder: (context, palette) {
                // The palette is monochrome; the artwork colour only feeds
                // the ambient player and collection backdrops.
                final ambience = preferences.dynamicTheme;
                final seed = ambience ? palette.seedColor : null;
                return ValueListenableBuilder<bool>(
                    valueListenable: InputModality.instance.touchDriven,
                    builder: (context, touch, _) => MaterialApp(
                    navigatorKey: _navigatorKey,
                    navigatorObservers: [
                      if (Features.current.has(Feature.desktopInput))
                        _desktopHistory,
                    ],
                    debugShowCheckedModeBanner: false,
                    title: 'ARIA',
                    themeMode: switch (appearance?.dark) {
                      true => ThemeMode.dark,
                      false => ThemeMode.light,
                      null => preferences.theme,
                    },
                    theme: _theme(Brightness.light, seed, ambience, touch),
                    darkTheme: _theme(Brightness.dark, seed, ambience, touch),
                    themeAnimationDuration:
                        appearance?.reducedMotion == true || WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations ? Duration.zero : const Duration(milliseconds: StudioMotion.player),
                    themeAnimationCurve: StudioMotion.standard,
                    // docs/TV.md D1: which shell shows, for every screen.
                    builder: (context, child) => TvLayout.scope(
                        context: context,
                        mode: preferences.interfaceMode,
                        child: CallbackShortcuts(
                            bindings: {
                              primaryShortcut(LogicalKeyboardKey.space): state.toggle,
                              primaryShortcut(LogicalKeyboardKey.arrowRight): () => state.next(),
                              primaryShortcut(LogicalKeyboardKey.arrowLeft): () => state.next(-1)
                            },
                            child: Shortcuts(
                                shortcuts: const {SingleActivator(LogicalKeyboardKey.select): ActivateIntent()},
                                child: Builder(
                                    builder: (context) => _embedFrame(_tvFrame(
                                        context,
                                        FocusTraversalGroup(
                                            // TV: rows, columns and focus memory (docs/TV.md §5.3).
                                            policy: Features.current.has(Feature.tvInput) || TvLayout.of(context)
                                                ? TvTraversalPolicy()
                                                : null,
                                            child: _desktopFrame(DisplayFeatureSubScreen(child: child!))))))))),
                    home: EntryPage(s: state)));
              })));
}

class Shell extends StatelessWidget {
  const Shell({super.key, required this.state});
  final MusicSession state;
  @override
  Widget build(BuildContext context) {
    // docs/TV.md D1: the TV shell on a TV (or when asked), in landscape.
    if (TvLayout.of(context)) return TvShell(s: state);
    return _phoneShell(context);
  }

  Widget _phoneShell(BuildContext context) => SessionView(
      session: state,
      aspects: const [SessionAspect.navigation, SessionAspect.track],
      builder: (context) {
        final wide = MediaQuery.sizeOf(context).width >= 760;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: studioOverlayStyle(context),
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: Stack(
              fit: StackFit.expand,
              children: [
                // Drawn behind the safe area so it runs under the status bar.
                // The tabs sit on the monochrome canvas; only Explore is
                // a full-bleed artwork feed.
                state.tab == NavigationViewModel.explore
                    ? ExploreBackdrop(s: state)
                    : ColoredBox(color: context.studio.canvas),
                SafeArea(
                  child: _shellBody(context, state, wide),
                ),
              ],
            ),
          ),
        );
      });
}

/// The page area of the shell: navigation, the current tab, and on desktop the
/// now-playing bar and queue/lyrics panel. Without the desktop flag this is
/// the rail-or-bottom-bar arrangement the app always had.
Widget _shellBody(BuildContext context, MusicSession state, bool wide) {
  final desktop = Features.current.has(Feature.desktopShell);
  final tabs = AnimatedTabStack(
    index: state.tab,
    axis: desktop ? Axis.vertical : Axis.horizontal,
    children: [
      HomePage(s: state),
      SearchPage(s: state),
      LibraryPage(s: state),
      ExplorePage(s: state),
    ],
  );
  final page = Expanded(
    child: Column(
      children: [
        if (desktop && wide && _compact) DesktopTopBar(s: state),
        Expanded(
          child: desktop || wide
              ? tabs
              : MiniPlayerDock(
                  s: state,
                  hidden: state.tab == NavigationViewModel.explore,
                  child: tabs),
        ),
        if (desktop && !wide) NowPlayingBar.maybe(state, compact: true),
        if (!wide) AppNavigation(s: state),
      ],
    ),
  );
  final row = Row(
    children: [
      if (wide) AppNavigation(s: state, rail: true),
      page,
      if (desktop) DesktopPanelSlot(s: state),
    ],
  );
  if (!desktop) return row;
  final withPanel = Stack(fit: StackFit.expand, children: [
    row,
    DesktopPanelOverlay(s: state),
  ]);
  if (!wide) return withPanel;
  return Column(children: [
    Expanded(child: withPanel),
    NowPlayingBar.maybe(state, compact: false),
  ]);
}
