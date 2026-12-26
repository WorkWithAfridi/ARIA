import 'dart:async';

import '../../domain/domain.dart';

typedef TransportAvailability = ({bool canNext, bool canPrevious});

/// Binds the session's playback and equalizer state to optional engine capabilities.
class PlaybackEngineBindings {
  PlaybackEngineBindings(this._engine);

  final AudioEngine? _engine;
  final _subscriptions = <StreamSubscription<Object?>>[];
  AudioEqualizerSettings? _appliedEqualizer;
  TransportAvailability? _appliedTransport;

  void bind({
    required AudioEqualizerSettings initialEqualizer,
    required Stream<AudioEqualizerSettings> equalizerSettings,
    required void Function(EqualizerProcessingStatus) onEqualizerStatus,
    required void Function(AudioOutputDevice) onOutput,
    required TransportAvailability initialTransport,
    required Stream<TransportAvailability> transportAvailability,
    required void Function(RemoteTransportCommand) onRemoteCommand,
  }) {
    final engine = _engine;
    if (engine is EqualizerAudioEngine) {
      applyEqualizer(initialEqualizer);
      _subscriptions
        ..add(engine.equalizerStatuses.listen(onEqualizerStatus))
        ..add(equalizerSettings.listen(applyEqualizer));
    }
    if (engine is OutputAwareAudioEngine) {
      _subscriptions.add(engine.outputs.listen(onOutput));
    }
    if (engine is RemoteTransportAudioEngine) {
      void applyTransport(TransportAvailability availability) {
        if (_appliedTransport == availability) return;
        _appliedTransport = availability;
        engine.updateTransport(
            canNext: availability.canNext,
            canPrevious: availability.canPrevious);
      }

      _subscriptions.add(engine.remoteCommands.listen(onRemoteCommand));
      applyTransport(initialTransport);
      _subscriptions.add(transportAvailability.listen(applyTransport));
    }
  }

  void applyEqualizer(AudioEqualizerSettings settings) {
    final engine = _engine;
    if (engine is! EqualizerAudioEngine || _appliedEqualizer == settings)
      return;
    _appliedEqualizer = settings;
    engine.updateEqualizer(settings);
  }

  Future<void> close() async {
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _subscriptions.clear();
  }
}
