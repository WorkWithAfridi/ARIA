#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "stillwave_host.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // One window only. A second launch hands its arguments (--open=search,
  // --command=shuffleLiked) to the running one and exits.
  HANDLE instance_lock =
      ::CreateMutexW(nullptr, TRUE, L"Local\\com.workwithafridi.stillwave");
  if (instance_lock && ::GetLastError() == ERROR_ALREADY_EXISTS) {
    HWND existing = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", kWindowTitle);
    if (existing) {
      std::string joined;
      for (const auto& argument : GetCommandLineArguments()) {
        if (!joined.empty()) joined += '\n';
        joined += argument;
      }
      COPYDATASTRUCT data = {};
      data.dwData = kLaunchCopyData;
      data.cbData = static_cast<DWORD>(joined.size());
      data.lpData = joined.empty() ? nullptr : joined.data();
      ::SendMessageW(existing, WM_COPYDATA, 0, reinterpret_cast<LPARAM>(&data));
      if (::IsIconic(existing)) ::ShowWindow(existing, SW_RESTORE);
      ::SetForegroundWindow(existing);
    }
    return EXIT_SUCCESS;
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(kWindowTitle, origin, size)) {
    return EXIT_FAILURE;
  }
  int initial_show = SW_SHOWNORMAL;
  StillwaveHost::RestorePlacement(window.GetHandle(), &initial_show);
  window.SetShowCommand(initial_show);
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  if (instance_lock) ::CloseHandle(instance_lock);
  return EXIT_SUCCESS;
}
