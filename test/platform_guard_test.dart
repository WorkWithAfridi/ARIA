import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Platform decisions live in `lib/core/platform/features.dart`. Anything
/// else that reads the operating system can change one platform's behaviour
/// while reviewing another, so it fails here.
void main() {
  const allowed = {'lib/core/platform/features.dart'};
  final forbidden = <String, RegExp>{
    'defaultTargetPlatform': RegExp(r'\bdefaultTargetPlatform\b'),
    'TargetPlatform.x': RegExp(r'\bTargetPlatform\.\w+'),
    'kIsWeb': RegExp(r'\bkIsWeb\b'),
    'Platform.isX': RegExp(r'\bPlatform\.(is\w+|operatingSystem)\b'),
    // `dart:io` is imported once, as `io`, in app.dart for process spawning.
    'dart:io': RegExp('''import\\s+['"]dart:io['"](?!\\s+as\\s+io)'''),
  };

  test('only features.dart reads the platform', () {
    final offenders = <String>[];
    for (final file in Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))) {
      final path = file.path.replaceAll('\\', '/');
      if (allowed.contains(path)) continue;
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (line.trimLeft().startsWith('//')) continue;
        for (final entry in forbidden.entries) {
          if (entry.value.hasMatch(line)) {
            offenders.add('$path:${i + 1} uses ${entry.key}');
          }
        }
      }
    }
    expect(offenders, isEmpty,
        reason: 'Use Features.current.has(Feature.x) instead:\n'
            '${offenders.join('\n')}');
  });
}
