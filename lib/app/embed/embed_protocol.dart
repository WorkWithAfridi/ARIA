/// How ARIA talks to a page that frames it (docs/WEB_EMBED.md). Every message
/// is a flat map with `aria: 1` and a `type`.
library;

import 'dart:async';

const embedProtocolVersion = 1;

/// The origins in a comma-separated list, as `ARIA_EMBED_ORIGINS` has them.
/// Anything that is not a plain http(s) origin is dropped.
Set<String> parseEmbedOrigins(String list) => {
      for (final entry in list.split(','))
        if (Uri.tryParse(entry.trim()) case final uri?
            when (uri.scheme == 'https' || uri.scheme == 'http') &&
                uri.host.isNotEmpty)
          uri.origin,
    };

/// What the page asks for.
sealed class EmbedCommand {
  const EmbedCommand();

  /// Null for anything that is not a valid message of this protocol.
  static EmbedCommand? tryParse(Object? data) {
    if (data is! Map || data['aria'] != embedProtocolVersion) return null;
    return switch (data['type']) {
      'mode' => switch (data['mode']) {
          'mini' => const EmbedModeCommand(mini: true),
          'full' => const EmbedModeCommand(mini: false),
          _ => null,
        },
      'appearance' => EmbedAppearanceCommand(
          dark: switch (data['theme']) {
            'dark' => true,
            'light' => false,
            _ => null,
          },
          reducedMotion: data['reducedMotion'] == true),
      'pause' => const EmbedPauseCommand(),
      _ => null,
    };
  }
}

class EmbedModeCommand extends EmbedCommand {
  const EmbedModeCommand({required this.mini});
  final bool mini;
}

class EmbedAppearanceCommand extends EmbedCommand {
  const EmbedAppearanceCommand({required this.dark, this.reducedMotion = false});

  /// Null when the page named no theme ARIA knows.
  final bool? dark;
  final bool reducedMotion;
}

class EmbedPauseCommand extends EmbedCommand {
  const EmbedPauseCommand();
}

/// Whether the icon rail is in view: on screen, with no full player, sheet or
/// dialog over it. The framing page puts a button of its own in the rail's
/// free slot and takes it away with the rail.
class RailPresence {
  RailPresence._();
  static final RailPresence instance = RailPresence._();

  final _shown = <Object>{};
  final _changes = StreamController<void>.broadcast();

  /// The rail keeps a slot above Settings free for the page.
  bool embedded = false;

  bool get shown => _shown.isNotEmpty;
  Stream<void> get changes => _changes.stream;

  /// Every page draws its own rail, so each reports for itself.
  void report(Object rail, {required bool shown}) {
    if (shown ? _shown.add(rail) : _shown.remove(rail)) _changes.add(null);
  }
}

/// The framing page. [messages] carries only data from that page and an
/// allowed origin; [send] reaches only an allowed origin.
abstract interface class EmbedPort {
  Stream<Object?> get messages;
  void send(Map<String, Object?> message);
}
