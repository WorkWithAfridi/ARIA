import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart';

import '../../app/contracts/downloads_gateway.dart';
import '../../core/platform/features.dart';
import '../../domain/domain.dart';

@immutable
class DownloadsState {
  DownloadsState(
      {Set<String>? completed,
      Map<String, double>? progress,
      Map<String, String>? files,
      Map<String, String>? errors,
      Map<String, String>? stages,
      this.format = DownloadFormat.original})
      : completed = Set.unmodifiable(completed ?? const {}),
        progress = Map.unmodifiable(progress ?? const {}),
        files = Map.unmodifiable(files ?? const {}),
        errors = Map.unmodifiable(errors ?? const {}),
        stages = Map.unmodifiable(stages ?? const {});
  final Set<String> completed;
  final Map<String, double> progress;
  final Map<String, String> files, errors, stages;
  final DownloadFormat format;
  DownloadsState copyWith(
          {Set<String>? completed,
          Map<String, double>? progress,
          Map<String, String>? files,
          Map<String, String>? errors,
          Map<String, String>? stages,
          DownloadFormat? format}) =>
      DownloadsState(
          format: format ?? this.format,
          completed: completed ?? this.completed,
          progress: progress ?? this.progress,
          files: files ?? this.files,
          errors: errors ?? this.errors,
          stages: stages ?? this.stages);
}

class DownloadsViewModel extends Cubit<DownloadsState>
    implements DownloadedTracks {
  DownloadsViewModel(this._gateway) : super(DownloadsState()) {
    _progressSubscription = _gateway.progress.listen((event) {
      if (isClosed) return;
      final id = event.id;
      if (state.progress.containsKey(id)) {
        emit(state.copyWith(
            stages: {...state.stages, id: event.stage},
            progress: {...state.progress, id: event.progress.clamp(0, .99)}));
      }
    });
  }
  final DownloadsGateway _gateway;
  late final StreamSubscription<TrackDownloadProgress> _progressSubscription;

  /// The format sent to the platform. Without `originalDownloads` every
  /// download is the original MP3 at 192 kbps; with `containerDownloads`
  /// (no encoder on the device) it is always the original stream.
  DownloadFormat get format => Features.current.has(Feature.containerDownloads)
      ? DownloadFormat.original
      : Features.current.has(Feature.originalDownloads)
          ? state.format
          : DownloadFormat.mp3;

  void setFormat(DownloadFormat value) => emit(state.copyWith(format: value));

  Map<String, Object> get persisted => {'downloadFormat': state.format.name};

  Future<void> _queue = Future.value();
  final _cancelled = <String>{};
  Future<void> toggle(Song song,
      [PlaybackResolver? resolver, bool wifiOnly = false]) async {
    if (isClosed) return;
    if (state.progress.containsKey(song.id)) {
      _cancelled.add(song.id);
      await _gateway.cancel(song.id);
      return;
    }
    final file = state.files[song.id];
    if (file != null) {
      if (await _gateway.delete(file) || !await _gateway.exists(file)) {
        emit(state.copyWith(
            files: {...state.files}..remove(song.id),
            completed: {...state.completed}..remove(song.id)));
      }
      return;
    }
    if (!Features.current.has(Feature.downloads) || resolver == null) {
      emit(state.copyWith(errors: {
        ...state.errors,
        song.id: 'Downloads are not available on this device.'
      }));
      return;
    }
    _cancelled.remove(song.id);
    emit(state.copyWith(
        progress: {...state.progress, song.id: 0},
        errors: {...state.errors}..remove(song.id)));
    try {
      final previous = _queue;
      final gate = Completer<void>();
      _queue = gate.future;
      await previous;
      try {
        if (_cancelled.contains(song.id)) return;
        final sources = await resolver.resolve(song);
        final direct = sources
            .where((source) =>
                source.uri.scheme == 'https' ||
                source.uri.scheme == 'aria-sabr')
            .toList();
        if (_cancelled.contains(song.id)) return;
        if (direct.isEmpty)
          throw StateError(
              'No downloadable audio source is available. Try again later.');
        final uri = await _gateway.download(song, direct.first,
            wifiOnly: wifiOnly,
            format: format,
            mp3Bitrate: Features.current.has(Feature.originalDownloads)
                ? '320k'
                : '192k');
        if (uri != null)
          emit(state.copyWith(
              files: {...state.files, song.id: uri},
              completed: {...state.completed, song.id}));
      } finally {
        gate.complete();
      }
    } catch (error) {
      if (!_cancelled.contains(song.id))
        emit(state.copyWith(errors: {
          ...state.errors,
          song.id: error is DownloadFailure
              ? error.message ?? 'Download failed. Tap to retry.'
              // "No downloadable audio source…" says what is wrong.
              : error is StateError
                  ? error.message
                  : 'Download failed. Tap to retry.'
        }));
    } finally {
      _cancelled.remove(song.id);
      if (!isClosed)
        emit(state.copyWith(
            progress: {...state.progress}..remove(song.id),
            stages: {...state.stages}..remove(song.id)));
    }
  }

  @override
  Future<void> close() async {
    for (final id in state.progress.keys) {
      _cancelled.add(id);
      await _gateway.cancel(id);
    }
    await _queue;
    await _progressSubscription.cancel();
    return super.close();
  }

  /// Size in bytes of each downloaded file, by song id. Empty when the
  /// platform cannot report it.
  Future<Map<String, int>> fileSizes() async {
    final sizes = <String, int>{};
    for (final entry in state.files.entries) {
      try {
        final size = await _gateway.size(entry.value);
        if (size != null && size > 0) sizes[entry.key] = size;
      } catch (_) {
        return sizes;
      }
    }
    return sizes;
  }

  void forget(String id) => emit(state.copyWith(
      files: {...state.files}..remove(id),
      completed: {...state.completed}..remove(id)));

  Future<void> share(String id) async {
    final file = state.files[id];
    if (file != null) await _gateway.share(file);
  }

  @override
  bool hasFile(String id) => state.files.containsKey(id);

  @override
  Future<String?> findFile(String id) async {
    final file = state.files[id];
    if (file == null) return null;
    final current = await _gateway.locate(file);
    if (isClosed || state.files[id] != file) return current;
    if (current == null) {
      forget(id);
    } else if (current != file) {
      emit(state.copyWith(files: {...state.files, id: current}));
    }
    return current;
  }

  Future<void> restore(Map<String, dynamic> data) async {
    final stored = Map<String, String>.from(data['downloadFiles'] ?? {});
    final files = <String, String>{};
    for (final entry in stored.entries) {
      final current = await _gateway.locate(entry.value);
      if (current != null) files[entry.key] = current;
    }
    // Finished in a background transfer after the app was ended (only the
    // iOS host transfers in the background).
    final recovered = Features.current.has(Feature.containerDownloads)
        ? await _gateway.recovered()
        : const <String, String>{};
    for (final entry in recovered.entries) {
      final current = await _gateway.locate(entry.value);
      if (current != null) files[entry.key] = current;
    }
    final format = DownloadFormat.values
        .where((value) => value.name == data['downloadFormat'])
        .firstOrNull;
    emit(state.copyWith(
        files: files, completed: files.keys.toSet(), format: format));
  }
}

typedef DownloadsCubit = DownloadsViewModel;
