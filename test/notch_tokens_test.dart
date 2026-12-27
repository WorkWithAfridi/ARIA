import 'dart:io';
import 'dart:ui';

import 'package:aria/main.dart';
import 'package:flutter_test/flutter_test.dart';

/// The macOS notch player draws natively with a copy of the ZORA Studio
/// tokens (docs/MACOS_NOTCH.md NI-D3). This keeps the copy honest.
void main() {
  final swift = File('macos/Runner/Notch/StudioStyle.swift').readAsStringSync();

  int swiftColor(String name) {
    final match = RegExp('static let $name = hex\\(0x([0-9A-Fa-f]{6})\\)')
        .firstMatch(swift);
    expect(match, isNotNull, reason: 'StudioStyle.$name is missing');
    return int.parse(match!.group(1)!, radix: 16);
  }

  num swiftNumber(String name) {
    final match =
        RegExp('static let $name(?:: CGFloat)? = ([0-9.]+)').firstMatch(swift);
    expect(match, isNotNull, reason: 'StudioStyle.$name is missing');
    return num.parse(match!.group(1)!);
  }

  int rgb(Color color) => color.toARGB32() & 0xFFFFFF;

  test('Obsidian colours match StudioPalette', () {
    final expected = {
      'canvas': StudioPalette.obsidianCanvas,
      'surface': StudioPalette.obsidianSurface,
      'interactive': StudioPalette.obsidianInteractive,
      'interactiveHigh': StudioPalette.obsidianInteractiveHigh,
      'foreground': StudioPalette.obsidianForeground,
      'secondary': StudioPalette.obsidianSecondary,
      'muted': StudioPalette.obsidianMuted,
      'border': StudioPalette.obsidianBorder,
      'placeholder': StudioPalette.placeholderDark,
    };
    for (final entry in expected.entries) {
      expect(swiftColor(entry.key), rgb(entry.value), reason: entry.key);
    }
  });

  test('spacing, radii and motion match the Dart tokens', () {
    final expected = <String, num>{
      's4': Space.s4,
      's8': Space.s8,
      's12': Space.s12,
      's16': Space.s16,
      's20': Space.s20,
      's24': Space.s24,
      'radiusCompact': Radii.compact,
      'radiusControl': Radii.control,
      'radiusCard': Radii.card,
      'radiusSheet': Radii.sheet,
      'motionPress': StudioMotion.press,
      'motionState': StudioMotion.state,
      'motionNavigation': StudioMotion.navigation,
      'motionPlayer': StudioMotion.player,
    };
    for (final entry in expected.entries) {
      expect(swiftNumber(entry.key), entry.value, reason: entry.key);
    }
  });
}
