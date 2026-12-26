part of '../../app/app.dart';

/// Why an update step stopped. [code] is machine readable, [message] is for
/// the listener.
class UpdateException implements Exception {
  const UpdateException(this.code, this.message);
  final String code, message;
  @override
  String toString() => 'UpdateException($code): $message';
}

/// What the running build is and whether it can replace itself.
@immutable
class AppInfo {
  const AppInfo(
      {required this.version,
      this.versionCode,
      this.unsupportedReason,
      this.portable = false});
  final AppVersion version;

  /// Android: the installed `versionCode` (it carries the ABI, see
  /// [pickAndroidAsset]).
  final int? versionCode;

  /// Set when this build must not update itself, with the sentence to show.
  final String? unsupportedReason;

  /// Windows: a copy that was not set up by the installer.
  final bool portable;

  bool get canSelfUpdate => unsupportedReason == null;
}

/// Downloads and installs a release on one platform.
abstract class UpdateInstaller {
  /// Whether the manifest must carry a valid signature before this installer
  /// runs anything it downloaded. Android's package manager already checks
  /// the APK's signing certificate; a Windows setup has no such check.
  bool get requiresSignedManifest;

  /// Failures after the system took over (the user declined, the package
  /// manager refused).
  Stream<UpdateException> get failures;

  Future<AppInfo> info();
  UpdateAsset? assetFor(ReleaseInfo release, AppInfo info);

  /// Downloads [asset] and returns the verified file's path.
  Future<String> download(UpdateAsset asset,
      {required bool wifiOnly, required void Function(int, int) onProgress});
  void cancelDownload();

  /// Android: whether the "install unknown apps" switch is on for this app.
  Future<bool> canInstall();
  Future<void> openInstallSettings();

  /// Hands [path] to the system. Completes once the system's install window
  /// is up (Android) or the installer has started (Windows).
  Future<void> install(String path);

  /// Opens the release page in the browser, for builds that cannot install
  /// the update themselves.
  Future<void> openReleasePage(String url);

  /// Deletes files left from earlier updates.
  Future<void> cleanup();
}

/// SHA-256 of a file, as lowercase hex.
Future<String> fileSha256(io.File file) async =>
    (await crypto.sha256.bind(file.openRead()).first).toString();

/// Android: `aria/updates` (`AriaUpdater.kt`). The download, the
/// checksum, the signing check and the PackageInstaller session all run in
/// Kotlin; Dart only follows progress.
class AndroidUpdateInstaller implements UpdateInstaller {
  AndroidUpdateInstaller([MethodChannel? channel])
      : _channel = channel ?? const MethodChannel('aria/updates') {
    _channel.setMethodCallHandler(_onCall);
  }
  final MethodChannel _channel;
  final _failures = StreamController<UpdateException>.broadcast();
  void Function(int, int)? _progress;

  @override
  bool get requiresSignedManifest => false;

  @override
  Stream<UpdateException> get failures => _failures.stream;

  Future<Object?> _onCall(MethodCall call) async {
    final args = call.arguments is Map ? call.arguments as Map : const {};
    switch (call.method) {
      case 'progress':
        _progress?.call((args['received'] as num?)?.toInt() ?? 0,
            (args['total'] as num?)?.toInt() ?? 0);
      case 'installFailed':
        _failures.add(UpdateException('${args['code'] ?? 'failed'}',
            '${args['message'] ?? 'Android could not install the update.'}'));
    }
    return null;
  }

  @override
  Future<AppInfo> info() async {
    try {
      final data = await _channel.invokeMapMethod<String, Object?>('info');
      final version = AppVersion.tryParse(data?['versionName'] as String?);
      if (data == null || version == null) {
        return AppInfo(
            version: const AppVersion(0, 0, 0),
            unsupportedReason: 'This build does not report its version.');
      }
      return AppInfo(
          version: version,
          versionCode: (data['versionCode'] as num?)?.toInt(),
          unsupportedReason: data['releaseSigned'] == true
              ? null
              : 'This build is not signed with the ARIA release key, so '
                  'it cannot take the official update.');
    } on MissingPluginException {
      return const AppInfo(
          version: AppVersion(0, 0, 0),
          unsupportedReason: 'Updates are not available here.');
    }
  }

  @override
  UpdateAsset? assetFor(ReleaseInfo release, AppInfo info) =>
      pickAndroidAsset(release, info.versionCode ?? 0,
          tv: Features.tvBuild);

  @override
  Future<String> download(UpdateAsset asset,
      {required bool wifiOnly,
      required void Function(int, int) onProgress}) async {
    _progress = onProgress;
    try {
      final path = await _channel.invokeMethod<String>('download', {
        'url': asset.url,
        'sha256': asset.sha256,
        'size': asset.size,
        'name': asset.fileName,
        'wifiOnly': wifiOnly,
      });
      if (path == null) {
        throw const UpdateException('failed', 'The download did not finish.');
      }
      return path;
    } on PlatformException catch (e) {
      throw UpdateException(e.code, e.message ?? 'The download failed.');
    } finally {
      _progress = null;
    }
  }

  @override
  void cancelDownload() => unawaited(
      _channel.invokeMethod<void>('cancel').catchError((Object _) {}));

  @override
  Future<bool> canInstall() async =>
      await _channel.invokeMethod<bool>('canInstall') ?? false;

  @override
  Future<void> openInstallSettings() =>
      _channel.invokeMethod<void>('openInstallSettings');

  @override
  Future<void> install(String path) async {
    try {
      await _channel.invokeMethod<void>('install', {'path': path});
    } on PlatformException catch (e) {
      throw UpdateException(e.code, e.message ?? 'Android refused the update.');
    }
  }

  @override
  Future<void> openReleasePage(String url) async {
    try {
      await _channel.invokeMethod<void>('openUrl', {'url': url});
    } catch (_) {}
  }

  @override
  Future<void> cleanup() async {
    try {
      await _channel.invokeMethod<void>('cleanup');
    } catch (_) {}
  }
}

/// Windows: downloads the setup with Dart I/O and runs it silently, so the
/// listener sees only Inno Setup's progress window. [beforeExit] stops
/// playback and saves state; the window is then closed for real (not hidden
/// to the tray) so the installer can replace the files.
class WindowsUpdateInstaller implements UpdateInstaller {
  WindowsUpdateInstaller(
      {http.Client? client,
      io.Directory? directory,
      Future<void> Function()? beforeExit,
      Future<io.Process> Function(String, List<String>)? start,
      Future<void> Function()? quit,
      io.File? executable,
      Future<PackageInfo> Function()? packageInfo})
      : _client = client ?? http.Client(),
        _directory = directory,
        _beforeExit = beforeExit,
        _start = start ??
            ((path, args) => io.Process.start(path, args,
                mode: io.ProcessStartMode.detached)),
        _quit = quit ?? DesktopPlatform.instance.quit,
        _executable = executable ?? io.File(io.Platform.resolvedExecutable),
        _packageInfo = packageInfo ?? PackageInfo.fromPlatform;
  final http.Client _client;
  final io.Directory? _directory;
  final Future<void> Function()? _beforeExit;
  final Future<io.Process> Function(String, List<String>) _start;
  final Future<void> Function() _quit;
  final io.File _executable;
  final Future<PackageInfo> Function() _packageInfo;
  bool _cancelled = false;

  @override
  bool get requiresSignedManifest => true;

  @override
  Stream<UpdateException> get failures => const Stream.empty();

  io.Directory get _updates {
    final dir = _directory;
    if (dir != null) return dir;
    final base = io.Platform.environment['LOCALAPPDATA'] ??
        io.Platform.environment['TEMP'] ??
        io.Directory.systemTemp.path;
    return io.Directory('$base${io.Platform.pathSeparator}ARIA'
        '${io.Platform.pathSeparator}updates');
  }

  /// A portable copy cannot replace itself, so its ZIP goes where the
  /// listener will look for it.
  io.Directory get _downloads {
    final home = io.Platform.environment['USERPROFILE'];
    return home == null
        ? _updates
        : io.Directory('$home${io.Platform.pathSeparator}Downloads');
  }

  @override
  Future<AppInfo> info() async {
    final package = await _packageInfo();
    final version = AppVersion.tryParse(package.version);
    final installed = io.File(
            '${_executable.parent.path}${io.Platform.pathSeparator}unins000.exe')
        .existsSync();
    return AppInfo(
        version: version ?? const AppVersion(0, 0, 0),
        portable: !installed,
        unsupportedReason:
            version == null ? 'This build does not report its version.' : null);
  }

  @override
  UpdateAsset? assetFor(ReleaseInfo release, AppInfo info) =>
      info.portable ? release.windowsPortable : release.windowsInstaller;

  @override
  void cancelDownload() => _cancelled = true;

  @override
  Future<String> download(UpdateAsset asset,
      {required bool wifiOnly,
      required void Function(int, int) onProgress}) async {
    _cancelled = false;
    final dir = (asset.fileName.endsWith('.zip') ? _downloads : _updates)
      ..createSync(recursive: true);
    final sep = io.Platform.pathSeparator;
    final target = io.File('${dir.path}$sep${asset.fileName}');
    final part = io.File('${target.path}.part');
    if (target.existsSync()) {
      if (await fileSha256(target) == asset.sha256) return target.path;
      target.deleteSync();
    }
    var have = part.existsSync() ? part.lengthSync() : 0;
    if (asset.size > 0 && have > asset.size) {
      part.deleteSync();
      have = 0;
    }
    final request = http.Request('GET', Uri.parse(asset.url));
    if (have > 0) request.headers['Range'] = 'bytes=$have-';
    final response =
        await _client.send(request).timeout(const Duration(seconds: 30));
    if (response.statusCode != 200 && response.statusCode != 206) {
      throw UpdateException(
          'http', 'The download server answered ${response.statusCode}.');
    }
    // A server that ignores Range sends the whole file again.
    final append = response.statusCode == 206 && have > 0;
    if (!append) have = 0;
    final sink =
        part.openWrite(mode: append ? io.FileMode.append : io.FileMode.write);
    var received = have;
    final total =
        asset.size > 0 ? asset.size : have + (response.contentLength ?? 0);
    try {
      await for (final chunk in response.stream) {
        if (_cancelled) {
          throw const UpdateException('cancelled', 'Download cancelled.');
        }
        sink.add(chunk);
        received += chunk.length;
        onProgress(received, total);
      }
    } finally {
      await sink.close();
    }
    final wrongSize = asset.size > 0 && part.lengthSync() != asset.size;
    if (wrongSize || await fileSha256(part) != asset.sha256) {
      part.deleteSync();
      throw const UpdateException(
          'checksum', 'The download is damaged. Try again.');
    }
    part.renameSync(target.path);
    return target.path;
  }

  @override
  Future<bool> canInstall() async => true;

  @override
  Future<void> openInstallSettings() async {}

  @override
  Future<void> install(String path) async {
    if (path.endsWith('.zip')) {
      // Show the ZIP in Explorer; the running copy stays as it is.
      await _start('explorer.exe', ['/select,$path']);
      return;
    }
    await _beforeExit?.call();
    try {
      await _start(path, const [
        '/SILENT',
        '/SP-',
        '/SUPPRESSMSGBOXES',
        '/NORESTART',
        '/CLOSEAPPLICATIONS',
        '/RELAUNCH=1',
      ]);
    } on io.ProcessException catch (e) {
      throw UpdateException(
          'start', 'Could not start the installer: ${e.message}');
    }
    await _quit();
  }

  @override
  Future<void> openReleasePage(String url) async {
    try {
      await _start('explorer.exe', [url]);
    } catch (_) {}
  }

  @override
  Future<void> cleanup() async {
    try {
      final dir = _updates;
      if (!dir.existsSync()) return;
      for (final entity in dir.listSync()) {
        if (entity is io.File) entity.deleteSync();
      }
    } catch (_) {}
  }
}
