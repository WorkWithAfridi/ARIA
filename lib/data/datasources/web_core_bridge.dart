/// The page's side of the app (docs/WEB.md): [callWebCore] runs the shared
/// core, [installWebHost] answers the `aria/desktop` channel. Only the browser
/// has them; everywhere else the first throws and the second does nothing.
library;

export 'web_core_bridge_stub.dart'
    if (dart.library.js_interop) 'web_core_bridge_web.dart';
