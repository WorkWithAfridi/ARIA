part of '../../app/app.dart';

@immutable
class TrackThemeState {
  const TrackThemeState({this.trackId = '', this.seedColor});
  final String trackId;
  final Color? seedColor;

  @override
  bool operator ==(Object other) =>
      other is TrackThemeState &&
      other.trackId == trackId &&
      other.seedColor == seedColor;

  @override
  int get hashCode => Object.hash(trackId, seedColor);
}

/// Updates the global palette only when the selected track or its artwork changes.
class TrackThemeViewModel extends Cubit<TrackThemeState> {
  TrackThemeViewModel(this._playback, this._preferences)
      : super(const TrackThemeState()) {
    _playbackSubscription = _playback.stream.listen(_trackChanged);
    _preferencesSubscription = _preferences.stream.listen((_) {
      if (_preferences.state.dynamicTheme) {
        _activeKey = null;
        _trackChanged(_playback.state);
      } else {
        _activeKey = null;
        ++_generation;
      }
    });
    _trackChanged(_playback.state);
  }

  final PlaybackViewModel _playback;
  final PreferencesViewModel _preferences;
  late final StreamSubscription<PlaybackState> _playbackSubscription;
  late final StreamSubscription<PreferencesState> _preferencesSubscription;
  final Map<String, Color> _seedCache = {};
  int _generation = 0;
  String? _activeKey;

  void _trackChanged(PlaybackState playback) {
    if (isClosed || !_preferences.state.dynamicTheme) return;
    final song = playback.current;
    final key = song.artworkUrl ?? 'asset:${song.artworkId}';
    if (_activeKey == key) return;
    _activeKey = key;

    final generation = ++_generation;
    final cached = _seedCache.remove(key);
    if (cached != null) {
      _seedCache[key] = cached;
      emit(TrackThemeState(trackId: key, seedColor: cached));
      return;
    }

    // Keep the previous palette during extraction for a smooth
    // transition from one artwork palette to the next.
    emit(TrackThemeState(trackId: key, seedColor: state.seedColor));
    unawaited(_extractSeed(song).then((seed) {
      if (isClosed || generation != _generation) return;
      if (seed == null) {
        emit(TrackThemeState(trackId: key));
        return;
      }
      _seedCache[key] = seed;
      while (_seedCache.length > 32) {
        _seedCache.remove(_seedCache.keys.first);
      }
      emit(TrackThemeState(trackId: key, seedColor: seed));
    }).catchError((Object _) {
      if (!isClosed && generation == _generation) {
        emit(TrackThemeState(trackId: key));
      }
    }));
  }

  Future<Color?> _extractSeed(Song song) async {
    final url = song.artworkUrl;
    if (url == null && !song.hasBundledArtwork) return null;
    final ImageProvider<Object> source = url == null
        ? AssetImage('assets/artwork/${song.artworkId}.png')
        : artworkImageProvider(sizedArtworkUrl(url, 96)!);
    final provider = ResizeImage(source, width: 96, height: 96);
    final pixels = await _readArtworkPixels(provider);
    if (pixels == null || pixels.isEmpty) return null;
    return Color(await compute(_seedFromArtworkPixels, pixels));
  }

  Future<List<int>?> _readArtworkPixels(ImageProvider<Object> provider) async {
    final completer = Completer<List<int>?>();
    late final ImageStream stream;
    late final ImageStreamListener listener;
    stream = provider.resolve(const ImageConfiguration());
    listener = ImageStreamListener(
      (info, _) {
        unawaited(() async {
          try {
            final data =
                await info.image.toByteData(format: ui.ImageByteFormat.rawRgba);
            if (!completer.isCompleted) {
              completer.complete(data?.buffer.asUint8List().toList());
            }
          } catch (error, stackTrace) {
            if (!completer.isCompleted) {
              completer.completeError(error, stackTrace);
            }
          } finally {
            info.dispose();
            stream.removeListener(listener);
          }
        }());
      },
      onError: (Object error, StackTrace? stackTrace) {
        if (!completer.isCompleted) {
          completer.completeError(error, stackTrace ?? StackTrace.current);
        }
        stream.removeListener(listener);
      },
    );
    stream.addListener(listener);
    try {
      return await completer.future.timeout(const Duration(seconds: 12));
    } finally {
      stream.removeListener(listener);
    }
  }

  @override
  Future<void> close() async {
    ++_generation;
    await _playbackSubscription.cancel();
    await _preferencesSubscription.cancel();
    await super.close();
  }
}

Future<int> _seedFromArtworkPixels(List<int> rgba) async {
  final pixels = <int>[];
  for (var index = 0; index + 3 < rgba.length; index += 4) {
    final alpha = rgba[index + 3];
    if (alpha < 128) continue;
    pixels.add((alpha << 24) |
        (rgba[index] << 16) |
        (rgba[index + 1] << 8) |
        rgba[index + 2]);
  }
  if (pixels.isEmpty) return defaultThemeSeedColor.toARGB32();
  final result = await QuantizerCelebi().quantize(pixels, 8);
  return Score.score(result.colorToCount).first;
}
