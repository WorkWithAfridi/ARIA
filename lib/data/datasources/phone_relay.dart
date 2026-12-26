import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;
import 'dart:math';

/// Something a phone sent to the TV through [PhoneRelay].
class PhoneMessage {
  const PhoneMessage(this.text, {this.file = false});

  /// The text typed or pasted on the phone, or the contents of the chosen
  /// file.
  final String text;

  /// The text came from a file (a library backup), not the text box.
  final bool file;
}

/// "Send from phone" (docs/TV.md T7): a small web page on the local network
/// that lets a phone send text (a search, a playlist link) or a backup file
/// to the TV, so nothing has to be typed with the remote.
///
/// The page lives under a random path made when the relay starts, so only a
/// device that scanned the code on screen can reach it. The relay runs only
/// while the panel that shows the code is open.
class PhoneRelay {
  PhoneRelay._(this._server, this.token, this.host);

  final io.HttpServer _server;

  /// The random path segment that guards the page.
  final String token;

  /// The TV's address on the local network.
  final String host;

  final _messages = StreamController<PhoneMessage>.broadcast();

  /// The largest request accepted: backups of big libraries are a few MB.
  static const maxBytes = 8 * 1024 * 1024;

  /// Messages from the phone, in order.
  Stream<PhoneMessage> get messages => _messages.stream;

  /// The address to open on the phone.
  String get url => 'http://$host:${_server.port}/$token';

  /// Starts the relay on the local network address, or returns null when the
  /// TV has none (no Wi-Fi or Ethernet).
  static Future<PhoneRelay?> start({String? host}) async {
    host ??= await localAddress();
    if (host == null) return null;
    final server = await io.HttpServer.bind(io.InternetAddress.anyIPv4, 0);
    final relay = PhoneRelay._(server, newToken(), host);
    relay._serve();
    return relay;
  }

  /// A 128-bit random token, safe in a URL path.
  static String newToken([Random? random]) {
    random ??= Random.secure();
    final bytes = List<int>.generate(16, (_) => random!.nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  /// The first private IPv4 address, preferring Wi-Fi and Ethernet.
  static Future<String?> localAddress() async {
    try {
      final interfaces = await io.NetworkInterface.list(
          type: io.InternetAddressType.IPv4, includeLoopback: false);
      final addresses = [
        for (final interface in interfaces)
          for (final address in interface.addresses)
            if (_isPrivate(address.address)) address.address,
      ];
      return addresses.isEmpty ? null : addresses.first;
    } on Object {
      return null;
    }
  }

  static bool _isPrivate(String address) {
    final parts = address.split('.').map(int.tryParse).toList();
    if (parts.length != 4 || parts.contains(null)) return false;
    final a = parts[0]!, b = parts[1]!;
    return a == 10 ||
        (a == 172 && b >= 16 && b <= 31) ||
        (a == 192 && b == 168);
  }

  void _serve() {
    _server.listen((request) {
      unawaited(_handle(request).catchError((Object _) {
        try {
          request.response.statusCode = io.HttpStatus.badRequest;
          unawaited(request.response.close());
        } on Object {
          // The connection is already gone.
        }
      }));
    }, onError: (Object _) {});
  }

  Future<void> _handle(io.HttpRequest request) async {
    final response = request.response;
    final path = request.uri.path;
    response.headers
      ..set('Cache-Control', 'no-store')
      ..set('X-Content-Type-Options', 'nosniff')
      ..set('Referrer-Policy', 'no-referrer');
    if (request.method == 'GET' && path == '/$token') {
      response.headers.contentType = io.ContentType.html;
      response.write(page);
      return response.close();
    }
    if (request.method == 'POST' && path == '/$token/send') {
      if (request.contentLength > maxBytes) {
        response.statusCode = io.HttpStatus.requestEntityTooLarge;
        return response.close();
      }
      final bytes = <int>[];
      await for (final chunk in request) {
        bytes.addAll(chunk);
        if (bytes.length > maxBytes) {
          response.statusCode = io.HttpStatus.requestEntityTooLarge;
          return response.close();
        }
      }
      final body = jsonDecode(utf8.decode(bytes));
      final text = body is Map ? body['text'] : null;
      if (text is! String || text.trim().isEmpty) {
        response.statusCode = io.HttpStatus.badRequest;
        return response.close();
      }
      if (!_messages.isClosed) {
        _messages.add(PhoneMessage(text.trim(), file: body['file'] == true));
      }
      response.statusCode = io.HttpStatus.noContent;
      return response.close();
    }
    response.statusCode = io.HttpStatus.notFound;
    return response.close();
  }

  Future<void> close() async {
    await _server.close(force: true);
    await _messages.close();
  }

  /// The phone page: a text box, a backup file picker and a send button. It
  /// holds no user data, so nothing in it needs escaping.
  static const page = '''<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Send to ARIA</title>
<style>
:root{color-scheme:light dark;font-family:system-ui,sans-serif}
body{margin:0;padding:24px;max-width:560px;margin-inline:auto;background:#0b0b0b;color:#f4f4f2}
h1{font-size:24px;margin:8px 0 4px}p{color:#a8a8a4;margin:0 0 20px;line-height:1.4}
textarea{width:100%;box-sizing:border-box;min-height:120px;padding:12px;border-radius:12px;border:1px solid #3a3a38;background:#151515;color:inherit;font:inherit}
button,label.file{display:block;width:100%;box-sizing:border-box;margin-top:12px;padding:14px;border-radius:999px;border:1px solid #f4f4f2;font:600 16px system-ui;text-align:center;cursor:pointer}
button{background:#f4f4f2;color:#0b0b0b}label.file{background:transparent;color:#f4f4f2}
input[type=file]{display:none}#status{margin-top:16px;min-height:1.4em;color:#f4f4f2}
</style></head><body>
<h1>Send to ARIA</h1>
<p>Type a search, or paste a playlist link from YouTube, YouTube Music or Spotify. It appears on the TV.</p>
<textarea id="text" placeholder="Search or link"></textarea>
<button id="send">Send to TV</button>
<label class="file">Restore a backup file<input id="file" type="file" accept=".json,application/json"></label>
<div id="status" role="status"></div>
<script>
const status=document.getElementById('status');
async function send(text,file){
  status.textContent='Sending…';
  try{
    const r=await fetch(location.pathname+'/send',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({text,file})});
    status.textContent=r.ok?'Sent. Look at the TV.':'The TV could not take that.';
  }catch(e){status.textContent='The TV is not reachable. Is the code still on screen?';}
}
document.getElementById('send').onclick=()=>{
  const text=document.getElementById('text').value.trim();
  if(text)send(text,false);
};
document.getElementById('file').onchange=async e=>{
  const f=e.target.files[0];if(!f)return;
  send(await f.text(),true);e.target.value='';
};
</script></body></html>''';
}
