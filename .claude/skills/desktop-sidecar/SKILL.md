---
name: desktop-sidecar
description: Work on the desktop provider sidecar (native/core + native/desktop JVM process) used by Windows and macOS - catalog methods, stream resolution, SABR loopback server, PoTokens through the hidden browser relay, process lifecycle and the JSON-lines protocol.
---

# Desktop provider sidecar

One Kotlin catalog for every platform: `native/core` is compiled into the
Android app and into `native/desktop`, a JVM process that Windows and macOS
start and speak to over stdio. Read `docs/WINDOWS.md` §3.1–3.3 and
`docs/MACOS.md` D1–D2.

## Map

| Piece | File |
| --- | --- |
| Protocol and process (Dart) | `lib/data/datasources/provider_transport.dart` (`CoreProcessTransport`, `locateCoreCommand`, `installProviderSidecar`) |
| Calls (Dart) | `lib/data/datasources/catalog_platform.dart` |
| Entry, protocol 1 | `native/desktop/.../desktop/Main.kt` |
| Core methods | `native/core/.../core/StillwaveCore.kt` |
| Loopback ranges and SABR | `native/desktop/.../StreamServer.kt`, `native/core/.../sabr/` |
| PoTokens | `DesktopTokenProvider.kt`, `DesktopBotGuard.kt`, `DesktopBrowser.kt` |
| Hidden browser hosts | Windows `windows/runner/webview_host.cpp`, macOS `macos/Runner/PoTokenWebView.swift` |

## Rules

- `native/core` must not import `android.*` or `io.flutter.*`. A change there
  ships to Android too: also run `cd android && ./gradlew :app:compileDebugKotlin`.
- stdout is the protocol only; log to stderr.
- The sidecar exits when stdin closes; keep it that way so a crashed UI never
  leaves it running.
- Bump `PROTOCOL_VERSION` (Kotlin) and `CoreProcessTransport.protocolVersion`
  (Dart) together when the wire format changes.
- Never log stream URLs, tokens or request headers.
- The browser relay is the same JSON on every host: events `ready`
  (`userAgent`), `message` (`{name, args}`), `error` (`stage`, `message`),
  `dead`; ops `load` (`html`), `eval` (`script`), `close`.

## Checks

```sh
./android/gradlew -p native/desktop test installDist
flutter test test/provider_transport_test.dart test/provider_sidecar_live_test.dart
```

Live smoke test without the app: start
`native/desktop/build/install/stillwave-core/bin/stillwave-core --data-dir=<tmp>`,
wait for `{"event":"ready"}`, send `search` and `resolve`. `diagnostics.potoken`
mints one token pair and reports only sizes and timing.
