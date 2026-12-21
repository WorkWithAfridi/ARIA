#ifndef RUNNER_FILE_DIALOGS_H_
#define RUNNER_FILE_DIALOGS_H_

#include <windows.h>

#include <optional>
#include <string>

// Common file dialogs for backup files. They return the chosen path, or
// nothing when cancelled; Dart does the reading and writing. A failure to show
// the dialog throws std::runtime_error with the HRESULT.
std::optional<std::wstring> PickSavePath(HWND owner,
                                         const std::wstring& suggested_name);
std::optional<std::wstring> PickOpenPath(HWND owner);

#endif  // RUNNER_FILE_DIALOGS_H_
