import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final _dependency = RegExp(
    r'''^\s*(?:import|export|part(?: of)?)\s+['"]([^'"]+)['"]''',
    multiLine: true);

Iterable<File> _dartFiles(String path) => Directory(path)
    .listSync(recursive: true)
    .whereType<File>()
    .where((file) => file.path.endsWith('.dart'));

String _resolve(File file, String dependency) {
  const appPackage = 'package:aria/';
  if (dependency.startsWith(appPackage)) {
    return Directory.current.uri
        .resolve('lib/${dependency.substring(appPackage.length)}')
        .path;
  }
  final uri = Uri.parse(dependency);
  return uri.hasScheme ? dependency : file.absolute.uri.resolveUri(uri).path;
}

void main() {
  test('domain imports only Dart, pure utilities and its own files', () {
    const dartLibraries = {
      'dart:async',
      'dart:collection',
      'dart:convert',
      'dart:math',
      'dart:typed_data',
    };
    final domain = Directory('lib/domain').absolute.uri.path;
    final offenders = <String>[];
    for (final file in _dartFiles('lib/domain')) {
      for (final match in _dependency.allMatches(file.readAsStringSync())) {
        final dependency = _resolve(file, match[1]!);
        if (dependency.startsWith(domain) ||
            dartLibraries.contains(dependency) ||
            dependency.startsWith('package:collection/') ||
            dependency.startsWith('package:meta/')) continue;
        offenders.add('${file.path} imports ${match[1]}');
      }
    }
    expect(offenders, isEmpty);
  });

  test('standalone ViewModels have no composition or data adapter dependencies',
      () {
    final lib = Directory('lib').absolute.uri;
    final forbidden = [
      'main.dart',
      'app/app.dart',
      'app/session/music_session.dart',
      'data/',
      'presentation/views/',
      'presentation/widgets/',
    ].map((path) => lib.resolve(path).path);
    final offenders = <String>[];
    for (final file in _dartFiles('lib/presentation/viewmodels')) {
      final source = file.readAsStringSync();
      if (source.startsWith('part of ')) continue;
      for (final match in _dependency.allMatches(source)) {
        final dependency = _resolve(file, match[1]!);
        if (dependency == 'package:flutter/services.dart' ||
            dependency.startsWith('package:shared_preferences/') ||
            forbidden.any(dependency.startsWith)) {
          offenders.add('${file.path} imports ${match[1]}');
        }
      }
    }
    expect(offenders, isEmpty);
  });
}
