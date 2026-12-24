// Runs the real Windows sidecar. Opt in, because it needs the network and a
// built core:
//   android\gradlew.bat -p native\desktop installDist
//   flutter test test/provider_sidecar_live_test.dart --dart-define=ARIA_LIVE=true
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aria/main.dart';

void main() {
  const live = bool.fromEnvironment('ARIA_LIVE');
  final command = live ? locateCoreCommand() : null;

  test('the sidecar answers search, home and resolve through Dart', () async {
    Features.debugUse(Features.only({Feature.providerSidecar},
        platform: TargetPlatform.windows));
    final transport = CoreProcessTransport(
        () => startCoreProcess(command!.executable, command.arguments));
    CatalogPlatform.useTransport(transport);
    addTearDown(() async {
      Features.debugUse(null);
      await transport.close();
    });

    final songs = await CatalogPlatform.search('daft punk');
    expect(songs, isNotEmpty);
    final home = await CatalogPlatform.home();
    expect(home.sections, isNotEmpty);
    final sources = await CatalogPlatform.resolve(songs.first, {}, true);
    expect(sources, isNotEmpty);
    expect(sources.first.uri.scheme, 'https');
  }, skip: command == null ? 'set ARIA_LIVE=true and build the core' : false,
      timeout: const Timeout(Duration(seconds: 90)));
}
