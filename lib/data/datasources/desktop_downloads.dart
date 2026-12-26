part of '../../app/app.dart';

/// How the downloads view model talks to the platform that saves files.
/// Same method names on every platform: `download`, `cancel`, `size`,
/// `exists`, `delete`, `share`; progress arrives through [onProgress].
abstract interface class DownloadsChannel {
  Future<T?> invokeMethod<T>(String method, [Object? arguments]);

  /// Receives `{id, progress, stage}` maps while a download runs.
  void onProgress(void Function(Map<String, Object?> event) handler);
}

/// Android: the `aria/downloads` channel (`AriaDownloads.kt`).
class MethodChannelDownloads implements DownloadsChannel {
  const MethodChannelDownloads(
      [this._channel = const MethodChannel('aria/downloads')]);
  final MethodChannel _channel;

  @override
  Future<T?> invokeMethod<T>(String method, [Object? arguments]) =>
      _channel.invokeMethod<T>(method, arguments);

  @override
  void onProgress(void Function(Map<String, Object?> event) handler) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'progress') {
        handler(Map<String, Object?>.from(call.arguments as Map));
      }
      return null;
    });
  }
}

/// Where a bundled ffmpeg is, if one is: `ffmpeg.exe` beside the Windows
/// app, `Contents/Resources/ffmpeg/ffmpeg` in the macOS bundle (docs/MACOS.md
/// section 2), or a Homebrew install on a Mac.
String? locateFfmpeg() {
  final sep = io.Platform.pathSeparator;
  final appDir = io.File(io.Platform.resolvedExecutable).parent.path;
  final candidates = [
    io.Platform.environment['ARIA_FFMPEG'],
    '$appDir${sep}ffmpeg${sep}ffmpeg.exe',
    '$appDir${sep}ffmpeg.exe',
    'native/desktop/third_party/ffmpeg/ffmpeg.exe',
    '$appDir$sep..${sep}Resources${sep}ffmpeg${sep}ffmpeg',
    'native/desktop/third_party/ffmpeg/ffmpeg',
    '/opt/homebrew/bin/ffmpeg',
    '/usr/local/bin/ffmpeg',
  ];
  for (final path in candidates) {
    if (path != null && path.isNotEmpty && io.File(path).existsSync()) {
      return io.File(path).absolute.path;
    }
  }
  return null;
}

/// Where [Feature.containerDownloads] saves: inside the app's container, in
/// Application Support so the Files app and the local library scan (which
/// read Documents) do not list the files twice.
io.Directory containerDownloadsFolder() => io.Directory([
      DesktopPaths.home(),
      'Library',
      'Application Support',
      'ARIA',
      'Downloads'
    ].join(io.Platform.pathSeparator));

/// iOS ([Feature.containerDownloads]): the host fetches through a background
/// `URLSession` (`DownloadController.swift` on `aria/downloads`), so the song
/// in flight finishes while ARIA is suspended. Naming the file and every
/// file question (exists, locate, size, delete, share) stay in the shared
/// Dart of [DesktopDownloads]. The original stream is kept as it came.
class IosDownloads implements DownloadsChannel {
  IosDownloads(
      {io.Directory? folder,
      MethodChannel channel = const MethodChannel('aria/downloads')})
      : _folder = folder ?? containerDownloadsFolder(),
        _channel = channel {
    _files = DesktopDownloads(musicDirectory: _folder, findFfmpeg: false);
  }

  final io.Directory _folder;
  final MethodChannel _channel;
  late final DesktopDownloads _files;

  /// Where the host saves [args]: the desktop name, the stream's own type.
  String destination(Map<String, Object?> args) {
    final name = DesktopDownloads._fileName(
        args['artist'] as String? ?? 'Unknown artist',
        args['title'] as String? ?? 'Unknown',
        args['id'] as String? ?? '');
    final extension = args['container'] == 'webm' ? 'webm' : 'm4a';
    return '${_folder.path}${io.Platform.pathSeparator}$name.$extension';
  }

  @override
  Future<T?> invokeMethod<T>(String method, [Object? arguments]) {
    final args = arguments is Map
        ? Map<String, Object?>.from(arguments)
        : <String, Object?>{};
    return switch (method) {
      'download' => _channel.invokeMethod<T>(
          'download', {...args, 'path': destination(args)}),
      'cancel' || 'recovered' => _channel.invokeMethod<T>(method, arguments),
      // Downloads stay in the container (docs/IOS.md, Downloads).
      'defaultFolder' || 'chooseFolder' => throw MissingPluginException(method),
      _ => _files.invokeMethod<T>(method, arguments),
    };
  }

  @override
  void onProgress(void Function(Map<String, Object?> event) handler) =>
      MethodChannelDownloads(_channel).onProgress(handler);
}

/// File extension for a saved download: MP3, or the original stream's codec
/// in its own container (`.opus` for WebM/Opus, `.m4a` for AAC).
String downloadExtension(String format, bool webm) =>
    format == 'original' ? (webm ? 'opus' : 'm4a') : 'mp3';

/// FFmpeg arguments for a download, shared in shape with Android's FFmpegKit
/// call. Original copies the audio packets into a tagged Ogg or MP4 file
/// without re-encoding; MP3 encodes with LAME at [bitrate].
List<String> downloadFfmpegArguments(
    {required String format,
    required bool webm,
    required String input,
    required String output,
    String bitrate = '192k',
    String title = '',
    String artist = '',
    String album = ''}) {
  final tags = [
    '-metadata',
    'title=$title',
    '-metadata',
    'artist=$artist',
    '-metadata',
    'album=$album',
  ];
  final codec = format == 'original'
      ? [
          '-c:a',
          'copy',
          ...tags,
          if (!webm) ...['-movflags', '+faststart'],
          '-f',
          webm ? 'opus' : 'ipod',
        ]
      : [
          '-c:a',
          'libmp3lame',
          '-b:a',
          bitrate,
          '-id3v2_version',
          '3',
          ...tags,
          '-f',
          'mp3',
        ];
  return ['-i', input, '-map', '0:a:0', '-vn', ...codec, output];
}

/// Desktop downloads in Dart: stream the audio into a temporary file, then
/// remux it (Original) or encode it to MP3 with a bundled `ffmpeg.exe` (the
/// same arguments as Android's FFmpegKit) and move it into `Music\ARIA`.
/// Without ffmpeg the original audio is saved as it came (`.m4a` or `.webm`).
class DesktopDownloads implements DownloadsChannel {
  DesktopDownloads(
      {io.Directory? musicDirectory,
      String? ffmpeg,
      bool findFfmpeg = true,
      Future<String?> Function()? pickFolder})
      : _music = musicDirectory,
        _pickFolder = pickFolder ?? _pickWithHost,
        _ffmpeg = ffmpeg ?? (findFfmpeg ? locateFfmpeg() : null);

  final io.Directory? _music;
  final Future<String?> Function() _pickFolder;

  static Future<String?> _pickWithHost() => const MethodChannel('aria/desktop')
      .invokeMethod<String>('pickFile', {'folder': true});
  final String? _ffmpeg;
  final _jobs = <String, _DownloadJob>{};
  void Function(Map<String, Object?>)? _progress;

  io.Directory get _folder {
    final configured = _music;
    if (configured != null) return configured;
    final profile = io.Platform.environment['USERPROFILE'] ??
        io.Platform.environment['HOME'] ??
        '.';
    return io.Directory(
        '$profile${io.Platform.pathSeparator}Music${io.Platform.pathSeparator}ARIA');
  }

  @override
  void onProgress(void Function(Map<String, Object?> event) handler) =>
      _progress = handler;

  void _report(String id, double progress, [String stage = 'downloading']) =>
      _progress?.call({'id': id, 'progress': progress, 'stage': stage});

  static String _path(Object? uri) {
    final text = uri as String? ?? '';
    return text.startsWith('file:') ? Uri.parse(text).toFilePath() : text;
  }

  @override
  Future<T?> invokeMethod<T>(String method, [Object? arguments]) async {
    final args = arguments is Map
        ? Map<String, Object?>.from(arguments)
        : const <String, Object?>{};
    final Object? result = switch (method) {
      'download' => await _download(args),
      'cancel' => _cancel(args['id'] as String? ?? ''),
      'exists' => await _exists(_path(args['uri'])),
      'locate' => await _locate(args['uri'] as String? ?? ''),
      'size' => await _size(_path(args['uri'])),
      'delete' => await _delete(_path(args['uri'])),
      'share' => await _reveal(_path(args['uri'])),
      'defaultFolder' => _folder.path,
      'chooseFolder' => await _pickFolder(),
      _ => throw MissingPluginException(method),
    };
    return result as T?;
  }

  Object? _cancel(String id) {
    final job = _jobs[id];
    job?.cancelled = true;
    job?.client?.close(force: true);
    job?.process?.kill();
    return null;
  }

  Future<bool> _exists(String path) async {
    try {
      final file = io.File(path);
      return await file.exists() && await file.length() > 0;
    } catch (_) {
      return false;
    }
  }

  /// The stored file, or the file of the same name in today's folder: iOS
  /// moves the app container on every install, which breaks stored paths.
  Future<String?> _locate(String uri) async {
    if (uri.isEmpty) return null;
    final path = _path(uri);
    if (await _exists(path)) return uri;
    final name = path.split(RegExp(r'[\\/]')).last;
    if (name.isEmpty) return null;
    final moved = io.File('${_folder.path}${io.Platform.pathSeparator}$name');
    return await _exists(moved.path) ? moved.uri.toString() : null;
  }

  Future<int> _size(String path) async {
    try {
      return await io.File(path).length();
    } catch (_) {
      return 0;
    }
  }

  Future<bool> _delete(String path) async {
    try {
      final file = io.File(path);
      if (!await file.exists()) return false;
      await file.delete();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// "Share" on desktop shows the file in Finder (the macOS host's
  /// `reveal`) or Explorer (Windows has no `reveal`, so the channel throws).
  Future<Object?> _reveal(String path) async {
    try {
      await const MethodChannel('aria/desktop')
          .invokeMethod<void>('reveal', {'path': path});
      return null;
    } catch (_) {}
    try {
      await io.Process.run('explorer.exe', ['/select,', path]);
    } catch (_) {}
    return null;
  }

  static String _fileName(String artist, String title, String id) {
    final name =
        '$artist - $title [$id]'.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    return name.length > 180 ? name.substring(0, 180) : name;
  }

  Never _fail(String message) =>
      throw PlatformException(code: 'download_failed', message: message);

  Future<String> _download(Map<String, Object?> args) async {
    final id = args['id'] as String? ?? '';
    final uri = Uri.tryParse(args['url'] as String? ?? '');
    if (id.isEmpty ||
        uri == null ||
        !(uri.scheme == 'https' ||
            (uri.scheme == 'http' && uri.host == '127.0.0.1'))) {
      _fail('No downloadable audio source available.');
    }
    // A chosen folder that is gone (an unplugged drive) fails before the
    // fetch, with a message that says where to fix it.
    final chosen = args['folder'] as String? ?? '';
    final folder = chosen.isEmpty ? _folder : io.Directory(chosen);
    try {
      folder.createSync(recursive: true);
    } catch (_) {
      _fail('Cannot save to ${folder.path}. Choose another download folder '
          'in Settings.');
    }
    final job = _jobs[id] = _DownloadJob();
    final temp = io.Directory.systemTemp.createTempSync('aria-download-');
    try {
      final webm = args['container'] == 'webm';
      final staged = io.File(
          '${temp.path}${io.Platform.pathSeparator}source.${webm ? 'webm' : 'm4a'}');
      await _fetch(
          job,
          id,
          uri,
          Map<String, String>.from((args['headers'] as Map?) ?? const {}),
          staged);
      if (job.cancelled) _fail('Download cancelled.');

      final name = _fileName(args['artist'] as String? ?? 'Unknown artist',
          args['title'] as String? ?? 'Unknown', id);
      final ffmpeg = _ffmpeg;
      final io.File destination;
      if (ffmpeg != null) {
        final extension = downloadExtension(
            args['format'] as String? ?? 'mp3', webm);
        destination = io.File(
            '${folder.path}${io.Platform.pathSeparator}$name.$extension');
        final encoded = io.File(
            '${temp.path}${io.Platform.pathSeparator}encoded.$extension');
        await _encode(job, id, ffmpeg, staged, encoded, args);
        if (job.cancelled) _fail('Download cancelled.');
        await _move(encoded, destination);
      } else {
        destination = io.File(
            '${folder.path}${io.Platform.pathSeparator}$name.${webm ? 'webm' : 'm4a'}');
        await _move(staged, destination);
      }
      if (await destination.length() == 0) _fail('Saved audio file is empty.');
      return destination.uri.toString();
    } on PlatformException {
      rethrow;
    } catch (error) {
      _fail(job.cancelled
          ? 'Download cancelled.'
          : 'Download failed. Tap to retry.');
    } finally {
      _jobs.remove(id);
      job.client?.close(force: true);
      try {
        temp.deleteSync(recursive: true);
      } catch (_) {}
    }
  }

  Future<void> _move(io.File from, io.File to) async {
    try {
      await from.rename(to.path);
    } on io.FileSystemException {
      await from.copy(to.path);
    }
  }

  /// Largest range asked for at once. Whole-file requests to the stream
  /// servers are throttled to playback speed; ranged ones are not.
  static const _chunk = 4 * 1024 * 1024;

  Future<void> _fetch(_DownloadJob job, String id, Uri uri,
      Map<String, String> headers, io.File into) async {
    final client = job.client = io.HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    final sink = into.openWrite();
    var bytes = 0;
    int? total;
    var last = DateTime.fromMillisecondsSinceEpoch(0);
    try {
      while (total == null || bytes < total) {
        if (job.cancelled) _fail('Download cancelled.');
        final request = await client.getUrl(uri);
        headers.forEach(request.headers.set);
        request.headers.set('range', 'bytes=$bytes-${bytes + _chunk - 1}');
        final response = await request.close();
        if (response.statusCode != 200 && response.statusCode != 206) {
          await response.drain<void>();
          _fail('Download server returned ${response.statusCode}.');
        }
        final type = response.headers.contentType?.mimeType ?? '';
        if (type.contains('text') || type.contains('json')) {
          await response.drain<void>();
          _fail('Server did not return audio.');
        }
        final range = response.headers.value('content-range');
        final match = range == null
            ? null
            : RegExp(r'bytes (\d+)-(\d+)/(\d+)').firstMatch(range);
        if (response.statusCode == 206) {
          if (match == null || int.parse(match.group(1)!) != bytes) {
            await response.drain<void>();
            _fail('Server returned the wrong part of the audio. Try again.');
          }
          total = int.parse(match.group(3)!);
        } else {
          // The server ignored the range and sent everything.
          if (bytes != 0) {
            await response.drain<void>();
            _fail('Server returned the wrong part of the audio. Try again.');
          }
          total = response.contentLength > 0 ? response.contentLength : null;
        }
        var received = 0;
        await for (final part in response) {
          if (job.cancelled) _fail('Download cancelled.');
          sink.add(part);
          received += part.length;
          bytes += part.length;
          final now = DateTime.now();
          if (total != null && now.difference(last).inMilliseconds > 250) {
            last = now;
            _report(id, bytes / total * .85);
          }
        }
        if (received == 0) _fail('Incomplete audio file.');
        // A 200 for the whole file ends the loop; ranged answers continue.
        if (response.statusCode == 200) {
          total ??= bytes;
          break;
        }
      }
    } finally {
      await sink.close();
    }
    if (bytes == 0 || bytes != total) {
      _fail('Incomplete audio file.');
    }
  }

  Future<void> _encode(_DownloadJob job, String id, String ffmpeg,
      io.File source, io.File destination, Map<String, Object?> args) async {
    final format = args['format'] as String? ?? 'mp3';
    final stage = format == 'original' ? 'saving' : 'converting';
    _report(id, .85, stage);
    final seconds = (args['duration'] as num?)?.toDouble() ?? 0;
    final process = job.process = await io.Process.start(ffmpeg, [
      '-nostdin',
      '-y',
      '-nostats',
      '-progress',
      'pipe:1',
      ...downloadFfmpegArguments(
          format: format,
          webm: args['container'] == 'webm',
          input: source.path,
          output: destination.path,
          bitrate: args['mp3Bitrate'] as String? ?? '192k',
          title: '${args['title'] ?? ''}',
          artist: '${args['artist'] ?? ''}',
          album: '${args['album'] ?? ''}'),
    ]);
    unawaited(process.stderr.drain<void>());
    final lines = process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
      final match = RegExp(r'^out_time_(?:us|ms)=(\d+)').firstMatch(line);
      if (match != null && seconds > 0) {
        final fraction =
            (int.parse(match.group(1)!) / 1e6 / seconds).clamp(0.0, 1.0);
        _report(id, .85 + fraction * .14, stage);
      }
    });
    final code = await process.exitCode;
    await lines.cancel();
    if (job.cancelled) _fail('Download cancelled.');
    if (code != 0 ||
        !destination.existsSync() ||
        destination.lengthSync() == 0) {
      _fail(format == 'original'
          ? 'Could not save the audio file. Tap download to retry.'
          : 'Could not convert audio to MP3. Tap download to retry.');
    }
  }
}

class _DownloadJob {
  bool cancelled = false;
  io.HttpClient? client;
  io.Process? process;
}
