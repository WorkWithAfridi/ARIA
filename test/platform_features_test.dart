import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aria/main.dart';

/// Android features at `preview`: on in debug and profile builds only.
const _androidPreview = {
  Feature.localLibrary,
  ..._providerPreview,
  Feature.newPipeEngine
};

/// Stream providers (docs/PROVIDERS.md): preview where the shared core runs.
const _providerPreview = {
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
    Feature.spotifyImport,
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

  test('a change to one platform does not move another', () {
    // Android's behaviour must not depend on any other platform's row.
    final android = Features.resolve(TargetPlatform.android, preview: true);
    expect(android.enabled,
        {..._shipped[TargetPlatform.android]!, ..._androidPreview});
  });

  test('stream providers are a preview where the core runs', () {
    const core = {
      TargetPlatform.android,
      TargetPlatform.iOS,
      TargetPlatform.windows,
      TargetPlatform.macOS,
    };
    for (final platform in TargetPlatform.values) {
      final preview = Features.resolve(platform, preview: true);
      final release = Features.resolve(platform, preview: false);
      for (final feature in _providerPreview) {
        expect(preview.has(feature), core.contains(platform),
            reason: '${feature.name} on ${platform.name}');
        expect(release.has(feature), isFalse,
            reason: '${feature.name} on ${platform.name}');
      }
      // NewPipe needs the JVM; yt-dlp needs a desktop.
      expect(preview.has(Feature.newPipeEngine),
          core.contains(platform) && platform != TargetPlatform.iOS,
          reason: platform.name);
      expect(
          preview.has(Feature.ytDlpEngine),
          platform == TargetPlatform.windows ||
              platform == TargetPlatform.macOS,
          reason: platform.name);
    }
  });

  test('local files are an Android and Windows preview only', () {
    for (final platform in TargetPlatform.values) {
      final features = Features.resolve(platform, preview: true);
      expect(
          features.has(Feature.localLibrary),
          platform == TargetPlatform.android ||
              platform == TargetPlatform.windows,
          reason: platform.name);
      expect(features.has(Feature.localFolders),
          platform == TargetPlatform.windows,
          reason: platform.name);
    }
    expect(
        Features.resolve(TargetPlatform.windows, preview: false)
            .has(Feature.localLibrary),
        isFalse);
    expect(
        Features.resolve(TargetPlatform.android, preview: false)
            .has(Feature.localLibrary),
        isFalse);
  });

  test('audio rollout is limited to Android and Windows', () {
    for (final platform in TargetPlatform.values.where(
      (p) => p != TargetPlatform.android && p != TargetPlatform.windows,
    )) {
      final features = Features.resolve(platform, preview: true);
      for (final feature in _audioFeatures) {
        expect(features.has(feature), isFalse,
            reason: '${feature.name} on ${platform.name}');
      }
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
    expect(Features.resolve(TargetPlatform.iOS, preview: true).enabled,
        {..._iosShipped, ..._providerPreview});
    expect(Features.resolve(TargetPlatform.iOS, preview: false).enabled,
        _iosShipped);
  });

  test('macOS ships its desktop features in release builds (docs/MACOS.md)',
      () {
    final release = Features.resolve(TargetPlatform.macOS, preview: false);
    expect(release.enabled, _shipped[TargetPlatform.macOS]);
    expect(Features.resolve(TargetPlatform.macOS, preview: true).enabled, {
      ...release.enabled,
      ..._providerPreview,
      Feature.newPipeEngine,
      Feature.ytDlpEngine,
    });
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
    final web =
        Features.resolve(TargetPlatform.android, isWeb: true, preview: false);
    expect(web.enabled.difference({Feature.webmAudio}), isEmpty);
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
