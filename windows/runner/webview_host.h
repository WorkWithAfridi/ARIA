#ifndef RUNNER_WEBVIEW_HOST_H_
#define RUNNER_WEBVIEW_HOST_H_

#include <windows.h>

#include <functional>
#include <memory>
#include <string>

// A hidden WebView2 that runs YouTube's BotGuard so the Kotlin sidecar can mint
// PoTokens (docs/WINDOWS.md D5). It is the Windows counterpart of the Android
// WebView in BotGuardPoTokenMinter. It shows nothing, serves one in-memory page
// under the youtube.com origin and blocks every other request.
//
// Events go out as JSON text: {"type":"ready","userAgent":"..."},
// {"type":"message","message":{...}} for window.PoTokenBridge calls,
// {"type":"error","stage":"...","message":"..."} and {"type":"dead"}.
class WebViewHost {
 public:
  using Emit = std::function<void(const std::string& json)>;
  explicit WebViewHost(Emit emit);
  ~WebViewHost();

  // Starts (or restarts) the browser and loads [html] (UTF-8) as the page.
  void Load(const std::string& html);
  // Runs a script in the page. Results come back through PoTokenBridge calls.
  void Eval(const std::wstring& script);
  void Close();

 private:
  struct Impl;
  std::unique_ptr<Impl> impl_;
};

#endif  // RUNNER_WEBVIEW_HOST_H_
