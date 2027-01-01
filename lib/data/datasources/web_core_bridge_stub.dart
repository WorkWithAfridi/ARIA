import 'package:flutter/services.dart';

/// Runs [method] on the page's core and answers its JSON text: `{"result": …}`
/// or `{"error": {"code", "message"}}`. Throws a [PlatformException] when the
/// core cannot be loaded.
Future<String> callWebCore(String method, String argumentsJson) =>
    throw PlatformException(
        code: 'engine_unavailable', message: 'The web core is not here.');

/// Implements the `aria/desktop` host with the browser's own APIs.
void installWebHost() {}
