#include "aria_host.h"

#include <dwmapi.h>
#include <flutter/standard_method_codec.h>
#include <shellapi.h>
#include <shlobj.h>

#include <string>
#include <vector>

#include "file_dialogs.h"
#include "jump_list.h"
#include "resource.h"
#include "utils.h"

namespace {

constexpr UINT kTrayMessage = WM_APP + 1;
constexpr UINT kTrayId = 1;
constexpr UINT kMenuToggle = 1, kMenuNext = 2, kMenuPrevious = 3,
               kMenuOpen = 4, kMenuQuit = 5;
// Smallest window, in device-independent pixels.
constexpr int kMinWidth = 400, kMinHeight = 600;

std::wstring Widen(const std::string& text) {
  if (text.empty()) return L"";
  int length = MultiByteToWideChar(CP_UTF8, 0, text.c_str(),
                                   static_cast<int>(text.size()), nullptr, 0);
  std::wstring out(length, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, text.c_str(), static_cast<int>(text.size()),
                      out.data(), length);
  return out;
}

const flutter::EncodableValue* Find(const flutter::EncodableMap& map,
                                    const char* key) {
  auto it = map.find(flutter::EncodableValue(key));
  return it == map.end() ? nullptr : &it->second;
}

std::wstring GetString(const flutter::EncodableMap& map, const char* key) {
  auto* value = Find(map, key);
  if (value && std::holds_alternative<std::string>(*value)) {
    return Widen(std::get<std::string>(*value));
  }
  return L"";
}

bool GetBool(const flutter::EncodableMap& map, const char* key) {
  auto* value = Find(map, key);
  return value && std::holds_alternative<bool>(*value) &&
         std::get<bool>(*value);
}

int64_t GetInt(const flutter::EncodableMap& map, const char* key) {
  auto* value = Find(map, key);
  if (!value) return 0;
  if (std::holds_alternative<int32_t>(*value)) return std::get<int32_t>(*value);
  if (std::holds_alternative<int64_t>(*value)) return std::get<int64_t>(*value);
  return 0;
}

std::wstring PlacementFile() {
  PWSTR path = nullptr;
  std::wstring file;
  if (SUCCEEDED(SHGetKnownFolderPath(FOLDERID_LocalAppData, 0, nullptr,
                                     &path))) {
    std::wstring dir = std::wstring(path) + L"\\ARIA";
    CreateDirectoryW(dir.c_str(), nullptr);
    file = dir + L"\\window.ini";
  }
  CoTaskMemFree(path);
  return file;
}

}  // namespace

AriaHost::AriaHost(HWND window, flutter::BinaryMessenger* messenger)
    : window_(window) {
  channel_ = std::make_unique<flutter::MethodChannel<Value>>(
      messenger, "aria/desktop",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<Value>& call,
             std::unique_ptr<flutter::MethodResult<Value>> result) {
        OnMethod(call, std::move(result));
      });
  media_ = std::make_unique<MediaControls>(window);
}

AriaHost::~AriaHost() {
  SetTray(false);
  if (channel_) channel_->SetMethodCallHandler(nullptr);
}

void AriaHost::Invoke(const std::string& method, Value argument) {
  if (channel_) channel_->InvokeMethod(method, std::make_unique<Value>(argument));
}

void AriaHost::OnMethod(
    const flutter::MethodCall<Value>& call,
    std::unique_ptr<flutter::MethodResult<Value>> result) {
  const auto& name = call.method_name();
  const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
  if (name == "media" && args) {
    MediaInfo info;
    info.has_track = GetBool(*args, "hasTrack");
    info.title = GetString(*args, "title");
    info.artist = GetString(*args, "artist");
    info.album = GetString(*args, "album");
    info.artwork = GetString(*args, "artwork");
    info.playing = GetBool(*args, "playing");
    info.can_next = GetBool(*args, "canNext");
    info.can_previous = GetBool(*args, "canPrevious");
    info.position_ms = GetInt(*args, "positionMs");
    info.duration_ms = GetInt(*args, "durationMs");
    media_->Update(info);
    std::wstring tip = info.has_track && !info.title.empty()
                           ? info.title +
                                 (info.artist.empty() ? L"" : L" - " + info.artist)
                           : L"ARIA";
    UpdateTrayTip(tip);
    result->Success();
  } else if (name == "tray" && args) {
    close_to_tray_ = GetBool(*args, "closeToTray");
    SetTray(GetBool(*args, "visible"));
    result->Success();
  } else if (name == "toggleFullscreen") {
    if (ToggleFullscreen()) {
      result->Success();
    } else {
      result->Error("window", "Could not change the window mode");
    }
  } else if (name == "dark" && args) {
    BOOL dark = GetBool(*args, "dark") ? TRUE : FALSE;
    DwmSetWindowAttribute(window_, DWMWA_USE_IMMERSIVE_DARK_MODE, &dark,
                          sizeof(dark));
    result->Success();
  } else if (name == "jumpList" && args) {
    if (GetBool(*args, "enabled")) {
      BuildJumpList();
    } else {
      ClearJumpList();
    }
    result->Success();
  } else if (name == "pickFile" && args) {
    // Dart reads or writes the file; this only asks where. `folder` asks for
    // a music folder instead (docs/AUDIO_HIFI.md H4b).
    const bool save = GetBool(*args, "save");
    try {
      auto path = GetBool(*args, "folder") ? PickFolderPath(window_)
                  : save ? PickSavePath(window_, GetString(*args, "name"))
                         : PickOpenPath(window_);
      if (path) {
        result->Success(Value(Utf8FromUtf16(path->c_str())));
      } else {
        result->Success();
      }
    } catch (const std::exception& error) {
      result->Error("dialog", error.what());
    }
  } else if (name == "potoken" && args) {
    // The sidecar drives a hidden WebView2 through Dart: load a page, run
    // scripts, close. Events come back on the same channel as JSON text.
    const std::string op = [&] {
      auto* value = Find(*args, "op");
      return value && std::holds_alternative<std::string>(*value)
                 ? std::get<std::string>(*value)
                 : std::string();
    }();
    if (!webview_) {
      webview_ = std::make_unique<WebViewHost>(
          [this](const std::string& json) { Invoke("potoken", Value(json)); });
    }
    if (op == "load") {
      auto* html = Find(*args, "html");
      webview_->Load(html && std::holds_alternative<std::string>(*html)
                         ? std::get<std::string>(*html)
                         : std::string());
    } else if (op == "eval") {
      webview_->Eval(GetString(*args, "script"));
    } else if (op == "close") {
      webview_->Close();
    }
    result->Success();
  } else if (name == "quit") {
    quitting_ = true;
    DestroyWindow(window_);
    result->Success();
  } else {
    result->NotImplemented();
  }
}

void AriaHost::SetTray(bool enabled) {
  if (enabled == tray_added_) return;
  NOTIFYICONDATAW data = {};
  data.cbSize = sizeof(data);
  data.hWnd = window_;
  data.uID = kTrayId;
  if (enabled) {
    data.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
    data.uCallbackMessage = kTrayMessage;
    data.hIcon = LoadIconW(GetModuleHandleW(nullptr),
                           MAKEINTRESOURCEW(IDI_APP_ICON));
    wcsncpy_s(data.szTip, tip_.c_str(), _TRUNCATE);
    tray_added_ = Shell_NotifyIconW(NIM_ADD, &data) == TRUE;
  } else {
    Shell_NotifyIconW(NIM_DELETE, &data);
    tray_added_ = false;
  }
}

void AriaHost::UpdateTrayTip(const std::wstring& tip) {
  tip_ = tip;
  if (!tray_added_) return;
  NOTIFYICONDATAW data = {};
  data.cbSize = sizeof(data);
  data.hWnd = window_;
  data.uID = kTrayId;
  data.uFlags = NIF_TIP;
  wcsncpy_s(data.szTip, tip_.c_str(), _TRUNCATE);
  Shell_NotifyIconW(NIM_MODIFY, &data);
}

bool AriaHost::ToggleFullscreen() {
  if (fullscreen_placement_) {
    const WINDOWPLACEMENT placement = *fullscreen_placement_;
    fullscreen_placement_.reset();
    SetWindowLongPtrW(window_, GWL_STYLE, window_style_);
    const bool restored = SetWindowPlacement(window_, &placement);
    return SetWindowPos(window_, nullptr, 0, 0, 0, 0,
                        SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER |
                            SWP_NOACTIVATE | SWP_FRAMECHANGED) && restored;
  }

  WINDOWPLACEMENT placement = {};
  placement.length = sizeof(placement);
  MONITORINFO monitor = {};
  monitor.cbSize = sizeof(monitor);
  if (!GetWindowPlacement(window_, &placement) ||
      !GetMonitorInfoW(MonitorFromWindow(window_, MONITOR_DEFAULTTONEAREST),
                       &monitor)) {
    return false;
  }

  SavePlacement(window_);
  fullscreen_placement_ = placement;
  window_style_ = GetWindowLongPtrW(window_, GWL_STYLE);
  if (IsZoomed(window_) || IsIconic(window_)) ShowWindow(window_, SW_RESTORE);
  SetWindowLongPtrW(window_, GWL_STYLE,
                    (window_style_ & ~WS_OVERLAPPEDWINDOW) | WS_POPUP);
  const RECT& bounds = monitor.rcMonitor;
  if (SetWindowPos(window_, HWND_TOP, bounds.left, bounds.top,
                   bounds.right - bounds.left, bounds.bottom - bounds.top,
                   SWP_NOACTIVATE | SWP_FRAMECHANGED | SWP_SHOWWINDOW)) {
    return true;
  }
  ToggleFullscreen();
  return false;
}

void AriaHost::ShowMainWindow() {
  if (IsIconic(window_)) {
    ShowWindow(window_, SW_RESTORE);
  } else {
    ShowWindow(window_, IsZoomed(window_) ? SW_SHOWMAXIMIZED : SW_SHOW);
  }
  SetForegroundWindow(window_);
}

void AriaHost::ShowTrayMenu() {
  HMENU menu = CreatePopupMenu();
  AppendMenuW(menu, MF_STRING, kMenuToggle, L"Play / Pause");
  AppendMenuW(menu, MF_STRING, kMenuNext, L"Next");
  AppendMenuW(menu, MF_STRING, kMenuPrevious, L"Previous");
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, kMenuOpen, L"Open ARIA");
  AppendMenuW(menu, MF_STRING, kMenuQuit, L"Quit");
  POINT point;
  GetCursorPos(&point);
  // Required so the menu closes when the user clicks elsewhere.
  SetForegroundWindow(window_);
  UINT command = TrackPopupMenu(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON,
                                point.x, point.y, 0, window_, nullptr);
  DestroyMenu(menu);
  switch (command) {
    case kMenuToggle:
      Invoke("tray", Value(std::string("toggle")));
      break;
    case kMenuNext:
      Invoke("tray", Value(std::string("next")));
      break;
    case kMenuPrevious:
      Invoke("tray", Value(std::string("previous")));
      break;
    case kMenuOpen:
      ShowMainWindow();
      break;
    case kMenuQuit:
      quitting_ = true;
      DestroyWindow(window_);
      break;
    default:
      break;
  }
}

std::optional<LRESULT> AriaHost::HandleMessage(HWND window, UINT message,
                                                    WPARAM wparam,
                                                    LPARAM lparam) {
  switch (message) {
    case kMediaButtonMessage: {
      switch (static_cast<MediaAction>(wparam)) {
        case MediaAction::kPlay:
          Invoke("button", Value(std::string("play")));
          break;
        case MediaAction::kPause:
          Invoke("button", Value(std::string("pause")));
          break;
        case MediaAction::kNext:
          Invoke("button", Value(std::string("next")));
          break;
        case MediaAction::kPrevious:
          Invoke("button", Value(std::string("previous")));
          break;
        case MediaAction::kStop:
          Invoke("button", Value(std::string("pause")));
          break;
        case MediaAction::kSeek:
          Invoke("seek", Value(static_cast<int64_t>(lparam)));
          break;
      }
      return 0;
    }
    case kTrayMessage:
      if (LOWORD(lparam) == WM_LBUTTONUP) {
        ShowMainWindow();
      } else if (LOWORD(lparam) == WM_RBUTTONUP) {
        ShowTrayMenu();
      }
      return 0;
    case WM_COPYDATA: {
      auto* data = reinterpret_cast<COPYDATASTRUCT*>(lparam);
      if (data && data->dwData == kLaunchCopyData) {
        std::string args(static_cast<const char*>(data->lpData),
                         data->cbData);
        ShowMainWindow();
        Invoke("launch", Value(args));
        return TRUE;
      }
      return std::nullopt;
    }
    case WM_CLOSE:
      if (fullscreen_placement_) ToggleFullscreen();
      if (close_to_tray_ && tray_added_ && !quitting_) {
        SavePlacement(window);
        ShowWindow(window, SW_HIDE);
        return 0;
      }
      SavePlacement(window);
      return std::nullopt;
    case WM_EXITSIZEMOVE:
      if (!fullscreen_placement_) SavePlacement(window);
      return std::nullopt;
    case WM_GETMINMAXINFO: {
      auto* info = reinterpret_cast<MINMAXINFO*>(lparam);
      UINT dpi = GetDpiForWindow(window);
      info->ptMinTrackSize.x = MulDiv(kMinWidth, dpi, 96);
      info->ptMinTrackSize.y = MulDiv(kMinHeight, dpi, 96);
      return 0;
    }
    case WM_DESTROY:
      SetTray(false);
      return std::nullopt;
  }
  return std::nullopt;
}

void AriaHost::SavePlacement(HWND window) {
  if (!IsWindowVisible(window)) return;
  WINDOWPLACEMENT placement = {};
  placement.length = sizeof(placement);
  if (!GetWindowPlacement(window, &placement)) return;
  auto file = PlacementFile();
  if (file.empty()) return;
  auto put = [&](const wchar_t* key, long value) {
    WritePrivateProfileStringW(L"window", key, std::to_wstring(value).c_str(),
                               file.c_str());
  };
  put(L"left", placement.rcNormalPosition.left);
  put(L"top", placement.rcNormalPosition.top);
  put(L"right", placement.rcNormalPosition.right);
  put(L"bottom", placement.rcNormalPosition.bottom);
  put(L"maximized", placement.showCmd == SW_SHOWMAXIMIZED ? 1 : 0);
}

void AriaHost::RestorePlacement(HWND window, int* show_command) {
  *show_command = SW_SHOWNORMAL;
  auto file = PlacementFile();
  if (file.empty()) return;
  if (GetPrivateProfileIntW(L"window", L"right", -1, file.c_str()) == -1) return;
  RECT rect;
  rect.left = GetPrivateProfileIntW(L"window", L"left", 0, file.c_str());
  rect.top = GetPrivateProfileIntW(L"window", L"top", 0, file.c_str());
  rect.right = GetPrivateProfileIntW(L"window", L"right", 0, file.c_str());
  rect.bottom = GetPrivateProfileIntW(L"window", L"bottom", 0, file.c_str());
  // Ignore a saved window that is no longer on any connected monitor.
  if (rect.right - rect.left < 200 || rect.bottom - rect.top < 200) return;
  if (!MonitorFromRect(&rect, MONITOR_DEFAULTTONULL)) return;
  WINDOWPLACEMENT placement = {};
  placement.length = sizeof(placement);
  placement.rcNormalPosition = rect;
  placement.showCmd = SW_HIDE;
  SetWindowPlacement(window, &placement);
  if (GetPrivateProfileIntW(L"window", L"maximized", 0, file.c_str()) == 1) {
    *show_command = SW_SHOWMAXIMIZED;
  }
}
