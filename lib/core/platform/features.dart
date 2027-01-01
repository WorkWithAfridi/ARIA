import 'package:flutter/foundation.dart';

/// A capability that differs between platforms.
///
/// This is the **only** place in `lib/` that may look at the operating
/// system. Everything else asks `Features.current.has(Feature.x)`. That keeps
/// a change for one platform from reaching another: a platform's behaviour is
/// the set of features it has, and `test/platform_features_test.dart` freezes
/// that set per platform. `test/platform_guard_test.dart` fails the build if
/// code outside this file reads `defaultTargetPlatform`, `Platform` or
/// `kIsWeb`.
enum Feature {
  /// Search, Home, collections and stream resolution through the shared
  /// Kotlin core over the `aria/catalog` channel (Android in-process,
  /// iOS as a Kotlin/Native framework; Windows uses [providerSidecar]).
  nativeProvider,

  /// The same provider logic as [nativeProvider], run as a sidecar process
  /// that Flutter talks to with JSON lines (Windows).
  providerSidecar,

  /// The same provider logic again, compiled to JavaScript and run in the
  /// page (web only, docs/WEB.md).
  webCore,

  /// The service-owned native player (Media3 on Android).
  nativePlayback,

  /// Explore clips through a native pool of parked players.
  nativePreview,

  /// The 10-band equalizer, preamp, normalization and mono.
  equalizer,

  /// MP3 downloads into the device's music folder.
  downloads,

  /// Home screen widgets and the Widgets settings page.
  homeWidgets,

  /// Saving and opening backup files with the system file picker.
  backupFiles,

  /// A runtime notification permission prompt.
  notificationPermission,

  /// WebM/Opus streams are playable. AVPlayer (iOS, macOS without libmpv)
  /// cannot play them; libmpv on macOS can.
  webmAudio,

  /// `just_audio_media_kit` backs `just_audio` (Linux and Windows).
  justAudioMediaKit,

  /// `media_kit` is initialised at startup.
  mediaKitRuntime,

  /// libmpv playback ([MpvAudioEngine]): gapless, equalizer, normalization,
  /// volume. Replaces `just_audio` on desktop.
  mpvEngine,

  /// Explore clips through a pool of parked libmpv players (desktop).
  pooledPreview,

  /// Only one libmpv player holds a real audio output at a time (iOS).
  /// libmpv's iOS output activates the app's single AVAudioSession when it
  /// opens and deactivates it when it closes, which stops every other player
  /// that is sounding. Parked Explore clips therefore wait on libmpv's `null`
  /// output and the playing one takes the real output over (docs/IOS.md).
  exclusiveAudioOutput,

  /// Downloads saved by Dart file I/O and a bundled ffmpeg (desktop).
  desktopDownloads,

  /// The listener chooses the folder downloads are saved in (Settings →
  /// Downloads & connection), through the desktop host's folder picker.
  downloadFolder,

  /// Downloads of the original stream into the app's own container: the
  /// host fetches through a background URLSession, Dart names and manages
  /// the files. No ffmpeg, so no MP3 (iOS, docs/IOS.md).
  containerDownloads,

  /// System media controls (the Windows media flyout, media keys, lock
  /// screen and headset buttons) for the current song.
  systemMediaControls,

  /// A tray icon with transport commands, and closing the window keeps the
  /// music playing.
  trayPlayback,

  /// "Listening to ARIA" on the listener's Discord profile, through
  /// the Discord desktop app's local IPC (docs/DISCORD_PRESENCE.md). Needs a
  /// Discord application id at build time (`ARIA_DISCORD_CLIENT_ID`).
  discordPresence,

  /// Window chrome that follows the app theme (dark title bar).
  windowChrome,

  /// Taskbar jump list tasks that start ARIA with a command.
  jumpList,

  /// Backup files through the Windows file dialogs.
  desktopBackup,

  /// The desktop frame: now-playing bar, side panel, context menus,
  /// keyboard shortcuts and scrollbars.
  desktopShell,

  /// Mouse and keyboard input: hover states, shelf arrows, wheel scrolling,
  /// scrollbars and the pointer-aware input modality.
  desktopInput,

  /// Right-click menus, popup menus and dialogs in place of bottom sheets
  /// and long-press actions.
  desktopMenus,

  /// The Explore feed driven by wheel, keys and visible buttons.
  desktopExplore,

  /// The full player laid out for a window: scrubbing, keys and menus.
  desktopPlayer,

  /// Wide-window layouts: two-pane settings, tables, centred cards.
  desktopLayouts,

  /// The compact desktop scale: smaller type, 16 px icons, 32 px targets, an
  /// icon-only rail, a top bar with search, track tables and the desktop
  /// Equalizer (docs/DESKTOP_COMPACT.md). Needs [desktopShell].
  desktopCompact,

  /// The system title bar is transparent over the app (macOS): the traffic
  /// lights sit on the app's own surface and the top of the window is kept
  /// free of controls (docs/MACOS.md D7).
  nativeTitleBar,

  /// Desktop shortcuts use ⌘ instead of Ctrl, with the platform's reserved
  /// keys (⌘Q, ⌘H, ⌘M, ⌘W, ⌘,) left to the system menu (docs/MACOS.md D6).
  commandKeyShortcuts,

  /// The notch player (macOS): a native island around the MacBook notch
  /// that shows what is playing and opens into a small player on click
  /// (docs/MACOS_NOTCH.md).
  notchPlayer,

  /// ARIA's own DSP in the Media3 sink (biquads, limiter, stereo) in
  /// place of DynamicsProcessing, which stays as the fallback (docs/AUDIO.md
  /// A2).
  dspEngine,

  /// The parametric and 15/31-band equalizer, tone and stereo controls, the
  /// true response curve and APO text import/export (docs/AUDIO.md A1/A4/A5).
  parametricEq,

  /// The full libmpv filter chain (shelves, pass filters, limiter, stereo)
  /// when the bundled libmpv has the filters, and WASAPI exclusive mode
  /// (docs/AUDIO.md A3).
  desktopDsp,

  /// Headphone correction curves from the public AutoEQ profiles, per output.
  headphoneCorrection,

  /// The live spectrum behind the EQ curve (PCM tap in the Media3 sink).
  audioAnalyzer,

  /// The streaming quality setting (Auto, High, Data saver), Opus preference
  /// and the "what is playing" stream readout.
  audioQuality,

  /// Downloads that keep the original stream (no re-encode), and MP3 at
  /// 320 kbps.
  originalDownloads,

  /// In-app updates from GitHub Releases: download the signed APK and hand it
  /// to Android's package installer (docs/UPDATES.md U2).
  packageUpdates,

  /// In-app updates from GitHub Releases: download the setup and run it
  /// silently with Inno Setup's progress window (docs/UPDATES.md U3).
  installerUpdates,

  /// Reading Spotify playlist and album links (their public embed page) for
  /// playlist import (docs/TASTE_ENGINE.md I2). Plain HTTPS from Dart; off
  /// on the web, where the browser blocks the cross-origin request.
  spotifyImport,

  /// Music files already on the device (FLAC, ALAC, WAV, MP3, AAC, Opus)
  /// in Library ▸ On this device, played from their MediaStore URI
  /// (docs/AUDIO_HIFI.md H4a).
  localLibrary,

  /// The local library comes from folders the listener picks, scanned in
  /// Dart with the shared tag reader and indexed in `aria.library.json`,
  /// instead of Android's MediaStore (docs/AUDIO_HIFI.md H4b).
  localFolders,

  /// The local library is the app's Documents folder, filled from the
  /// Files app, instead of picked folders or MediaStore (iOS,
  /// docs/AUDIO_HIFI.md H4c).
  filesAppLibrary,

  /// Stream resolution through a chain of providers with health, failover
  /// and the Settings ▸ Sources page (docs/PROVIDERS.md P0/P1).
  providerChain,

  /// NewPipeExtractor as a second YouTube engine in the JVM/Android core
  /// (docs/PROVIDERS.md P2). Kotlin/Native (iOS) cannot run it.
  newPipeEngine,

  /// A self-hosted Piped or Invidious instance as a source (P3).
  pipedSource,

  /// Free catalogs matched by title, artist and duration: Audius, the
  /// Internet Archive (P5).
  catalogSources,

  /// The listener's own Subsonic/OpenSubsonic or Jellyfin server (P6).
  serverSources,

  /// yt-dlp from the listener's PATH as an opt-in engine (desktop, P7).
  ytDlpEngine,

  /// The TV shell exists in this build: the 10-foot layouts and the
  /// Interface setting (Automatic / TV / Phone). Which shell shows is
  /// layout, decided by `TvLayout` (docs/TV.md D1).
  tvInterface,

  /// The remote focus system: D-pad traversal, focus memory, the remote key
  /// map and always-visible focus. On for the TV form factor only.
  tvInput,
}

/// What kind of device the app runs on, within one platform. TV is Android
/// on a television: the TV APK, or a device that reports itself as a TV
/// (docs/TV.md D1).
enum FormFactor { handset, tv }

/// How far a feature has rolled out on one platform.
enum FeatureStage {
  /// Not available. The shared code falls back to what the platform had
  /// before the feature existed.
  off,

  /// Built but unproven. On only in debug/profile builds, or when asked for
  /// with `--dart-define=ARIA_FEATURES=+name`.
  preview,

  /// Shipped.
  stable,
}

/// What each platform gets. **Edit this table to change a platform.**
///
/// Rules for editing it:
/// - A new platform feature starts at [FeatureStage.preview] for that platform
///   only. Other platforms keep their row.
/// - Promote to [FeatureStage.stable] only after the checks in the phase of
///   `docs/WINDOWS.md` pass.
/// - `test/platform_features_test.dart` pins the shipped set per platform; it
///   must be updated in the same commit, on purpose.
const _featureTable = <Feature, Map<TargetPlatform, FeatureStage>>{
  Feature.nativeProvider: {
    TargetPlatform.android: FeatureStage.stable,
    // iOS (docs/IOS.md): the same core, compiled with Kotlin/Native.
    TargetPlatform.iOS: FeatureStage.stable,
  },
  Feature.providerSidecar: {
    TargetPlatform.windows: FeatureStage.stable,
    // macOS (docs/MACOS.md).
    TargetPlatform.macOS: FeatureStage.stable,
  },
  Feature.nativePlayback: {
    TargetPlatform.android: FeatureStage.stable,
  },
  Feature.nativePreview: {
    TargetPlatform.android: FeatureStage.stable,
  },
  Feature.equalizer: {
    TargetPlatform.android: FeatureStage.stable,
  },
  Feature.downloads: {
    TargetPlatform.android: FeatureStage.stable,
    TargetPlatform.windows: FeatureStage.stable,
    // Ported to macOS: the same Dart as Windows (docs/MACOS.md M8).
    TargetPlatform.macOS: FeatureStage.stable,
    // iOS: originals in the app container (docs/IOS.md, Downloads), released
    // on 2026-12-26 before the device checks (D3).
    TargetPlatform.iOS: FeatureStage.stable,
  },
  Feature.homeWidgets: {
    TargetPlatform.android: FeatureStage.stable,
  },
  Feature.backupFiles: {
    TargetPlatform.android: FeatureStage.stable,
  },
  Feature.notificationPermission: {
    TargetPlatform.android: FeatureStage.stable,
  },
  Feature.webmAudio: {
    TargetPlatform.android: FeatureStage.stable,
    TargetPlatform.linux: FeatureStage.stable,
    TargetPlatform.windows: FeatureStage.stable,
    TargetPlatform.fuchsia: FeatureStage.stable,
    // macOS (docs/MACOS.md).
    TargetPlatform.macOS: FeatureStage.stable,
    // iOS (docs/IOS.md): libmpv plays Opus/WebM where AVPlayer cannot.
    TargetPlatform.iOS: FeatureStage.stable,
  },
  Feature.justAudioMediaKit: {
    TargetPlatform.linux: FeatureStage.stable,
    TargetPlatform.windows: FeatureStage.stable,
  },
  Feature.mediaKitRuntime: {
    TargetPlatform.android: FeatureStage.stable,
  },
  Feature.mpvEngine: {
    TargetPlatform.windows: FeatureStage.stable,
    // macOS (docs/MACOS.md).
    TargetPlatform.macOS: FeatureStage.stable,
    // iOS (docs/IOS.md): media_kit_libs_ios_audio.
    TargetPlatform.iOS: FeatureStage.stable,
  },
  Feature.desktopShell: {
    TargetPlatform.windows: FeatureStage.stable,
    // macOS (docs/MACOS.md).
    TargetPlatform.macOS: FeatureStage.stable,
  },
  Feature.pooledPreview: {
    TargetPlatform.windows: FeatureStage.stable,
    // macOS: just_audio is AVPlayer there, which cannot play the WebM/Opus
    // clips, so Explore skipped every card. libmpv plays them.
    TargetPlatform.macOS: FeatureStage.stable,
    // iOS (docs/IOS.md): AVPlayer cannot play the WebM/Opus clips either.
    TargetPlatform.iOS: FeatureStage.stable,
  },
  Feature.exclusiveAudioOutput: {
    // iOS (docs/IOS.md): libmpv's audiounit output owns the audio session.
    TargetPlatform.iOS: FeatureStage.stable,
  },
  Feature.desktopDownloads: {
    TargetPlatform.windows: FeatureStage.stable,
    // Ported to macOS: the same Dart as Windows (docs/MACOS.md M8).
    TargetPlatform.macOS: FeatureStage.stable,
  },
  Feature.downloadFolder: {
    // The `aria/desktop` host's folder picker (`pickFile` with `folder`),
    // already shipped for local library folders. Released on 2026-12-26.
    TargetPlatform.windows: FeatureStage.stable,
    TargetPlatform.macOS: FeatureStage.stable,
  },
  Feature.containerDownloads: {
    // docs/IOS.md, Downloads; released on 2026-12-26 before the device
    // checks (D3).
    TargetPlatform.iOS: FeatureStage.stable,
  },
  Feature.systemMediaControls: {
    TargetPlatform.windows: FeatureStage.stable,
    // macOS (docs/MACOS.md).
    TargetPlatform.macOS: FeatureStage.stable,
    // iOS (docs/IOS.md): lock screen and Control Center.
    TargetPlatform.iOS: FeatureStage.stable,
  },
  Feature.trayPlayback: {
    TargetPlatform.windows: FeatureStage.stable,
    // macOS (docs/MACOS.md).
    TargetPlatform.macOS: FeatureStage.stable,
  },
  Feature.discordPresence: {
    // docs/DISCORD_PRESENCE.md: checked against real Discord; opt-in setting.
    TargetPlatform.windows: FeatureStage.stable,
    TargetPlatform.macOS: FeatureStage.stable,
    TargetPlatform.linux: FeatureStage.stable,
  },
  Feature.windowChrome: {
    TargetPlatform.windows: FeatureStage.stable,
    // macOS (docs/MACOS.md).
    TargetPlatform.macOS: FeatureStage.stable,
  },
  Feature.jumpList: {
    TargetPlatform.windows: FeatureStage.stable,
  },
  Feature.desktopBackup: {
    TargetPlatform.windows: FeatureStage.stable,
    // macOS: AriaHost.swift's NSSavePanel/NSOpenPanel (docs/MACOS.md M8).
    TargetPlatform.macOS: FeatureStage.stable,
  },
  Feature.desktopInput: {
    TargetPlatform.windows: FeatureStage.stable,
    // macOS (docs/MACOS.md).
    TargetPlatform.macOS: FeatureStage.stable,
  },
  Feature.desktopMenus: {
    TargetPlatform.windows: FeatureStage.stable,
    // macOS (docs/MACOS.md).
    TargetPlatform.macOS: FeatureStage.stable,
  },
  Feature.desktopExplore: {
    TargetPlatform.windows: FeatureStage.stable,
    // macOS (docs/MACOS.md).
    TargetPlatform.macOS: FeatureStage.stable,
  },
  Feature.desktopPlayer: {
    TargetPlatform.windows: FeatureStage.stable,
    // macOS (docs/MACOS.md).
    TargetPlatform.macOS: FeatureStage.stable,
  },
  Feature.desktopLayouts: {
    TargetPlatform.windows: FeatureStage.stable,
    // macOS (docs/MACOS.md).
    TargetPlatform.macOS: FeatureStage.stable,
  },
  // Shipped on Windows after the manual pass (docs/DESKTOP_COMPACT.md).
  Feature.desktopCompact: {
    TargetPlatform.windows: FeatureStage.stable,
    // macOS (docs/MACOS.md).
    TargetPlatform.macOS: FeatureStage.stable,
  },
  // macOS window and keyboard conventions (docs/MACOS.md).
  Feature.nativeTitleBar: {
    TargetPlatform.macOS: FeatureStage.stable,
  },
  Feature.commandKeyShortcuts: {
    TargetPlatform.macOS: FeatureStage.stable,
  },
  Feature.notchPlayer: {
    // docs/MACOS_NOTCH.md: used on a notched MacBook Pro and promoted on
    // 2026-12-27 at the owner's request.
    TargetPlatform.macOS: FeatureStage.stable,
  },
  // Audio rollout (docs/AUDIO.md).
  Feature.dspEngine: {
    TargetPlatform.android: FeatureStage.stable,
  },
  Feature.parametricEq: {
    TargetPlatform.android: FeatureStage.stable,
    TargetPlatform.windows: FeatureStage.stable,
    // macOS and iOS: the same libmpv engine and AfChain, peak filters only
    // in the stock build (docs/MACOS.md M8, docs/IOS.md).
    TargetPlatform.macOS: FeatureStage.stable,
    TargetPlatform.iOS: FeatureStage.stable,
  },
  Feature.desktopDsp: {
    TargetPlatform.windows: FeatureStage.stable,
  },
  Feature.headphoneCorrection: {
    TargetPlatform.android: FeatureStage.stable,
    TargetPlatform.windows: FeatureStage.stable,
    // macOS and iOS: the same libmpv engine and AfChain, peak filters only
    // in the stock build (docs/MACOS.md M8, docs/IOS.md).
    TargetPlatform.macOS: FeatureStage.stable,
    TargetPlatform.iOS: FeatureStage.stable,
  },
  Feature.audioAnalyzer: {
    TargetPlatform.android: FeatureStage.stable,
  },
  Feature.audioQuality: {
    TargetPlatform.android: FeatureStage.stable,
    TargetPlatform.windows: FeatureStage.stable,
    // macOS and iOS: shared stream choice; no metered signal, so Auto is
    // High there.
    TargetPlatform.macOS: FeatureStage.stable,
    TargetPlatform.iOS: FeatureStage.stable,
  },
  Feature.originalDownloads: {
    TargetPlatform.android: FeatureStage.stable,
    TargetPlatform.windows: FeatureStage.stable,
    // Ported to macOS: the same Dart as Windows (docs/MACOS.md M8).
    TargetPlatform.macOS: FeatureStage.stable,
  },
  // In-app updates (docs/UPDATES.md).
  Feature.packageUpdates: {
    TargetPlatform.android: FeatureStage.stable,
  },
  Feature.installerUpdates: {
    TargetPlatform.windows: FeatureStage.stable,
  },
  // Playlist import (docs/TASTE_ENGINE.md): shared Dart over HTTPS, the same
  // on every native platform.
  Feature.spotifyImport: {
    TargetPlatform.android: FeatureStage.stable,
    TargetPlatform.iOS: FeatureStage.stable,
    TargetPlatform.windows: FeatureStage.stable,
    TargetPlatform.macOS: FeatureStage.stable,
    TargetPlatform.linux: FeatureStage.stable,
  },
  // Lossless (docs/AUDIO_HIFI.md H4a-H4c): MediaStore on Android, chosen
  // folders on Windows and macOS, the Files app's Documents folder on iOS.
  // macOS and iOS run the same Dart scanner.
  Feature.localLibrary: {
    TargetPlatform.android: FeatureStage.stable,
    TargetPlatform.windows: FeatureStage.stable,
    TargetPlatform.macOS: FeatureStage.stable,
    TargetPlatform.iOS: FeatureStage.stable,
  },
  Feature.localFolders: {
    TargetPlatform.windows: FeatureStage.stable,
    TargetPlatform.macOS: FeatureStage.stable,
  },
  Feature.filesAppLibrary: {
    TargetPlatform.iOS: FeatureStage.stable,
  },
  // Stream providers (docs/PROVIDERS.md): released where the core runs.
  Feature.providerChain: _providerPlatforms,
  Feature.newPipeEngine: {
    TargetPlatform.android: FeatureStage.stable,
    TargetPlatform.windows: FeatureStage.stable,
    TargetPlatform.macOS: FeatureStage.stable,
  },
  Feature.pipedSource: _providerPlatforms,
  Feature.catalogSources: _providerPlatforms,
  Feature.serverSources: _providerPlatforms,
  Feature.ytDlpEngine: {
    TargetPlatform.windows: FeatureStage.stable,
    TargetPlatform.macOS: FeatureStage.stable,
  },
  // TV (docs/TV.md): the shell ships in every Android build, so the
  // Interface setting can ask for it anywhere.
  Feature.tvInterface: {
    TargetPlatform.android: FeatureStage.stable,
  },
};

/// The TV form factor on Android (docs/TV.md §5.2), applied over the Android
/// row: the remote focus system, and no phone-only features.
const _tvTable = <Feature, FeatureStage>{
  Feature.tvInput: FeatureStage.stable,
  // No widgets on TV launchers.
  Feature.homeWidgets: FeatureStage.off,
  // 8 GB of storage and no notification shade on most TVs.
  Feature.downloads: FeatureStage.off,
  Feature.originalDownloads: FeatureStage.off,
  Feature.notificationPermission: FeatureStage.off,
  // Many TVs have no system document picker.
  Feature.backupFiles: FeatureStage.off,
  // TV sideload updates wait for docs/TV.md T6.
  Feature.packageUpdates: FeatureStage.off,
};

const _providerPlatforms = <TargetPlatform, FeatureStage>{
  TargetPlatform.android: FeatureStage.stable,
  TargetPlatform.iOS: FeatureStage.stable,
  TargetPlatform.windows: FeatureStage.stable,
  TargetPlatform.macOS: FeatureStage.stable,
};

/// What the browser gets, whatever OS it runs on (docs/WEB.md). The same
/// rules as [_featureTable] apply.
const _webTable = <Feature, FeatureStage>{
  Feature.webmAudio: FeatureStage.stable,
  Feature.webCore: FeatureStage.stable,
  // The browser's Media Session: media keys, lock screen and headset buttons.
  Feature.systemMediaControls: FeatureStage.stable,
  Feature.audioQuality: FeatureStage.stable,
  Feature.providerChain: FeatureStage.stable,
  Feature.catalogSources: FeatureStage.stable,
};

/// Added to [_webTable] in a browser on a desktop OS: the desktop app's own
/// mouse, keyboard and window layouts.
const _webDesktopTable = <Feature, FeatureStage>{
  Feature.desktopShell: FeatureStage.stable,
  Feature.desktopInput: FeatureStage.stable,
  Feature.desktopMenus: FeatureStage.stable,
  Feature.desktopExplore: FeatureStage.stable,
  Feature.desktopPlayer: FeatureStage.stable,
  Feature.desktopLayouts: FeatureStage.stable,
  Feature.desktopCompact: FeatureStage.stable,
};

/// Why a feature is missing from one or more of the four main platforms
/// (Android, iOS, Windows, macOS). Every such gap needs a reason here, and a
/// feature on all four must not have one: `test/platform_parity_test.dart`
/// checks both, so a feature built for one platform cannot quietly skip
/// the others. The reason says what the other platforms use instead, or
/// what stops the port. The matrix in docs/PLATFORM_FEATURES.md is
/// generated from this and the table.
const featureGaps = <Feature, String>{
  Feature.nativeProvider: 'The core in-process: JVM on Android, Kotlin/Native '
      'on iOS. Desktop runs the same core as providerSidecar.',
  Feature.providerSidecar: 'Desktop form of nativeProvider: the core in a '
      'JVM process.',
  Feature.webCore: 'Web form of nativeProvider: the core as JavaScript in '
      'the page (docs/WEB.md).',
  Feature.nativePlayback: "Android's Media3 service. iOS and desktop play "
      'through mpvEngine.',
  Feature.nativePreview: "Android's Explore pool. iOS and desktop use "
      'pooledPreview.',
  Feature.equalizer: "The engine EQ on Android's players. libmpv platforms "
      'render the EQ through AfChain.',
  Feature.homeWidgets: 'Android widgets. WidgetKit (iOS, macOS) is later '
      '(docs/WIDGETS.md); Windows has none.',
  Feature.backupFiles: "Android's system file picker. Desktop uses "
      'desktopBackup; iOS backs up through the clipboard.',
  Feature.notificationPermission: 'Only Android 13+ asks before download '
      'notifications.',
  Feature.justAudioMediaKit: 'Backs just_audio where it has no native '
      'backend (Windows, Linux).',
  Feature.mediaKitRuntime: 'Android starts media_kit for its fallback '
      'player; mpvEngine platforms start it themselves.',
  Feature.mpvEngine: 'Android plays through Media3 (nativePlayback).',
  Feature.pooledPreview: 'Android uses nativePreview.',
  Feature.exclusiveAudioOutput: "Only iOS's libmpv output owns the single "
      'audio session.',
  Feature.desktopDownloads: 'Desktop downloader (Dart and ffmpeg). Android '
      'has a native service; iOS uses containerDownloads.',
  Feature.downloadFolder: "Android saves through MediaStore into "
      'Music/ARIA; another folder needs the storage access framework in '
      'AriaDownloads.kt. iOS keeps downloads in the app container (out of '
      'iCloud backup, where background transfers can finish).',
  Feature.containerDownloads: 'iOS form of desktopDownloads: originals in the '
      'app container through a background URLSession, since iOS cannot run '
      'ffmpeg. Android has a native service.',
  Feature.systemMediaControls: "Android's Media3 session provides them.",
  Feature.trayPlayback: 'Desktop only.',
  Feature.discordPresence: "Discord's local IPC exists only on desktop; "
      "mobile needs Discord's Social SDK (docs/DISCORD_PRESENCE.md).",
  Feature.windowChrome: 'Desktop only.',
  Feature.jumpList: 'Windows taskbar. macOS has the Dock menu in its host.',
  Feature.desktopBackup: 'Desktop file dialogs. Android uses backupFiles; '
      'iOS backs up through the clipboard.',
  Feature.desktopShell: 'Desktop only.',
  Feature.desktopInput: 'Desktop only.',
  Feature.desktopMenus: 'Desktop only.',
  Feature.desktopExplore: 'Desktop only.',
  Feature.desktopPlayer: 'Desktop only.',
  Feature.desktopLayouts: 'Desktop only.',
  Feature.desktopCompact: 'Desktop only.',
  Feature.nativeTitleBar: 'macOS only.',
  Feature.commandKeyShortcuts: 'macOS only; Windows keeps Ctrl.',
  Feature.notchPlayer: 'The MacBook notch. Android and iOS show Now Playing '
      'in the system; Windows has the media flyout (a top-centre flyout '
      'could reuse the contract, docs/MACOS_NOTCH.md).',
  Feature.dspEngine: "ARIA DSP in Android's Media3 sink. libmpv platforms "
      'use AfChain.',
  Feature.desktopDsp: "Needs libmpv's fuller FFmpeg filters; the stock "
      'macOS and iOS builds have only `equalizer` (docs/AUDIO.md A3).',
  Feature.audioAnalyzer: "Needs a sample tap; only Android's DSP has one.",
  Feature.originalDownloads: 'The Original or MP3 choice. iOS has no MP3 '
      'encoder, so it always keeps the original (containerDownloads).',
  Feature.packageUpdates: "Android's PackageInstaller.",
  Feature.installerUpdates: 'The Windows Inno Setup installer. macOS '
      'updates are later (docs/MACOS.md M13); iOS is sideloaded.',
  Feature.localFolders: 'Desktop folder picker. Android uses MediaStore, '
      'iOS the Files app (filesAppLibrary).',
  Feature.filesAppLibrary: 'iOS only: the Files app.',
  Feature.newPipeEngine: 'NewPipeExtractor needs a JVM; Kotlin/Native on '
      'iOS cannot run it.',
  Feature.ytDlpEngine: 'yt-dlp is a desktop executable.',
  Feature.tvInterface: 'Android TV (docs/TV.md). iOS and desktop have no '
      'TV build.',
  Feature.tvInput: 'The Android TV form factor only (docs/TV.md); phones, '
      'tablets and desktop use touch or a pointer.',
};

/// The resolved features for one platform. Immutable.
@immutable
class Features {
  const Features._(this.platform, this.isWeb, this._enabled,
      [this.formFactor = FormFactor.handset]);

  /// Resolves the table for [platform].
  ///
  /// [overrides] is the `ARIA_FEATURES` syntax: comma-separated
  /// `+name` (force on) and `-name` (force off), using [Feature.name].
  /// [preview] says whether [FeatureStage.preview] features are on without
  /// being asked for; it defaults to debug and profile builds.
  factory Features.resolve(
    TargetPlatform platform, {
    bool isWeb = false,
    String overrides = '',
    bool? preview,
    FormFactor formFactor = FormFactor.handset,
  }) {
    final allowPreview = preview ?? !kReleaseMode;
    final forced = parseFeatureOverrides(overrides);
    final enabled = <Feature>{};
    for (final feature in Feature.values) {
      final stage =
          stageOf(feature, platform, formFactor: formFactor, isWeb: isWeb);
      final on = switch (stage) {
        FeatureStage.stable => true,
        FeatureStage.preview => allowPreview,
        FeatureStage.off => false,
      };
      final override = forced[feature];
      if (override ?? on) enabled.add(feature);
    }
    return Features._(
        platform, isWeb, Set.unmodifiable(enabled), formFactor);
  }

  /// [feature]'s stage on [platform] in the table, before overrides. For
  /// the parity check and the generated matrix (docs/PLATFORM_FEATURES.md).
  /// The TV form factor exists only on Android. In a browser ([isWeb]),
  /// [platform] is the OS it reports; it has none of that OS's native bridges.
  static FeatureStage stageOf(Feature feature, TargetPlatform platform,
      {FormFactor formFactor = FormFactor.handset, bool isWeb = false}) {
    if (isWeb) {
      final desktop = switch (platform) {
        TargetPlatform.windows ||
        TargetPlatform.macOS ||
        TargetPlatform.linux =>
          true,
        _ => false,
      };
      return (desktop ? _webDesktopTable[feature] : null) ??
          _webTable[feature] ??
          FeatureStage.off;
    }
    if (formFactor == FormFactor.tv && platform == TargetPlatform.android) {
      final tv = _tvTable[feature];
      if (tv != null) return tv;
    }
    return _featureTable[feature]?[platform] ?? FeatureStage.off;
  }

  /// A fixed set, for tests.
  @visibleForTesting
  factory Features.only(Set<Feature> features,
          {TargetPlatform platform = TargetPlatform.android,
          FormFactor formFactor = FormFactor.handset}) =>
      Features._(platform, false, Set.unmodifiable(features), formFactor);

  final TargetPlatform platform;
  final bool isWeb;
  final Set<Feature> _enabled;

  /// Handset or TV (docs/TV.md D1). Features already follow it; screens ask
  /// `TvLayout` which shell to show, never this directly.
  final FormFactor formFactor;

  bool has(Feature feature) => _enabled.contains(feature);

  /// Whether the equalizer is offered at all. Hidden in a browser, which may
  /// not read YouTube's audio (docs/WEB.md); elsewhere the page itself says
  /// when an output cannot apply it.
  bool get showsEqualizer => !has(Feature.webCore);

  /// Whether Downloads, the offline library and their settings are offered.
  /// Hidden in a browser for the same reason.
  bool get showsDownloads => !has(Feature.webCore);

  /// Whether to offer the real app, which has what a browser cannot do.
  bool get showsInstallApp => has(Feature.webCore);
  Set<Feature> get enabled => _enabled;

  /// Short platform name for logs and diagnostics only. Do not branch on it.
  String get platformName => isWeb ? 'web' : platform.name;

  static const _defined = String.fromEnvironment('ARIA_FEATURES');
  static Features? _override;
  static Features? _cached;

  /// The TV APK: `--dart-define=ARIA_BUILD=tv` (docs/TV.md D2). It is a TV
  /// whatever the device reports.
  static const tvBuild = String.fromEnvironment('ARIA_BUILD') == 'tv';
  static bool _tvDevice = false;

  /// Whether to ask the device if it is a TV before [configureDevice]: only
  /// where a TV form factor exists and the TV APK didn't settle it already.
  static bool get shouldDetectTv =>
      !tvBuild &&
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      current.has(Feature.tvInterface);

  /// Records what the device reported about itself, once, before `runApp`
  /// (docs/TV.md §5.2). [tvDevice] is true for a TV UI mode, the leanback
  /// feature, or no touchscreen.
  static void configureDevice({required bool tvDevice}) {
    if (_tvDevice == tvDevice) return;
    _tvDevice = tvDevice;
    _cached = null;
  }

  static FormFactor get _formFactor =>
      tvBuild || _tvDevice ? FormFactor.tv : FormFactor.handset;

  /// The features for the running platform.
  static Features get current {
    final forced = _override;
    if (forced != null) return forced;
    final cached = _cached;
    if (cached != null && cached.platform == defaultTargetPlatform) {
      return cached;
    }
    return _cached = Features.resolve(defaultTargetPlatform,
        isWeb: kIsWeb, overrides: _defined, formFactor: _formFactor);
  }

  /// Pins [Features.current] in a test. Pass null to restore.
  @visibleForTesting
  static void debugUse(Features? features) {
    _override = features;
  }
}

/// Parses `+name,-name` into forced states. Unknown names are ignored so an
/// old flag in a build script never stops the app from starting.
@visibleForTesting
Map<Feature, bool> parseFeatureOverrides(String text) {
  final result = <Feature, bool>{};
  for (final raw in text.split(',')) {
    final token = raw.trim();
    if (token.length < 2) continue;
    final sign = token[0];
    if (sign != '+' && sign != '-') continue;
    final name = token.substring(1);
    for (final feature in Feature.values) {
      if (feature.name == name) result[feature] = sign == '+';
    }
  }
  return result;
}
