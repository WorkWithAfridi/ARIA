#include "file_dialogs.h"

#include <shobjidl.h>
#include <shlobj.h>

#include <winrt/base.h>

#include <stdexcept>
#include <string>

namespace {

std::optional<std::wstring> Run(HWND owner, bool save,
                                const std::wstring& suggested_name) {
  try {
    auto dialog = save ? winrt::create_instance<IFileDialog>(CLSID_FileSaveDialog)
                       : winrt::create_instance<IFileDialog>(CLSID_FileOpenDialog);
    DWORD options = 0;
    winrt::check_hresult(dialog->GetOptions(&options));
    options |= FOS_FORCEFILESYSTEM | FOS_PATHMUSTEXIST;
    options |= save ? FOS_OVERWRITEPROMPT : FOS_FILEMUSTEXIST;
    winrt::check_hresult(dialog->SetOptions(options));
    const COMDLG_FILTERSPEC filters[] = {
        {L"Stillwave backup (*.json)", L"*.json"},
        {L"All files", L"*.*"},
    };
    winrt::check_hresult(dialog->SetFileTypes(2, filters));
    winrt::check_hresult(dialog->SetDefaultExtension(L"json"));
    if (save && !suggested_name.empty()) {
      winrt::check_hresult(dialog->SetFileName(suggested_name.c_str()));
    }
    HRESULT shown = dialog->Show(owner);
    if (shown == HRESULT_FROM_WIN32(ERROR_CANCELLED)) return std::nullopt;
    winrt::check_hresult(shown);
    winrt::com_ptr<IShellItem> item;
    winrt::check_hresult(dialog->GetResult(item.put()));
    PWSTR path = nullptr;
    winrt::check_hresult(item->GetDisplayName(SIGDN_FILESYSPATH, &path));
    std::wstring result(path);
    CoTaskMemFree(path);
    return result;
  } catch (const winrt::hresult_error& error) {
    throw std::runtime_error("file dialog failed: 0x" +
                             std::to_string(static_cast<uint32_t>(error.code())));
  }
}

}  // namespace

std::optional<std::wstring> PickSavePath(HWND owner,
                                         const std::wstring& suggested_name) {
  return Run(owner, true, suggested_name);
}

std::optional<std::wstring> PickOpenPath(HWND owner) {
  return Run(owner, false, L"");
}
