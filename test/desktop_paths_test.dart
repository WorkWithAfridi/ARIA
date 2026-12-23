import 'package:flutter_test/flutter_test.dart';
import 'package:stillwave/main.dart';

/// The sidecar locator and desktop folders pick a layout by which files
/// exist, so one platform's order never changes another's. Paths use `/`
/// because the test host does; the logic is separator-agnostic.
void main() {
  ({String executable, List<String> arguments})? locate({
    required String exe,
    Set<String> files = const {},
    Set<String> dirs = const {},
    Map<String, String> env = const {'HOME': '/Users/me'},
  }) =>
      locateCoreCommand(
        environment: env,
        executable: exe,
        fileExists: files.contains,
        directoryExists: dirs.contains,
      );

  test('Windows bundle uses javaw.exe and the core folder beside the exe', () {
    final command = locate(
      exe: '/Program Files/Stillwave/stillwave.exe',
      env: const {'LOCALAPPDATA': '/AppData/Local'},
      files: {'/Program Files/Stillwave/core/runtime/bin/javaw.exe'},
      dirs: {'/Program Files/Stillwave/core/lib'},
    )!;
    expect(command.executable,
        '/Program Files/Stillwave/core/runtime/bin/javaw.exe');
    expect(command.arguments, contains('/Program Files/Stillwave/core/lib/*'));
    expect(command.arguments,
        contains('--data-dir=/AppData/Local/Stillwave/core'));
  });

  test('macOS bundle uses Contents/Resources/core', () {
    const contents = '/Applications/Stillwave.app/Contents';
    final command = locate(
      exe: '$contents/MacOS/stillwave',
      files: {'$contents/MacOS/../Resources/core/runtime/bin/java'},
      dirs: {
        '$contents/MacOS/../Resources/core/lib',
        '/Users/me/Library/Application Support',
      },
    )!;
    expect(command.executable,
        '$contents/MacOS/../Resources/core/runtime/bin/java');
    expect(
        command.arguments, contains('$contents/MacOS/../Resources/core/lib/*'));
    expect(command.arguments, contains('-Djava.awt.headless=true'));
    expect(
        command.arguments,
        contains(
            '--data-dir=/Users/me/Library/Application Support/Stillwave/core'));
  });

  test('a debug app finds the Gradle jars by walking up to the repo', () {
    const repo = '/src/Stillwave';
    final command = locate(
      exe:
          '$repo/build/macos/Build/Products/Debug/stillwave.app/Contents/MacOS/stillwave',
      env: const {'HOME': '/Users/me', 'JAVA_HOME': '/jdk'},
      files: {'/jdk/bin/java'},
      dirs: {'$repo/native/desktop/build/install/stillwave-core/lib'},
    )!;
    expect(command.executable, '/jdk/bin/java');
    expect(command.arguments,
        contains('$repo/native/desktop/build/install/stillwave-core/lib/*'));
  });

  test('STILLWAVE_CORE wins over a bundled runtime', () {
    const contents = '/Applications/Stillwave.app/Contents';
    final command = locate(
      exe: '$contents/MacOS/stillwave',
      env: const {'HOME': '/Users/me', 'STILLWAVE_CORE': '/opt/core/run'},
      files: {
        '/opt/core/run',
        '$contents/MacOS/../Resources/core/runtime/bin/java',
      },
      dirs: {'$contents/MacOS/../Resources/core/lib'},
    )!;
    expect(command.executable, endsWith('/opt/core/run'));
  });

  test('nothing installed gives null', () {
    expect(locate(exe: '/x/stillwave'), isNull);
  });

  test('app data follows the conventional folder that exists', () {
    expect(DesktopPaths.appData(const {'LOCALAPPDATA': r'C:\L'}, (_) => false),
        startsWith(r'C:\L'));
    expect(
        DesktopPaths.appData(const {'HOME': '/Users/me'},
            (path) => path == '/Users/me/Library/Application Support'),
        '/Users/me/Library/Application Support/Stillwave');
    expect(DesktopPaths.appData(const {'HOME': '/home/me'}, (_) => false),
        '/home/me/.local/share/stillwave');
    expect(
        DesktopPaths.appData(
            const {'HOME': '/home/me', 'XDG_DATA_HOME': '/x'}, (_) => false),
        '/x/stillwave');
  });
}
