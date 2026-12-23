#include "jump_list.h"

#include <windows.h>

#include <propsys.h>
#include <shobjidl.h>
#include <shlobj.h>
#include <propkey.h>
#include <propvarutil.h>

#include <winrt/base.h>

#include <string>
#include <vector>

namespace {

struct Task {
  const wchar_t* title;
  const wchar_t* arguments;
  const wchar_t* description;
};

// Same flags the Dart side reads in DesktopPlatform.parseLaunchArguments.
const Task kTasks[] = {
    {L"Play your mix", L"--command=playMix", L"Start your mix"},
    {L"Shuffle liked songs", L"--command=shuffleLiked",
     L"Shuffle everything you liked"},
    {L"Search", L"--open=search", L"Search for music"},
    {L"Explore", L"--open=explore", L"Find something new"},
    {L"Downloads", L"--open=downloads", L"Songs saved to this PC"},
};

winrt::com_ptr<IShellLinkW> MakeLink(const std::wstring& exe, const Task& task) {
  auto link = winrt::create_instance<IShellLinkW>(CLSID_ShellLink);
  winrt::check_hresult(link->SetPath(exe.c_str()));
  winrt::check_hresult(link->SetArguments(task.arguments));
  winrt::check_hresult(link->SetIconLocation(exe.c_str(), 0));
  winrt::check_hresult(link->SetDescription(task.description));
  auto store = link.as<IPropertyStore>();
  PROPVARIANT title;
  winrt::check_hresult(InitPropVariantFromString(task.title, &title));
  HRESULT hr = store->SetValue(PKEY_Title, title);
  PropVariantClear(&title);
  winrt::check_hresult(hr);
  winrt::check_hresult(store->Commit());
  return link;
}

}  // namespace

bool BuildJumpList() {
  try {
    wchar_t path[MAX_PATH];
    DWORD length = GetModuleFileNameW(nullptr, path, MAX_PATH);
    if (length == 0 || length >= MAX_PATH) return false;
    const std::wstring exe(path, length);

    auto list = winrt::create_instance<ICustomDestinationList>(
        CLSID_DestinationList);
    UINT min_slots = 0;
    winrt::com_ptr<IObjectArray> removed;
    winrt::check_hresult(
        list->BeginList(&min_slots, IID_PPV_ARGS(removed.put())));

    auto tasks = winrt::create_instance<IObjectCollection>(
        CLSID_EnumerableObjectCollection);
    for (const auto& task : kTasks) {
      winrt::check_hresult(tasks->AddObject(MakeLink(exe, task).get()));
    }
    winrt::check_hresult(list->AddUserTasks(tasks.as<IObjectArray>().get()));
    winrt::check_hresult(list->CommitList());
    return true;
  } catch (const winrt::hresult_error&) {
    return false;
  }
}

void ClearJumpList() {
  try {
    auto list = winrt::create_instance<ICustomDestinationList>(
        CLSID_DestinationList);
    winrt::check_hresult(list->DeleteList(nullptr));
  } catch (const winrt::hresult_error&) {
  }
}
