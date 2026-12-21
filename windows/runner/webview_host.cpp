#include "webview_host.h"

#include <shlobj.h>
#include <shlwapi.h>
#include <wrl.h>

#include <string>
#include <utility>

#include "WebView2.h"

using Microsoft::WRL::Callback;
using Microsoft::WRL::ComPtr;

namespace {

// The page lives at a virtual address under the YouTube origin because
// BotGuard checks where it runs; nothing is fetched from there.
constexpr wchar_t kPageUrl[] = L"https://www.youtube.com/__stillwave/potoken.html";
constexpr wchar_t kHostClass[] = L"StillwaveWebViewHost";

// window.PoTokenBridge.anything(a, b) posts {name, args} to the host.
constexpr wchar_t kBridgeScript[] =
    L"window.PoTokenBridge = new Proxy({}, { get: function(_, name) {"
    L"  return function() {"
    L"    var args = Array.prototype.slice.call(arguments).map(String);"
    L"    window.chrome.webview.postMessage({ name: String(name), args: args });"
    L"  };"
    L"} });";

std::string Narrow(const std::wstring& text) {
  if (text.empty()) return "";
  int length = WideCharToMultiByte(CP_UTF8, 0, text.c_str(),
                                   static_cast<int>(text.size()), nullptr, 0,
                                   nullptr, nullptr);
  std::string out(length, '\0');
  WideCharToMultiByte(CP_UTF8, 0, text.c_str(), static_cast<int>(text.size()),
                      out.data(), length, nullptr, nullptr);
  return out;
}

std::string JsonEscape(const std::string& text) {
  std::string out;
  for (unsigned char c : text) {
    switch (c) {
      case '"': out += "\\\""; break;
      case '\\': out += "\\\\"; break;
      case '\n': out += "\\n"; break;
      case '\r': out += "\\r"; break;
      case '\t': out += "\\t"; break;
      default:
        if (c < 0x20) {
          char buffer[8];
          snprintf(buffer, sizeof(buffer), "\\u%04x", c);
          out += buffer;
        } else {
          out += static_cast<char>(c);
        }
    }
  }
  return out;
}

std::wstring UserDataFolder() {
  PWSTR path = nullptr;
  std::wstring folder;
  if (SUCCEEDED(SHGetKnownFolderPath(FOLDERID_LocalAppData, 0, nullptr, &path))) {
    folder = std::wstring(path) + L"\\Stillwave\\webview";
  }
  CoTaskMemFree(path);
  return folder;
}

LRESULT CALLBACK HostProc(HWND window, UINT message, WPARAM w, LPARAM l) {
  return DefWindowProcW(window, message, w, l);
}

}  // namespace

struct WebViewHost::Impl {
  Emit emit;
  HWND window = nullptr;
  std::string html;
  // Bumped on every Load/Close so a late callback from an older browser is ignored.
  int generation = 0;
  ComPtr<ICoreWebView2Environment> environment;
  ComPtr<ICoreWebView2Controller> controller;
  ComPtr<ICoreWebView2> view;
  EventRegistrationToken request_token{}, message_token{}, failed_token{};

  void Error(const char* stage, HRESULT hr) {
    char buffer[96];
    snprintf(buffer, sizeof(buffer), "0x%08lx", static_cast<unsigned long>(hr));
    emit(std::string("{\"type\":\"error\",\"stage\":\"") + stage +
         "\",\"message\":\"" + buffer + "\"}");
  }

  void EnsureWindow() {
    if (window) return;
    WNDCLASSW cls = {};
    cls.lpfnWndProc = HostProc;
    cls.hInstance = GetModuleHandleW(nullptr);
    cls.lpszClassName = kHostClass;
    RegisterClassW(&cls);
    // Never shown: WebView2 only needs a window to belong to.
    window = CreateWindowExW(WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE, kHostClass,
                             L"", WS_POPUP, 0, 0, 1, 1, nullptr, nullptr,
                             cls.hInstance, nullptr);
  }

  void Reset() {
    ++generation;
    if (view) {
      if (request_token.value) view->remove_WebResourceRequested(request_token);
      if (message_token.value) view->remove_WebMessageReceived(message_token);
      if (failed_token.value) view->remove_ProcessFailed(failed_token);
    }
    request_token = {};
    message_token = {};
    failed_token = {};
    view.Reset();
    if (controller) controller->Close();
    controller.Reset();
  }

  void Start() {
    EnsureWindow();
    if (!window) return Error("window", E_FAIL);
    const int mine = generation;
    auto create_controller = [this, mine]() {
      HRESULT hr = environment->CreateCoreWebView2Controller(
          window,
          Callback<ICoreWebView2CreateCoreWebView2ControllerCompletedHandler>(
              [this, mine](HRESULT result, ICoreWebView2Controller* created) -> HRESULT {
                if (mine != generation) return S_OK;
                if (FAILED(result) || !created) {
                  Error("controller", result);
                  return S_OK;
                }
                controller = created;
                controller->put_IsVisible(FALSE);
                RECT bounds = {0, 0, 1, 1};
                controller->put_Bounds(bounds);
                controller->get_CoreWebView2(&view);
                Configure();
                return S_OK;
              })
              .Get());
      if (FAILED(hr)) Error("controller", hr);
    };
    if (environment) return create_controller();
    HRESULT hr = CreateCoreWebView2EnvironmentWithOptions(
        nullptr, UserDataFolder().c_str(), nullptr,
        Callback<ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler>(
            [this, mine, create_controller](HRESULT result,
                                            ICoreWebView2Environment* created) -> HRESULT {
              if (mine != generation) return S_OK;
              if (FAILED(result) || !created) {
                Error("environment", result);
                return S_OK;
              }
              environment = created;
              create_controller();
              return S_OK;
            })
            .Get());
    // E_FAIL-ish codes here mean the WebView2 runtime is not installed.
    if (FAILED(hr)) Error("environment", hr);
  }

  void Configure() {
    ComPtr<ICoreWebView2Settings> settings;
    view->get_Settings(&settings);
    if (settings) {
      settings->put_IsScriptEnabled(TRUE);
      settings->put_AreDefaultContextMenusEnabled(FALSE);
      settings->put_AreDevToolsEnabled(FALSE);
      settings->put_AreDefaultScriptDialogsEnabled(FALSE);
      settings->put_IsStatusBarEnabled(FALSE);
      settings->put_IsZoomControlEnabled(FALSE);
    }
    std::string user_agent;
    ComPtr<ICoreWebView2Settings2> settings2;
    if (settings && SUCCEEDED(settings.As(&settings2))) {
      LPWSTR agent = nullptr;
      if (SUCCEEDED(settings2->get_UserAgent(&agent)) && agent) {
        user_agent = Narrow(agent);
        CoTaskMemFree(agent);
      }
    }

    view->AddWebResourceRequestedFilter(L"*", COREWEBVIEW2_WEB_RESOURCE_CONTEXT_ALL);
    view->add_WebResourceRequested(
        Callback<ICoreWebView2WebResourceRequestedEventHandler>(
            [this](ICoreWebView2*, ICoreWebView2WebResourceRequestedEventArgs* args) -> HRESULT {
              ComPtr<ICoreWebView2WebResourceRequest> request;
              args->get_Request(&request);
              LPWSTR uri = nullptr;
              request->get_Uri(&uri);
              const bool ours = uri && wcscmp(uri, kPageUrl) == 0;
              CoTaskMemFree(uri);
              ComPtr<ICoreWebView2WebResourceResponse> response;
              if (ours) {
                ComPtr<IStream> body;
                body.Attach(SHCreateMemStream(
                    reinterpret_cast<const BYTE*>(html.data()),
                    static_cast<UINT>(html.size())));
                environment->CreateWebResourceResponse(
                    body.Get(), 200, L"OK",
                    L"Content-Type: text/html; charset=utf-8", &response);
              } else {
                // Everything else (the page itself, favicon, scripts) is refused.
                environment->CreateWebResourceResponse(nullptr, 403, L"Blocked",
                                                       L"", &response);
              }
              args->put_Response(response.Get());
              return S_OK;
            })
            .Get(),
        &request_token);
    view->AddScriptToExecuteOnDocumentCreated(kBridgeScript, nullptr);
    view->add_WebMessageReceived(
        Callback<ICoreWebView2WebMessageReceivedEventHandler>(
            [this](ICoreWebView2*, ICoreWebView2WebMessageReceivedEventArgs* args) -> HRESULT {
              LPWSTR json = nullptr;
              if (SUCCEEDED(args->get_WebMessageAsJson(&json)) && json) {
                emit("{\"type\":\"message\",\"message\":" + Narrow(json) + "}");
                CoTaskMemFree(json);
              }
              return S_OK;
            })
            .Get(),
        &message_token);
    view->add_ProcessFailed(
        Callback<ICoreWebView2ProcessFailedEventHandler>(
            [this](ICoreWebView2*, ICoreWebView2ProcessFailedEventArgs*) -> HRESULT {
              emit("{\"type\":\"dead\"}");
              return S_OK;
            })
            .Get(),
        &failed_token);

    emit("{\"type\":\"ready\",\"userAgent\":\"" + JsonEscape(user_agent) + "\"}");
    HRESULT hr = view->Navigate(kPageUrl);
    if (FAILED(hr)) Error("navigate", hr);
  }
};

WebViewHost::WebViewHost(Emit emit) : impl_(new Impl) {
  impl_->emit = std::move(emit);
}

WebViewHost::~WebViewHost() {
  Close();
  if (impl_->window) DestroyWindow(impl_->window);
}

void WebViewHost::Load(const std::string& html) {
  impl_->Reset();
  impl_->html = html;
  impl_->Start();
}

void WebViewHost::Eval(const std::wstring& script) {
  if (!impl_->view) return;
  impl_->view->ExecuteScript(script.c_str(), nullptr);
}

void WebViewHost::Close() {
  impl_->Reset();
  impl_->environment.Reset();
}
