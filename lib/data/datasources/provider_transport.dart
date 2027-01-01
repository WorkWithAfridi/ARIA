part of '../../app/app.dart';

/// How provider calls reach the shared Kotlin core. The three methods mirror
/// `MethodChannel`, so [CatalogPlatform] reads the same on every platform.
abstract interface class ProviderTransport {
  Future<T?> invokeMethod<T>(String method, [Object? arguments]);
  Future<List<T>?> invokeListMethod<T>(String method, [Object? arguments]);
  Future<Map<K, V>?> invokeMapMethod<K, V>(String method, [Object? arguments]);
}

/// Android: the `aria/catalog` method channel.
class MethodChannelTransport implements ProviderTransport {
  MethodChannelTransport(String name) : _channel = MethodChannel(name);
  final MethodChannel _channel;

  @override
  Future<T?> invokeMethod<T>(String method, [Object? arguments]) =>
      _channel.invokeMethod<T>(method, arguments);
  @override
  Future<List<T>?> invokeListMethod<T>(String method, [Object? arguments]) =>
      _channel.invokeListMethod<T>(method, arguments);
  @override
  Future<Map<K, V>?> invokeMapMethod<K, V>(String method,
          [Object? arguments]) =>
      _channel.invokeMapMethod<K, V>(method, arguments);
}

/// Web: the same core compiled to JavaScript, called in the page with JSON
/// text in both directions (docs/WEB.md). [_run] is `callWebCore`; tests pass
/// a fake.
class WebCoreTransport implements ProviderTransport {
  WebCoreTransport(this._run, {this.timeout = const Duration(seconds: 30)});
  final Future<String> Function(String method, String argumentsJson) _run;
  final Duration timeout;

  Future<Object?> _call(String method, Object? arguments) async {
    final answer = jsonDecode(
        await _run(method, jsonEncode(arguments)).timeout(timeout)) as Map;
    if (answer['error'] case final Map error) {
      throw PlatformException(
          code: '${error['code']}', message: error['message'] as String?);
    }
    return answer['result'];
  }

  @override
  Future<T?> invokeMethod<T>(String method, [Object? arguments]) async =>
      await _call(method, arguments) as T?;

  @override
  Future<List<T>?> invokeListMethod<T>(String method,
      [Object? arguments]) async {
    final result = await _call(method, arguments);
    return result == null ? null : List<T>.from(result as List);
  }

  @override
  Future<Map<K, V>?> invokeMapMethod<K, V>(String method,
      [Object? arguments]) async {
    final result = await _call(method, arguments);
    return result == null ? null : Map<K, V>.from(result as Map);
  }
}

/// A running sidecar, as far as [CoreProcessTransport] needs to know. The real
/// one wraps a `dart:io` process; tests use a fake.
abstract interface class CoreProcessHandle {
  /// Lines the process wrote to stdout.
  Stream<String> get lines;
  void send(String line);
  Future<int> get exitCode;
  void kill();
}

typedef CoreProcessStarter = Future<CoreProcessHandle> Function();

/// Windows: the shared core running as `aria-core`, spoken to with one
/// JSON object per line (see `native/desktop/.../Main.kt`).
///
/// - Starts on the first call and restarts after it exits, no sooner than
///   [restartDelay] after the previous start.
/// - A call that outlives [timeout] fails, as does every call in flight when
///   the process dies, so callers fall back exactly as they do on Android.
class CoreProcessTransport implements ProviderTransport {
  CoreProcessTransport(this._start,
      {this.timeout = const Duration(seconds: 30),
      this.startTimeout = const Duration(seconds: 20),
      this.restartDelay = const Duration(milliseconds: 500)});

  final CoreProcessStarter _start;

  /// The core asks the app to drive the hidden WebView2 (`op` is `load`,
  /// `eval` or `close`). Set before the first call.
  void Function(Map<String, Object?> request)? onHost;
  final Duration timeout, startTimeout, restartDelay;
  static const protocolVersion = 1;

  CoreProcessHandle? _process;
  Future<CoreProcessHandle>? _starting;
  DateTime? _startedAt;
  StreamSubscription<String>? _lines;
  final _pending = <int, Completer<Object?>>{};
  Completer<void>? _ready;
  int _nextId = 0;
  bool _closed = false;

  Future<CoreProcessHandle> _ensure() {
    final running = _process;
    if (running != null) return Future.value(running);
    return _starting ??= _launch().whenComplete(() => _starting = null);
  }

  Future<CoreProcessHandle> _launch() async {
    final last = _startedAt;
    if (last != null) {
      final wait = restartDelay - DateTime.now().difference(last);
      if (!wait.isNegative) await Future<void>.delayed(wait);
    }
    if (_closed) throw StateError('Provider closed');
    _startedAt = DateTime.now();
    final ready = _ready = Completer<void>();
    final process = await _start();
    _process = process;
    _lines = process.lines.listen(_onLine, onError: (_) {});
    unawaited(process.exitCode.then((_) => _onExit(process), onError: (_) {
      _onExit(process);
    }));
    await ready.future.timeout(startTimeout, onTimeout: () {
      process.kill();
      throw TimeoutException('The provider did not start');
    });
    return process;
  }

  void _onLine(String line) {
    final Object? message;
    try {
      message = jsonDecode(line);
    } catch (_) {
      return;
    }
    if (message is! Map) return;
    if (message['event'] == 'ready') {
      if (message['protocol'] != protocolVersion) {
        _process?.kill();
        return;
      }
      final ready = _ready;
      if (ready != null && !ready.isCompleted) ready.complete();
      return;
    }
    if (message['event'] == 'host') {
      onHost?.call(Map<String, Object?>.from(message));
      return;
    }
    final id = message['id'];
    final waiting = id is int ? _pending.remove(id) : null;
    if (waiting == null || waiting.isCompleted) return;
    final error = message['error'];
    if (error is Map) {
      waiting.completeError(PlatformException(
          code: '${error['code']}', message: '${error['message']}'));
    } else {
      waiting.complete(message['result']);
    }
  }

  void _onExit(CoreProcessHandle process) {
    if (!identical(_process, process)) return;
    _process = null;
    unawaited(_lines?.cancel());
    _lines = null;
    final ready = _ready;
    if (ready != null && !ready.isCompleted) {
      ready.completeError(StateError('The provider exited'));
    }
    final failed = _pending.values.toList();
    _pending.clear();
    for (final call in failed) {
      if (!call.isCompleted)
        call.completeError(StateError('The provider exited'));
    }
  }

  Future<Object?> _call(String method, Object? arguments) async {
    if (_closed) throw StateError('Provider closed');
    final process = await _ensure();
    final id = ++_nextId;
    final completer = _pending[id] = Completer<Object?>();
    process.send(jsonEncode({'id': id, 'method': method, 'args': arguments}));
    return completer.future.timeout(timeout, onTimeout: () {
      _pending.remove(id);
      throw TimeoutException('$method timed out');
    });
  }

  @override
  Future<T?> invokeMethod<T>(String method, [Object? arguments]) async =>
      await _call(method, arguments) as T?;

  @override
  Future<List<T>?> invokeListMethod<T>(String method,
      [Object? arguments]) async {
    final result = await _call(method, arguments);
    return result == null ? null : List<T>.from(result as List);
  }

  @override
  Future<Map<K, V>?> invokeMapMethod<K, V>(String method,
      [Object? arguments]) async {
    final result = await _call(method, arguments);
    return result == null ? null : Map<K, V>.from(result as Map);
  }

  /// Tells the core what the hidden browser did. Dropped when the core is not
  /// running: a browser event is meaningless to a process that did not ask.
  Future<void> sendHostEvent(Map<String, Object?> event) async {
    if (_process == null) return;
    await _call('host.event', event);
  }

  Future<void> close() async {
    _closed = true;
    _process?.kill();
  }
}

/// Starts the real sidecar. [executable] is the launcher script or binary.
Future<CoreProcessHandle> startCoreProcess(
    String executable, List<String> arguments) async {
  final process = await io.Process.start(executable, arguments,
      runInShell: executable.toLowerCase().endsWith('.bat'));
  // The sidecar logs to stderr; drain it so a full pipe never stalls it.
  unawaited(process.stderr.drain<void>());
  return _IoCoreProcess(process);
}

class _IoCoreProcess implements CoreProcessHandle {
  _IoCoreProcess(this._process);
  final io.Process _process;

  @override
  Stream<String> get lines =>
      _process.stdout.transform(utf8.decoder).transform(const LineSplitter());
  @override
  void send(String line) => _process.stdin.writeln(line);
  @override
  Future<int> get exitCode => _process.exitCode;
  @override
  void kill() => _process.kill();
}

/// Where the sidecar lives and where it keeps its cache, or null when it is
/// not installed. In order:
///
/// 1. `ARIA_CORE` (a launcher script).
/// 2. The bundled runtime and jars: `core/runtime` + `core/lib` beside the
///    exe (Windows) or in `Contents/Resources` (macOS app bundle).
/// 3. `core/bin/aria-core.bat` beside the exe (older Windows layout).
/// 4. Development: a JDK plus the Gradle `installDist` jars, found by walking
///    up from the executable to the repository (macOS and Linux).
/// 5. The Gradle launcher relative to the working directory (Windows).
///
/// Which one applies is decided by which files exist, never by asking which
/// OS this is, so each platform's order is unchanged by the others.
({String executable, List<String> arguments})? locateCoreCommand({
  Map<String, String>? environment,
  String? executable,
  bool Function(String path)? fileExists,
  bool Function(String path)? directoryExists,
}) {
  final env = environment ?? io.Platform.environment;
  final sep = io.Platform.pathSeparator;
  final isFile = fileExists ?? (path) => io.File(path).existsSync();
  final isDirectory =
      directoryExists ?? (path) => io.Directory(path).existsSync();
  final appDir =
      io.File(executable ?? io.Platform.resolvedExecutable).parent.path;
  final dataArgument =
      '--data-dir=${DesktopPaths.appData(env, isDirectory)}${sep}core';

  List<String> jvm(String lib) => [
        '-Xmx256m',
        '-XX:+UseSerialGC',
        '-XX:TieredStopAtLevel=1',
        // No Dock icon or AWT on macOS; the sidecar never draws anything.
        '-Djava.awt.headless=true',
        '-cp',
        '$lib$sep*',
        'com.workwithafridi.aria.desktop.MainKt',
        dataArgument,
      ];

  final override = env['ARIA_CORE'];
  if (override == null || override.isEmpty) {
    // Packaged. javaw.exe never opens a console window on Windows.
    for (final core in [
      '$appDir${sep}core',
      '$appDir$sep..${sep}Resources${sep}core',
    ]) {
      final lib = '$core${sep}lib';
      if (!isDirectory(lib)) continue;
      for (final name in ['javaw.exe', 'java']) {
        final java = '$core${sep}runtime${sep}bin$sep$name';
        if (isFile(java)) return (executable: java, arguments: jvm(lib));
      }
    }
  }
  final candidates = [
    override,
    '$appDir${sep}core${sep}bin${sep}aria-core.bat',
  ];
  for (final path in candidates) {
    if (path != null && path.isNotEmpty && isFile(path)) {
      return (
        // cmd.exe reads `/` in a relative path as a switch; hand it a full path.
        executable: io.File(path).absolute.path,
        arguments: [dataArgument],
      );
    }
  }
  // Development on macOS/Linux: the debug app sits under the repository's
  // build folder, so the Gradle output is a few levels up.
  final java = [
    if (env['JAVA_HOME'] case final home? when home.isNotEmpty)
      '$home${sep}bin${sep}java',
    '/usr/bin/java',
  ].where(isFile).firstOrNull;
  if (java != null) {
    var dir = io.Directory(appDir);
    for (var i = 0; i < 10; i++) {
      final lib = [
        dir.path,
        'native',
        'desktop',
        'build',
        'install',
        'aria-core',
        'lib'
      ].join(sep);
      if (isDirectory(lib)) return (executable: java, arguments: jvm(lib));
      final parent = dir.parent;
      if (parent.path == dir.path) break;
      dir = parent;
    }
  }
  const relative =
      'native/desktop/build/install/aria-core/bin/aria-core.bat';
  if (isFile(relative)) {
    return (
      executable: io.File(relative).absolute.path,
      arguments: [dataArgument],
    );
  }
  return null;
}

/// Points [CatalogPlatform] at the sidecar when this platform uses one.
/// Returns the transport (null when this platform has no sidecar) for checks.
CoreProcessTransport? installProviderSidecar() {
  if (!Features.current.has(Feature.providerSidecar)) return null;
  final command = locateCoreCommand();
  final transport = CoreProcessTransport(() async {
    if (command == null) {
      throw StateError('The provider is not installed');
    }
    return startCoreProcess(command.executable, command.arguments);
  });
  // PoTokens: BotGuard runs in a hidden WebView2 owned by the Windows runner,
  // driven by the core through this relay.
  final platform = DesktopPlatform.instance;
  transport.onHost = (request) {
    switch (request['op']) {
      case 'load':
        unawaited(platform.webview('load', {'html': request['html']}));
      case 'eval':
        unawaited(platform.webview('eval', {'script': request['script']}));
      case 'close':
        unawaited(platform.webview('close'));
    }
  };
  platform.webviewEvents.listen((event) =>
      unawaited(transport.sendHostEvent(event).catchError((Object _) {})));
  CatalogPlatform.useTransport(transport);
  return transport;
}
