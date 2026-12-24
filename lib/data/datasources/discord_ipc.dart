part of '../../app/app.dart';

/// A byte pipe to the Discord desktop app's local IPC endpoint
/// (docs/DISCORD_PRESENCE.md). Reads return exactly [count] bytes or throw.
abstract class DiscordPipe {
  Future<void> write(List<int> bytes);
  Future<Uint8List> read(int count);
  Future<void> close();
}

/// Opens the first Discord endpoint that answers, or returns null when
/// Discord is not running.
typedef DiscordConnector = Future<DiscordPipe?> Function();

/// The Discord desktop endpoints on this machine: the named pipes
/// `discord-ipc-0` to `-9` on Windows, otherwise the Unix sockets of the same
/// names in the runtime and temp folders, including Flatpak and Snap installs.
List<String> discordEndpoints(
    {required bool namedPipes, Map<String, String>? environment}) {
  if (namedPipes) {
    // Dart reads `\\.\pipe\…` as a network share; the `\\?\` spelling opens
    // the pipe (checked against Discord on Windows 11).
    return [for (var i = 0; i < 10; i++) r'\\?\pipe\discord-ipc-' '$i'];
  }
  final env = environment ?? io.Platform.environment;
  final roots = <String>{
    for (final name in ['XDG_RUNTIME_DIR', 'TMPDIR', 'TMP', 'TEMP'])
      if (env[name] case final String dir when dir.isNotEmpty)
        dir.endsWith('/') ? dir.substring(0, dir.length - 1) : dir,
    '/tmp',
  };
  final folders = [
    for (final root in roots) ...[
      root,
      '$root/app/com.discordapp.Discord',
      '$root/snap.discord',
    ]
  ];
  return [
    for (var i = 0; i < 10; i++)
      for (final folder in folders) '$folder/discord-ipc-$i'
  ];
}

/// Connects to Discord on this machine. Windows has named pipes (its path
/// separator is the backslash); macOS and Linux have Unix sockets.
Future<DiscordPipe?> connectDiscord() async {
  final namedPipes = io.Platform.pathSeparator == r'\';
  for (final path in discordEndpoints(namedPipes: namedPipes)) {
    try {
      if (namedPipes) {
        final file = await io.File(path).open(mode: io.FileMode.append);
        return _FileDiscordPipe(file);
      }
      if (io.FileSystemEntity.typeSync(path) ==
          io.FileSystemEntityType.notFound) {
        continue;
      }
      final socket = await io.Socket.connect(
              io.InternetAddress(path, type: io.InternetAddressType.unix), 0)
          .timeout(const Duration(seconds: 2));
      return _SocketDiscordPipe(socket);
    } catch (_) {
      // Not there or not answering: try the next endpoint.
    }
  }
  return null;
}

/// A Windows named pipe opened as a file. A file handle allows one pending
/// operation at a time, which suits Discord's request and reply exchange.
class _FileDiscordPipe implements DiscordPipe {
  _FileDiscordPipe(this._file);
  final io.RandomAccessFile _file;

  @override
  Future<void> write(List<int> bytes) async {
    await _file.writeFrom(bytes);
    await _file.flush();
  }

  @override
  Future<Uint8List> read(int count) async {
    final out = <int>[];
    while (out.length < count) {
      final chunk = await _file.read(count - out.length);
      if (chunk.isEmpty) throw const io.SocketException('Discord closed');
      out.addAll(chunk);
    }
    return Uint8List.fromList(out);
  }

  @override
  Future<void> close() => _file.close();
}

class _SocketDiscordPipe implements DiscordPipe {
  _SocketDiscordPipe(this._socket) {
    _subscription = _socket.listen(
        (data) {
          _pending = Uint8List.fromList([..._pending, ...data]);
          _serve();
        },
        onError: (Object error) => _fail(error),
        onDone: () {
          _fail(const io.SocketException('Discord closed'));
        },
        cancelOnError: true);
  }
  final io.Socket _socket;
  late final StreamSubscription<Uint8List> _subscription;
  Uint8List _pending = Uint8List(0);
  ({int count, Completer<Uint8List> done})? _waiting;
  Object? _error;

  void _serve() {
    final waiting = _waiting;
    if (waiting == null) return;
    if (_pending.length < waiting.count) return;
    _waiting = null;
    final bytes = Uint8List.sublistView(_pending, 0, waiting.count);
    _pending = Uint8List.sublistView(_pending, waiting.count);
    waiting.done.complete(Uint8List.fromList(bytes));
  }

  void _fail(Object error) {
    _error ??= error;
    final waiting = _waiting;
    _waiting = null;
    if (waiting != null && !waiting.done.isCompleted) {
      waiting.done.completeError(error);
    }
  }

  @override
  Future<void> write(List<int> bytes) async {
    if (_error case final Object error) throw error;
    _socket.add(bytes);
    await _socket.flush();
  }

  @override
  Future<Uint8List> read(int count) {
    final done = Completer<Uint8List>();
    _waiting = (count: count, done: done);
    _serve();
    if (_waiting != null && _error != null) _fail(_error!);
    return done.future;
  }

  @override
  Future<void> close() async {
    await _subscription.cancel();
    _socket.destroy();
  }
}

/// Discord's local RPC: frames of `opcode u32 LE, length u32 LE, JSON`.
class DiscordIpc {
  DiscordIpc(this._pipe, {Duration timeout = const Duration(seconds: 10)})
      : _timeout = timeout;
  final DiscordPipe _pipe;
  final Duration _timeout;
  int _nonce = 0;
  Future<void> _last = Future.value();

  /// Runs exchanges one at a time, so a reply always meets its request.
  Future<T> _serial<T>(Future<T> Function() exchange) {
    final result = _last.then((_) => exchange());
    _last = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  static const handshakeOp = 0, frameOp = 1, closeOp = 2;
  static const pingOp = 3, pongOp = 4;

  static Uint8List encode(int op, Object? payload) {
    final body = utf8.encode(jsonEncode(payload));
    final header = ByteData(8)
      ..setUint32(0, op, Endian.little)
      ..setUint32(4, body.length, Endian.little);
    return Uint8List.fromList([...header.buffer.asUint8List(), ...body]);
  }

  Future<void> _send(int op, Object? payload) =>
      _pipe.write(encode(op, payload));

  /// The next reply, answering pings on the way. A close frame throws.
  Future<Map<String, dynamic>> _receive() async {
    while (true) {
      final header = ByteData.sublistView(await _pipe.read(8));
      final op = header.getUint32(0, Endian.little);
      final length = header.getUint32(4, Endian.little);
      if (length > 1 << 20) throw const FormatException('Discord frame');
      final body = length == 0 ? '{}' : utf8.decode(await _pipe.read(length));
      final json = jsonDecode(body);
      final map = json is Map<String, dynamic> ? json : <String, dynamic>{};
      switch (op) {
        case pingOp:
          await _send(pongOp, json);
        case closeOp:
          throw StateError('Discord closed the connection: ${map['message']}');
        default:
          return map;
      }
    }
  }

  /// Says hello as [clientId]; Discord replies `READY`.
  Future<void> handshake(String clientId) => _serial(() async {
        await _send(handshakeOp, {'v': 1, 'client_id': clientId});
        final reply = await _receive().timeout(_timeout);
        if (reply['evt'] != 'READY') {
          throw StateError('Discord refused the handshake: ${reply['data']}');
        }
      });

  /// Shows [activity] on the profile, or clears it when null. Returns
  /// Discord's error message when it rejected the activity.
  Future<String?> setActivity(Map<String, Object?>? activity,
          {required int pid}) =>
      _serial(() async {
        await _send(frameOp, {
          'cmd': 'SET_ACTIVITY',
          'nonce': 'stillwave-${++_nonce}',
          'args': {'pid': pid, 'activity': activity},
        });
        final reply = await _receive().timeout(_timeout);
        if (reply['evt'] == 'ERROR') {
          final data = reply['data'];
          return data is Map ? '${data['message']}' : 'Discord error';
        }
        return null;
      });

  Future<void> close() => _pipe.close();
}
