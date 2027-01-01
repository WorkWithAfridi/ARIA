/// How ARIA talks to a page that frames it (docs/WEB_EMBED.md). Every message
/// is a flat map with `aria: 1` and a `type`.
library;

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

/// The framing page. [messages] carries only data from that page and an
/// allowed origin; [send] reaches only an allowed origin.
abstract interface class EmbedPort {
  Stream<Object?> get messages;
  void send(Map<String, Object?> message);
}
