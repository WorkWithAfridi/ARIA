import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart';

import 'playback_view_model.dart';

@immutable
class SleepTimerState {
  const SleepTimerState({this.endsAt, this.endOfTrack = false});

  /// When playback pauses; null when no timed sleep is set.
  final DateTime? endsAt;

  /// Pause when the current track ends instead.
  final bool endOfTrack;
  bool get active => endsAt != null || endOfTrack;
}

/// Pauses playback after a delay or at the end of the current track. One
/// timer, no work on progress ticks; cancelled on close.
class SleepTimerViewModel extends Cubit<SleepTimerState> {
  SleepTimerViewModel(this.playback, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now,
        super(const SleepTimerState()) {
    playback.onStoppedAfterCurrent = () {
      if (!isClosed) emit(const SleepTimerState());
    };
  }

  final PlaybackViewModel playback;
  final DateTime Function() _clock;
  Timer? _timer;

  static const choices = [
    Duration(minutes: 15),
    Duration(minutes: 30),
    Duration(minutes: 45),
    Duration(hours: 1),
  ];

  void start(Duration duration) {
    cancel();
    _timer = Timer(duration, _fire);
    emit(SleepTimerState(endsAt: _clock().add(duration)));
  }

  void endOfTrack() {
    cancel();
    playback.stopAfterCurrent = true;
    emit(const SleepTimerState(endOfTrack: true));
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
    playback.stopAfterCurrent = false;
    if (state.active) emit(const SleepTimerState());
  }

  void _fire() {
    _timer = null;
    final now = playback.state;
    if (now.playing || now.busy) playback.toggle();
    emit(const SleepTimerState());
  }

  @override
  Future<void> close() {
    _timer?.cancel();
    return super.close();
  }
}
