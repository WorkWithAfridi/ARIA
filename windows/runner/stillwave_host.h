#ifndef RUNNER_STILLWAVE_HOST_H_
#define RUNNER_STILLWAVE_HOST_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>
#include <optional>
#include <string>

#include "media_controls.h"
#include "webview_host.h"

// Identifies a command-line forward from a second instance (WM_COPYDATA).
constexpr ULONG_PTR kLaunchCopyData = 0x53574C43;  // 'SWLC'
constexpr wchar_t kWindowTitle[] = L"Stillwave";

// Windows-only integration owned by the runner: system media controls,
// tray icon and close-to-tray, window placement, a minimum size and launch
// arguments forwarded by a second instance. Dart talks to it over the
// `stillwave/desktop` channel. Nothing here runs on other platforms.
class StillwaveHost {
 public:
  StillwaveHost(HWND window, flutter::BinaryMessenger* messenger);
  ~StillwaveHost();

  // Returns a result when the message was fully handled.
  std::optional<LRESULT> HandleMessage(HWND window, UINT message,
                                       WPARAM wparam, LPARAM lparam);

  // Window placement is saved under %LOCALAPPDATA%\Stillwave\window.ini and
  // restored only when it is still on a connected monitor.
  static void RestorePlacement(HWND window, int* show_command);
  static void SavePlacement(HWND window);

 private:
  using Value = flutter::EncodableValue;
  void OnMethod(const flutter::MethodCall<Value>& call,
                std::unique_ptr<flutter::MethodResult<Value>> result);
  void SetTray(bool enabled);
  void UpdateTrayTip(const std::wstring& tip);
  void ShowTrayMenu();
  void ShowMainWindow();
  bool ToggleFullscreen();
  void Invoke(const std::string& method, Value argument);

  HWND window_;
  std::unique_ptr<flutter::MethodChannel<Value>> channel_;
  std::unique_ptr<MediaControls> media_;
  std::unique_ptr<WebViewHost> webview_;
  bool tray_added_ = false;
  bool close_to_tray_ = false;
  bool quitting_ = false;
  std::optional<WINDOWPLACEMENT> fullscreen_placement_;
  LONG_PTR window_style_ = 0;
  std::wstring tip_ = L"Stillwave";
};

#endif  // RUNNER_STILLWAVE_HOST_H_
