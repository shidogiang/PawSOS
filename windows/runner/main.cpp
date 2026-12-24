#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <algorithm>
#include <cwctype>
#include <string>

#include "flutter_window.h"
#include "utils.h"

namespace {

std::wstring ResolveWindowTitle() {
  wchar_t module_path[MAX_PATH] = {0};
  const DWORD length =
      ::GetModuleFileNameW(nullptr, module_path, static_cast<DWORD>(MAX_PATH));
  if (length > 0 && length < static_cast<DWORD>(MAX_PATH)) {
    std::wstring path_lower(module_path, length);
    std::transform(
        path_lower.begin(), path_lower.end(), path_lower.begin(),
        [](wchar_t ch) {
          return static_cast<wchar_t>(std::towlower(static_cast<wint_t>(ch)));
        });
    const size_t slash_pos = path_lower.find_last_of(L"\\/");
    const std::wstring exe_name =
        (slash_pos == std::wstring::npos) ? path_lower
                                          : path_lower.substr(slash_pos + 1);
    if (exe_name.find(L"admin") != std::wstring::npos) {
      return L"Paws SOS Admin";
    }
  }
  return L"Paws SOS";
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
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
  const std::wstring window_title = ResolveWindowTitle();
  if (!window.Create(window_title, origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
