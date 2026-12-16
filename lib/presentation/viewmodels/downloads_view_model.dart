part of '../../app/app.dart';

@immutable
class DownloadsState {
  final Set<String> completed;
  final Map<String, double> progress;
  DownloadsState({Set<String>? completed, Map<String, double>? progress})
      : completed = Set.unmodifiable(completed ?? const {}),
        progress = Map.unmodifiable(progress ?? const {});
  DownloadsState copyWith(
          {Set<String>? completed, Map<String, double>? progress}) =>
      DownloadsState(
          completed: completed ?? this.completed,
          progress: progress ?? this.progress);
}

class DownloadsViewModel extends Cubit<DownloadsState> {
  DownloadsViewModel() : super(DownloadsState());
  final Map<String, Timer> _timers = {};
  void toggle(Song song) {
    if (state.completed.contains(song.id)) {
      emit(state.copyWith(completed: {...state.completed}..remove(song.id)));
      return;
    }
    if (state.progress.containsKey(song.id)) {
      _timers.remove(song.id)?.cancel();
      emit(state.copyWith(progress: {...state.progress}..remove(song.id)));
      return;
    }
    emit(state.copyWith(progress: {...state.progress, song.id: 0}));
    _timers[song.id] =
        Timer.periodic(const Duration(milliseconds: 250), (timer) {
      if (isClosed) {
        timer.cancel();
        return;
      }
      final progress = (state.progress[song.id] ?? 0) + .1;
      if (progress >= .999) {
        timer.cancel();
        _timers.remove(song.id);
        emit(state.copyWith(
            progress: {...state.progress}..remove(song.id),
            completed: {...state.completed, song.id}));
      } else {
        emit(state.copyWith(progress: {...state.progress, song.id: progress}));
      }
    });
  }

  void restore(Map<String, dynamic> data) => emit(state.copyWith(
      completed: data['downloads'] == null
          ? null
          : Set<String>.from(data['downloads'])));
  @override
  Future<void> close() {
    for (final timer in _timers.values) timer.cancel();
    _timers.clear();
    return super.close();
  }
}

typedef DownloadsCubit = DownloadsViewModel;
