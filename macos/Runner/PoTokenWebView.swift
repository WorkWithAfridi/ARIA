import WebKit

/// The hidden browser that runs BotGuard for PoTokens: the macOS counterpart
/// of `windows/runner/webview_host.cpp`, speaking the same JSON events
/// (`ready` with `userAgent`, `message` with `{name, args}`, `error` with
/// `stage` and `message`, `dead`).
///
/// - The page is the HTML the sidecar sends, loaded under a youtube.com base
///   URL because BotGuard checks its origin. Nothing is fetched from there:
///   every subresource is blocked by a content rule list and every other
///   navigation is cancelled.
/// - `window.PoTokenBridge.<name>(…)` posts `{name, args}` to the host.
/// - A non-persistent data store, so nothing is written to disk.
/// - Never added to a window.
final class PoTokenWebView: NSObject, WKNavigationDelegate {
  private static let pageURL = URL(string: "https://www.youtube.com/__stillwave/potoken.html")!
  private static let bridgeScript = """
    window.PoTokenBridge = new Proxy({}, { get: function(_, name) {
      return function() {
        var args = Array.prototype.slice.call(arguments).map(String);
        window.webkit.messageHandlers.stillwave.postMessage({ name: String(name), args: args });
      };
    } });
    """
  // Everything but the page itself. `raw` covers fetch and XHR.
  private static let blockRules = """
    [{"trigger":{"url-filter":".*","resource-type":["image","style-sheet","script","font","raw","svg-document","media","popup","ping","fetch","websocket","other"]},"action":{"type":"block"}}]
    """
  private static var rules: WKContentRuleList?

  private let emit: (String) -> Void
  private var view: WKWebView?
  /// Bumped on every load and close, so a late callback from an older page
  /// is ignored.
  private var generation = 0

  init(emit: @escaping (String) -> Void) {
    self.emit = emit
  }

  func load(html: String) {
    reset()
    let mine = generation
    withRules { [weak self] rules, error in
      guard let self = self, mine == self.generation else { return }
      guard let rules = rules else {
        self.fail("rules", error?.localizedDescription ?? "content rules unavailable")
        return
      }
      self.start(html: html, rules: rules)
    }
  }

  func eval(_ script: String) {
    view?.evaluateJavaScript(script) { _, _ in }
  }

  func close() {
    reset()
  }

  // MARK: Private

  private func withRules(_ done: @escaping (WKContentRuleList?, Error?) -> Void) {
    if let rules = PoTokenWebView.rules { return done(rules, nil) }
    WKContentRuleListStore.default().compileContentRuleList(
      forIdentifier: "stillwave-potoken-block",
      encodedContentRuleList: PoTokenWebView.blockRules
    ) { rules, error in
      DispatchQueue.main.async {
        PoTokenWebView.rules = rules
        done(rules, error)
      }
    }
  }

  private func start(html: String, rules: WKContentRuleList) {
    let configuration = WKWebViewConfiguration()
    configuration.websiteDataStore = .nonPersistent()
    // A Safari-shaped user agent; the default WebKit one has no version.
    configuration.applicationNameForUserAgent = "Version/18.0 Safari/605.1.15"
    let content = configuration.userContentController
    content.add(rules)
    content.addUserScript(WKUserScript(
      source: PoTokenWebView.bridgeScript, injectionTime: .atDocumentStart, forMainFrameOnly: true))
    content.add(WeakMessageHandler(self), name: "stillwave")
    let view = WKWebView(frame: NSRect(x: 0, y: 0, width: 1, height: 1), configuration: configuration)
    view.navigationDelegate = self
    self.view = view
    view.loadHTMLString(html, baseURL: PoTokenWebView.pageURL)
  }

  private func reset() {
    generation += 1
    guard let view = view else { return }
    view.navigationDelegate = nil
    view.stopLoading()
    view.configuration.userContentController.removeScriptMessageHandler(forName: "stillwave")
    view.configuration.userContentController.removeAllUserScripts()
    self.view = nil
  }

  fileprivate func received(_ body: Any) {
    guard let message = body as? [String: Any],
          JSONSerialization.isValidJSONObject(message),
          let data = try? JSONSerialization.data(withJSONObject: message),
          let json = String(data: data, encoding: .utf8)
    else { return }
    emit("{\"type\":\"message\",\"message\":\(json)}")
  }

  private func fail(_ stage: String, _ message: String) {
    send(["type": "error", "stage": stage, "message": message])
  }

  private func send(_ event: [String: Any]) {
    guard let data = try? JSONSerialization.data(withJSONObject: event),
          let json = String(data: data, encoding: .utf8)
    else { return }
    emit(json)
  }

  // MARK: WKNavigationDelegate

  func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
               decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
    let url = action.request.url
    let ours = url == PoTokenWebView.pageURL || url?.scheme == "about"
    decisionHandler(ours ? .allow : .cancel)
  }

  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    guard webView === view else { return }
    let mine = generation
    webView.evaluateJavaScript("navigator.userAgent") { [weak self] value, _ in
      guard let self = self, mine == self.generation else { return }
      self.send(["type": "ready", "userAgent": value as? String ?? ""])
    }
  }

  func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
    guard webView === view else { return }
    fail("navigate", error.localizedDescription)
  }

  func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
               withError error: Error) {
    guard webView === view else { return }
    fail("navigate", error.localizedDescription)
  }

  func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
    guard webView === view else { return }
    send(["type": "dead"])
  }
}

/// WKUserContentController keeps its handlers strongly; this breaks the cycle.
private final class WeakMessageHandler: NSObject, WKScriptMessageHandler {
  private weak var target: PoTokenWebView?
  init(_ target: PoTokenWebView) { self.target = target }
  func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
    target?.received(message.body)
  }
}
