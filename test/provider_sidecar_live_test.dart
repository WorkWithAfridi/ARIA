// Runs the real Windows sidecar. Opt in, because it needs the network and a
// built core:
//   android\gradlew.bat -p native\desktop installDist
//   flutter test test/provider_sidecar_live_test.dart --dart-define=STILLWAVE_LIVE=true
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stillwave/main.dart';

void main() {
  const live = bool.fromEnvironment('STILLWAVE_LIVE');
  final command = live ? locateCoreCommand() : null;

  test('the sidecar answers search, home and resolve through Dart', () async {
    Features.debugUse(Features.only({Feature.providerSidecar},
        platform: TargetPlatform.windows));
    final transport = CoreProcessTransport(
        () => startCoreProcess(command!.executable, command.arguments));
    MetrolistPlatform.useTransport(transport);
    addTearDown(() async {
      Features.debugUse(null);
      await transport.close();
    });

    final songs = await MetrolistPlatform.search('daft punk');
    expect(songs, isNotEmpty);
    final home = await MetrolistPlatform.home();
    expect(home.sections, isNotEmpty);
    final sources = await MetrolistPlatform.resolve(songs.first, {}, true);
    expect(sources, isNotEmpty);
    expect(sources.first.uri.scheme, 'https');
  }, skip: command == null ? 'set STILLWAVE_LIVE=true and build the core' : false,
      timeout: const Timeout(Duration(seconds: 90)));
}
