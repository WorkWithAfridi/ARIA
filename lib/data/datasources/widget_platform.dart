part of '../../app/app.dart';

/// A tap on a home screen widget, forwarded to the session.
class WidgetCommand {
  const WidgetCommand(this.type, [this.args = const {}]);
  final String type;
  final Map<String, Object?> args;

  String? get id => args['id'] as String?;
}

/// Pushes the widget snapshot to the home screen widgets and receives their
/// taps. Android only; other platforms have no bridge.
abstract interface class WidgetBridge {
  /// Taps that arrive while the session is running.
  Stream<WidgetCommand> get commands;

  /// Replaces what the widgets show.
  Future<void> update(Map<String, Object?> snapshot);

  /// Taps that arrived while the app was not running. Call once the session
  /// has restored; later taps arrive on [commands].
  Future<List<WidgetCommand>> takePending();

  /// Asks the launcher to pin a widget (`nowPlaying` or `start`). Returns
  /// false when the launcher cannot or the request failed.
  Future<bool> pin(String widget);
}

class AndroidWidgetBridge implements WidgetBridge {
  AndroidWidgetBridge() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'command') {
        final command = _parse(call.arguments);
        if (command != null) _commands.add(command);
      }
      return null;
    });
  }
  static const _channel = MethodChannel('stillwave/widgets');
  final _commands = StreamController<WidgetCommand>.broadcast();

  static bool get available =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static WidgetCommand? _parse(Object? raw) {
    if (raw is! Map) return null;
    final type = raw['type'];
    if (type is! String || type.isEmpty) return null;
    return WidgetCommand(type, {
      for (final entry in raw.entries)
        if (entry.key is String && entry.key != 'type')
          entry.key as String: entry.value
    });
  }

  @override
  Stream<WidgetCommand> get commands => _commands.stream;

  @override
  Future<void> update(Map<String, Object?> snapshot) async {
    try {
      await _channel.invokeMethod<void>('update', jsonEncode(snapshot));
    } catch (_) {
      // Widgets are a convenience; a failed push must never affect playback.
    }
  }

  @override
  Future<bool> pin(String widget) async {
    try {
      return await _channel.invokeMethod<bool>('pin', widget) ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<List<WidgetCommand>> takePending() async {
    try {
      final rows = await _channel.invokeListMethod<Object?>('takePending');
      return [
        for (final row in rows ?? const <Object?>[])
          if (_parse(row) case final command?) command
      ];
    } catch (_) {
      return const [];
    }
  }
}
