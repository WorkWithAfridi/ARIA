import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aria/main.dart';

/// Stream providers (docs/PROVIDERS.md): released where the shared core runs.
const _providers = {
  Feature.providerChain,
  Feature.pipedSource,
  Feature.catalogSources,
  Feature.serverSources,
};

/// Each platform's shipped feature set, frozen. Changing one is a product
/// decision: edit the table in `lib/core/platform/features.dart` and this
/// file in the same commit, and say why in the message.
const _shipped = <TargetPlatform, Set<Feature>>{
  TargetPlatform.android: {
    Feature.nativeProvider,
    Feature.nativePlayback,
    Feature.nativePreview,
    Feature.equalizer,
    Feature.downloads,
    Feature.homeWidgets,
    Feature.backupFiles,
    Feature.notificationPermission,
    Feature.webmAudio,
    Feature.mediaKitRuntime,
    Feature.dspEngine,
    Feature.parametricEq,
    Feature.headphoneCorrection,
    Feature.audioAnalyzer,
    Feature.audioQuality,
    Feature.originalDownloads,
    Feature.packageUpdates,
    Feature.spotifyImport,
    Feature.localLibrary,
    ..._providers,
    Feature.newPipeEngine,
    Feature.tvInterface,
  },
  TargetPlatform.windows: {
    Feature.discordPresence,
    Feature.webmAudio,
    Feature.justAudioMediaKit,
    Feature.providerSidecar,
    Feature.downloads,
    Feature.mpvEngine,
    Feature.desktopShell,
    Feature.pooledPreview,
    Feature.desktopDownloads,
    Feature.downloadFolder,
    Feature.systemMediaControls,
    Feature.trayPlayback,
    Feature.windowChrome,
    Feature.jumpList,
    Feature.desktopBackup,
    Feature.desktopInput,
    Feature.desktopMenus,
    Feature.desktopExplore,
    Feature.desktopPlayer,
    Feature.desktopLayouts,
    Feature.desktopCompact,
    Feature.parametricEq,
    Feature.desktopDsp,
    Feature.headphoneCorrection,
    Feature.audioQuality,
    Feature.originalDownloads,
    Feature.installerUpdates,
    Feature.spotifyImport,
    Feature.localLibrary,
    Feature.localFolders,
    ..._providers,
    Feature.newPipeEngine,
    Feature.ytDlpEngine,
  },
  TargetPlatform.linux: {
    Feature.discordPresence,
    Feature.webmAudio,
    Feature.justAudioMediaKit,
    Feature.spotifyImport,
  },
  TargetPlatform.iOS: _iosShipped,
  TargetPlatform.macOS: {
    Feature.discordPresence,
    Feature.providerSidecar,
    Feature.webmAudio,
    Feature.mpvEngine,
    Feature.pooledPreview,
    Feature.systemMediaControls,
    Feature.trayPlayback,
    Feature.windowChrome,
    Feature.desktopShell,
    Feature.desktopInput,
    Feature.desktopMenus,
    Feature.desktopExplore,
    Feature.desktopPlayer,
    Feature.desktopLayouts,
    Feature.desktopCompact,
    Feature.nativeTitleBar,
    Feature.commandKeyShortcuts,
    Feature.notchPlayer,
    Feature.spotifyImport,
    Feature.localLibrary,
    Feature.localFolders,
    Feature.downloads,
    Feature.desktopDownloads,
    Feature.downloadFolder,
    Feature.originalDownloads,
    Feature.desktopBackup,
    Feature.parametricEq,
    Feature.headphoneCorrection,
    Feature.audioQuality,
    ..._providers,
    Feature.newPipeEngine,
    Feature.ytDlpEngine,
  },
  TargetPlatform.fuchsia: {Feature.webmAudio},
};

/// What iOS ships (docs/IOS.md).
const _iosShipped = <Feature>{
  Feature.nativeProvider,
  Feature.webmAudio,
  Feature.mpvEngine,
  Feature.systemMediaControls,
  Feature.pooledPreview,
  Feature.exclusiveAudioOutput,
  Feature.spotifyImport,
  Feature.localLibrary,
  Feature.filesAppLibrary,
  Feature.parametricEq,
  Feature.headphoneCorrection,
  Feature.audioQuality,
  Feature.downloads,
  Feature.containerDownloads,
  ..._providers,
};

const _audioFeatures = <Feature>{
  Feature.dspEngine,
  Feature.parametricEq,
  Feature.desktopDsp,
  Feature.headphoneCorrection,
  Feature.audioAnalyzer,
  Feature.audioQuality,
  Feature.originalDownloads,
};

void main() {
  tearDown(() => Features.debugUse(null));

  group('shipped features per platform', () {
    for (final entry in _shipped.entries) {
      test(entry.key.name, () {
        final features = Features.resolve(entry.key, preview: false);
        expect(features.enabled, entry.value,
            reason: 'Shipped features changed for ${entry.key.name}. If that '
                'is intended, update test/platform_features_test.dart.');
      });
    }

    test('every platform has a pinned set', () {
      expect(_shipped.keys.toSet(), TargetPlatform.values.toSet());
    });
  });

  group('Android TV form factor (docs/TV.md)', () {
    const tvOff = {
      Feature.homeWidgets,
      Feature.downloads,
      Feature.originalDownloads,
      Feature.notificationPermission,
      Feature.backupFiles,
      Feature.packageUpdates,
    };

    test('ships the Android set without phone-only features', () {
      final tv = Features.resolve(TargetPlatform.android,
          preview: false, formFactor: FormFactor.tv);
      expect(
          tv.enabled,
          _shipped[TargetPlatform.android]!.difference(tvOff)
            ..add(Feature.tvInput));
      expect(tv.formFactor, FormFactor.tv);
    });

    test('the shell and the focus system ship', () {
      final tv = Features.resolve(TargetPlatform.android,
          preview: false, formFactor: FormFactor.tv);
      final handset =
          Features.resolve(TargetPlatform.android, preview: false);
      expect(tv.has(Feature.tvInterface), isTrue);
      expect(tv.has(Feature.tvInput), isTrue);
      // A phone can show the TV shell (Interface setting) but keeps touch.
      expect(handset.has(Feature.tvInterface), isTrue);
      expect(handset.has(Feature.tvInput), isFalse);
    });

    test('only Android has a TV form factor', () {
      for (final platform in TargetPlatform.values) {
        if (platform == TargetPlatform.android) continue;
        expect(
            Features.resolve(platform, preview: true, formFactor: FormFactor.tv)
                .enabled,
            Features.resolve(platform, preview: true).enabled,
            reason: platform.name);
      }
    });
  });

  // Ports that are built and wait for a device check (docs/PLATFORM_FEATURES.md,
  // "Keeping the platforms in sync"). Promote them to stable and remove them
  // here once checked on a Mac or an iPhone.
  const awaitingDeviceCheck = <TargetPlatform, Set<Feature>>{};

  test('only listed ports wait in preview', () {
    for (final platform in TargetPlatform.values) {
      final debug = Features.resolve(platform, preview: true).enabled;
      final release = Features.resolve(platform, preview: false).enabled;
      expect(debug.difference(release),
          awaitingDeviceCheck[platform] ?? const <Feature>{},
          reason: platform.name);
    }
  });

  test('stream providers ship where the core runs', () {
    const core = {
      TargetPlatform.android,
      TargetPlatform.iOS,
      TargetPlatform.windows,
      TargetPlatform.macOS,
    };
    for (final platform in TargetPlatform.values) {
      final preview = Features.resolve(platform, preview: true);
      final release = Features.resolve(platform, preview: false);
      for (final feature in _providers) {
        expect(preview.has(feature), core.contains(platform),
            reason: '${feature.name} on ${platform.name}');
        expect(release.has(feature), core.contains(platform),
            reason: '${feature.name} on ${platform.name}');
      }
      // NewPipe needs the JVM; yt-dlp needs a desktop.
      expect(release.has(Feature.newPipeEngine),
          core.contains(platform) && platform != TargetPlatform.iOS,
          reason: platform.name);
      expect(
          release.has(Feature.ytDlpEngine),
          platform == TargetPlatform.windows ||
              platform == TargetPlatform.macOS,
          reason: platform.name);
    }
  });

  test('local files ship on Android, iOS, Windows and macOS', () {
    for (final platform in TargetPlatform.values) {
      final features = Features.resolve(platform, preview: false);
      final desktop = platform == TargetPlatform.windows ||
          platform == TargetPlatform.macOS;
      expect(
          features.has(Feature.localLibrary),
          desktop ||
              platform == TargetPlatform.android ||
              platform == TargetPlatform.iOS,
          reason: platform.name);
      expect(features.has(Feature.localFolders), desktop,
          reason: platform.name);
      expect(
          features.has(Feature.filesAppLibrary), platform == TargetPlatform.iOS,
          reason: platform.name);
    }
  });

  test('audio features ship where their engine renders them', () {
    const libmpvAudio = {
      Feature.parametricEq,
      Feature.headphoneCorrection,
      Feature.audioQuality,
    };
    const expected = <TargetPlatform, Set<Feature>>{
      TargetPlatform.android: {
        Feature.dspEngine,
        Feature.parametricEq,
        Feature.headphoneCorrection,
        Feature.audioAnalyzer,
        Feature.audioQuality,
        Feature.originalDownloads,
      },
      TargetPlatform.windows: {
        ...libmpvAudio,
        Feature.desktopDsp,
        Feature.originalDownloads,
      },
      TargetPlatform.macOS: {...libmpvAudio, Feature.originalDownloads},
      TargetPlatform.iOS: libmpvAudio,
    };
    for (final platform in TargetPlatform.values) {
      final features = Features.resolve(platform, preview: false);
      expect(_audioFeatures.where(features.has).toSet(),
          expected[platform] ?? const <Feature>{},
          reason: platform.name);
    }
  });

  test('Windows ships its desktop features and no other platform gets them',
      () {
    const windowsOnly = [
      Feature.providerSidecar,
      Feature.mpvEngine,
      Feature.desktopShell,
      Feature.systemMediaControls,
      Feature.trayPlayback,
      Feature.windowChrome,
      Feature.desktopDownloads,
      Feature.downloadFolder,
      Feature.pooledPreview,
      Feature.jumpList,
      Feature.desktopBackup,
      Feature.desktopInput,
      Feature.desktopMenus,
      Feature.desktopExplore,
      Feature.desktopPlayer,
      Feature.desktopLayouts,
      Feature.desktopCompact,
      Feature.desktopDsp,
    ];
    for (final feature in windowsOnly) {
      expect(
          Features.resolve(TargetPlatform.windows, preview: true).has(feature),
          isTrue,
          reason: feature.name);
      expect(
          Features.resolve(TargetPlatform.windows, preview: false).has(feature),
          isTrue,
          reason: feature.name);
      // macOS ships its own set (pinned in _shipped). iOS ships the libmpv
      // engine, pooled previews and the Now Playing host (pinned below).
      for (final other in TargetPlatform.values.where(
          (p) => p != TargetPlatform.windows && p != TargetPlatform.macOS)) {
        if (other == TargetPlatform.iOS && _iosShipped.contains(feature)) {
          continue;
        }
        expect(Features.resolve(other, preview: true).has(feature), isFalse,
            reason: '${feature.name} on ${other.name}');
      }
    }
  });

  test('iOS ships the shared core, libmpv and Now Playing (docs/IOS.md)', () {
    expect(Features.resolve(TargetPlatform.iOS, preview: false).enabled,
        _iosShipped);
    expect(_iosShipped.contains(Feature.newPipeEngine), isFalse,
        reason: 'NewPipe needs the JVM');
  });

  test('macOS ships its desktop features in release builds (docs/MACOS.md)',
      () {
    final release = Features.resolve(TargetPlatform.macOS, preview: false);
    expect(release.enabled, _shipped[TargetPlatform.macOS]);
  });

  test('Discord presence ships on desktop only (docs/DISCORD_PRESENCE.md)', () {
    const desktop = {
      TargetPlatform.windows,
      TargetPlatform.macOS,
      TargetPlatform.linux
    };
    for (final platform in TargetPlatform.values) {
      expect(
          Features.resolve(platform, preview: true)
              .has(Feature.discordPresence),
          desktop.contains(platform),
          reason: platform.name);
      expect(
          Features.resolve(platform, preview: false)
              .has(Feature.discordPresence),
          desktop.contains(platform),
          reason: platform.name);
    }
    expect(
        Features.resolve(TargetPlatform.windows, isWeb: true, preview: true)
            .has(Feature.discordPresence),
        isFalse);
  });

  test('the title band and ⌘ shortcuts are macOS only', () {
    for (final platform in TargetPlatform.values) {
      if (platform == TargetPlatform.macOS) continue;
      final features = Features.resolve(platform, preview: true);
      expect(features.has(Feature.nativeTitleBar), isFalse,
          reason: '$platform');
      expect(features.has(Feature.commandKeyShortcuts), isFalse,
          reason: '$platform');
    }
  });

  test('the browser has no native features', () {
    // A page has no runner, sidecar, libmpv, Media3 or file system, whatever
    // OS it is on. Pinned, as the other platforms are.
    const everywhere = {
      Feature.webmAudio,
      Feature.webCore,
      Feature.systemMediaControls,
      Feature.audioQuality,
      Feature.providerChain,
      Feature.catalogSources,
    };
    const desktop = {
      Feature.desktopShell,
      Feature.desktopInput,
      Feature.desktopMenus,
      Feature.desktopExplore,
      Feature.desktopPlayer,
      Feature.desktopLayouts,
      Feature.desktopCompact,
    };
    for (final platform in TargetPlatform.values) {
      final phone = platform == TargetPlatform.android ||
          platform == TargetPlatform.iOS ||
          platform == TargetPlatform.fuchsia;
      expect(
          Features.resolve(platform, isWeb: true, preview: false).enabled,
          {...everywhere, if (!phone) ...desktop},
          reason: '$platform');
    }
  });

  test('the page core is only in the browser', () {
    for (final platform in TargetPlatform.values) {
      expect(Features.resolve(platform, preview: true).has(Feature.webCore),
          isFalse,
          reason: '$platform');
    }
  });

  group('overrides', () {
    test('force a feature on or off', () {
      final features = Features.resolve(TargetPlatform.windows,
          preview: false, overrides: '+downloads, -webmAudio');
      expect(features.has(Feature.downloads), isTrue);
      expect(features.has(Feature.webmAudio), isFalse);
    });

    test('ignore unknown and malformed entries', () {
      expect(parseFeatureOverrides('+nope,downloads,-,+,,  +downloads '),
          {Feature.downloads: true});
    });

    test('the last entry for a name wins', () {
      expect(parseFeatureOverrides('+downloads,-downloads'),
          {Feature.downloads: false});
    });
  });

  test('current follows the platform and can be pinned', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    expect(Features.current.platform, TargetPlatform.windows);
    expect(Features.current.has(Feature.nativePreview), isFalse);
    Features.debugUse(Features.only({Feature.nativePreview}));
    expect(Features.current.has(Feature.nativePreview), isTrue);
  });
}
