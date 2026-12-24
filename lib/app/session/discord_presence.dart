part of '../app.dart';

/// Where the Discord presence stands, for the Settings line.
enum DiscordPresenceStatus { off, waiting, connected }

/// Keeps one activity on the listener's Discord profile through the Discord
/// desktop app's local IPC (docs/DISCORD_PRESENCE.md).
///
/// Callers say what should show ([show]); this sends it when it can. It
/// waits a moment so a burst of changes sends once, stays under Discord's
/// limit of five updates in 20 seconds, and reconnects with backoff while
/// Discord is closed. It never connects just to clear an activity.
class DiscordPresence {
  DiscordPresence(
      {required this.clientId,
      DiscordConnector? connect,
      int? pid,
      DateTime Function()? clock,
      this.debounce = const Duration(seconds: 1),
      this.minRetry = const Duration(seconds: 5),
      this.maxRetry = const Duration(seconds: 60)})
      : _connect = connect ?? connectDiscord,
        _pid = pid ?? io.pid,
        _clock = clock ?? DateTime.now;

  /// The Discord application id: the ARIA application, unless a build sets
  /// `--dart-define=ARIA_DISCORD_CLIENT_ID=<id>`. Its name in the Discord
  /// Developer Portal is what profiles show: "Listening to <name>".
  static const configuredClientId =
      String.fromEnvironment('ARIA_DISCORD_CLIENT_ID',
          // The ARIA application in the Discord Developer Portal. Public.
          defaultValue: '1585592814870470809');

  /// Discord allows this many activity updates per [rateWindow].
  static const rateLimit = 5;
  static const rateWindow = Duration(seconds: 20);

  final String clientId;
  final DiscordConnector _connect;
  final int _pid;
  final DateTime Function() _clock;
  final Duration debounce, minRetry, maxRetry;

  final status = ValueNotifier(DiscordPresenceStatus.off);

  bool _enabled = false;
  bool _closed = false;
  Map<String, Object?>? _wanted;
  String? _shownKey;
  DiscordIpc? _ipc;
  bool _pumping = false;
  Timer? _timer, _expiry;
  Duration _retry = Duration.zero;
  final _sentAt = <DateTime>[];

  /// The activity Discord last accepted, for tests and diagnostics.
  Map<String, Object?>? get shown =>
      _shownKey == null ? null : _decode(_shownKey!);

  static Map<String, Object?>? _decode(String key) =>
      (jsonDecode(key) as Map?)?.cast<String, Object?>();

  /// Turns the presence on or off. Off clears the profile and disconnects.
  void enable(bool value) {
    if (_closed || value == _enabled) return;
    _enabled = value;
    if (value) {
      status.value = DiscordPresenceStatus.waiting;
      _retry = Duration.zero;
      _schedule(Duration.zero);
    } else {
      _timer?.cancel();
      status.value = DiscordPresenceStatus.off;
      unawaited(_disconnect(clear: true));
    }
  }

  /// Shows [activity] (null clears it). With [expireAfter], it clears itself
  /// after that long unless something newer arrives first.
  void show(Map<String, Object?>? activity, {Duration? expireAfter}) {
    if (_closed) return;
    _expiry?.cancel();
    _wanted = activity;
    if (activity != null && expireAfter != null) {
      _expiry = Timer(expireAfter, () => show(null));
    }
    if (_enabled) _schedule(debounce);
  }

  void _schedule(Duration delay) {
    _timer?.cancel();
    _timer = Timer(delay, () => unawaited(_pump()));
  }

  Future<void> _pump() async {
    if (_pumping || _closed || !_enabled) return;
    _pumping = true;
    try {
      while (_enabled && !_closed) {
        final wanted = _wanted;
        final key = jsonEncode(wanted);
        if (key == (_shownKey ?? 'null')) break;
        if (_ipc == null) {
          // Nothing on the profile and nothing to show: no reason to connect.
          if (wanted == null) {
            _shownKey = null;
            break;
          }
          if (!await _open()) {
            _retryLater();
            break;
          }
          continue;
        }
        final now = _clock();
        _sentAt.removeWhere((at) => now.difference(at) >= rateWindow);
        if (_sentAt.length >= rateLimit) {
          _schedule(rateWindow - now.difference(_sentAt.first));
          break;
        }
        _sentAt.add(now);
        try {
          final error = await _ipc!.setActivity(wanted, pid: _pid);
          if (error != null)
            debugPrint('Discord rejected the activity: $error');
          // A rejected activity is not retried until it changes.
          _shownKey = key;
        } catch (error) {
          debugPrint('Discord presence lost: $error');
          await _disconnect(clear: false);
          _retryLater();
          break;
        }
      }
    } finally {
      _pumping = false;
    }
  }

  Future<bool> _open() async {
    DiscordPipe? pipe;
    try {
      pipe = await _connect();
      if (pipe == null || _closed || !_enabled) {
        await pipe?.close();
        return false;
      }
      final ipc = DiscordIpc(pipe);
      await ipc.handshake(clientId);
      _ipc = ipc;
      _shownKey = null;
      _retry = Duration.zero;
      status.value = DiscordPresenceStatus.connected;
      return true;
    } catch (error) {
      debugPrint('Discord handshake failed: $error');
      try {
        await pipe?.close();
      } catch (_) {}
      return false;
    }
  }

  void _retryLater() {
    if (_closed || !_enabled) return;
    status.value = DiscordPresenceStatus.waiting;
    _retry = _retry == Duration.zero
        ? minRetry
        : Duration(
            microseconds:
                min(_retry.inMicroseconds * 2, maxRetry.inMicroseconds));
    _schedule(_retry);
  }

  Future<void> _disconnect({required bool clear}) async {
    final ipc = _ipc;
    _ipc = null;
    _shownKey = null;
    if (ipc == null) return;
    try {
      if (clear) {
        await ipc
            .setActivity(null, pid: _pid)
            .timeout(const Duration(seconds: 2));
      }
    } catch (_) {
      // Closing the pipe clears the activity too.
    } finally {
      try {
        await ipc.close();
      } catch (_) {}
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _timer?.cancel();
    _expiry?.cancel();
    await _disconnect(clear: true);
    _closed = true;
    status.value = DiscordPresenceStatus.off;
  }

  /// Discord wants text fields of 2 to 128 characters.
  static String? _text(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    if (text.length > 128) return '${text.substring(0, 127)}…';
    // A one-character title is padded with an invisible character.
    return text.length < 2 ? '$text\u2800' : text;
  }

  /// What the profile shows for [song], or null to show nothing.
  ///
  /// Playing shows the song, artist, artwork and a progress bar; paused drops
  /// the progress bar. [hideTitles] shows only "Listening to ARIA".
  static Map<String, Object?>? activityFor(Song song,
      {required bool playing,
      required int positionMs,
      required int durationMs,
      required int nowMs,
      bool hideTitles = false}) {
    final title = _text(song.title);
    if (title == null) return null;
    if (hideTitles) {
      return {
        'type': 2,
        'assets': {'large_image': 'aria', 'large_text': 'ARIA'},
        if (!playing) 'state': 'Paused',
      };
    }
    final artwork = song.artworkUrl ?? '';
    final videoId = song.videoId ?? '';
    final artist = _text(song.artist);
    final album = _text(song.album);
    final start = nowMs - positionMs;
    return {
      'type': 2,
      // The member list reads "Listening to <artist>".
      'status_display_type': artist == null ? 0 : 1,
      'details': title,
      if (artist != null) 'state': artist,
      if (playing && durationMs > 0 && positionMs <= durationMs)
        'timestamps': {'start': start, 'end': start + durationMs},
      'assets': {
        'large_image': artwork.startsWith('https://') ? artwork : 'aria',
        if (album != null) 'large_text': album,
        if (!playing) ...{'small_image': 'paused', 'small_text': 'Paused'},
      },
      if (videoId.isNotEmpty)
        'buttons': [
          {
            'label': 'Open in YouTube Music',
            'url': 'https://music.youtube.com/watch?v=$videoId'
          }
        ],
    };
  }
}

/// Feeds [DiscordPresence] from the session: on song changes, play and
/// pause, seeks and the settings, never on position ticks.
class DiscordSync {
  DiscordSync(this._s, this.presence);
  final MusicSession _s;
  final DiscordPresence presence;
  final _subscriptions = <StreamSubscription<Object?>>[];
  Object? _lastKey;
  int _lastPosition = 0;
  DateTime _lastAt = DateTime.now();

  /// How long a paused song stays on the profile.
  static const pausedFor = Duration(minutes: 5);

  void start() {
    _subscriptions.addAll([
      _s.playback.stream.listen(_onPlayback),
      _s.preferences.stream.listen((_) => _sync()),
      _s.library.stream.listen((_) => _sync()),
    ]);
    _sync(force: true);
  }

  void _onPlayback(PlaybackState state) {
    final position = state.positionMilliseconds;
    final now = DateTime.now();
    // A seek is a position that is not where playback would have reached.
    final expected = _lastPosition +
        (state.playing ? now.difference(_lastAt).inMilliseconds : 0);
    final jumped = (position - expected).abs() > 2500;
    _lastPosition = position;
    _lastAt = now;
    _sync(jumped: jumped);
  }

  void _sync({bool force = false, bool jumped = false}) {
    final prefs = _s.preferences.state;
    final state = _s.playback.state;
    final song = state.current;
    final library = _s.library.state;
    final hidden = library.hiddenTracks.containsKey(song.id) ||
        library.hiddenArtists.containsKey(homeArtistKey(song));
    final key = (
      prefs.discordPresence,
      prefs.discordHideTitles,
      _s.hasCurrent,
      song.id,
      state.playing,
      hidden,
    );
    if (key == _lastKey && !force && !jumped) return;
    _lastKey = key;
    presence.enable(prefs.discordPresence);
    if (!prefs.discordPresence) return;
    if (!_s.hasCurrent || hidden) {
      presence.show(null);
      return;
    }
    presence.show(
        DiscordPresence.activityFor(song,
            playing: state.playing,
            positionMs: state.positionMilliseconds,
            durationMs: max(state.duration, song.duration) * 1000,
            nowMs: DateTime.now().millisecondsSinceEpoch,
            hideTitles: prefs.discordHideTitles),
        expireAfter: state.playing ? null : pausedFor);
  }

  Future<void> close() async {
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _subscriptions.clear();
    await presence.close();
  }
}
