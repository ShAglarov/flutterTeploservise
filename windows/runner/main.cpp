#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>
#include <roapi.h>

#include "desktop_notifications.h"
#include "flutter_window.h"
#include "utils.h"
#include "wns_channel_plugin.h"

static int RunPulse() {
  DesktopNotifications::ConfigureIdentity();
  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"Pulse", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  return EXIT_SUCCESS;
}

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // One STA for COM plugins, local toasts and WNS. Destroy the window and
  // release its WinRT objects before uninitializing the apartment.
  const bool background = WnsChannelPlugin::IsBackgroundActivation(command_line);
  const HRESULT initialized = ::RoInitialize(
      background ? RO_INIT_MULTITHREADED : RO_INIT_SINGLETHREADED);
  const int result = background ? WnsChannelPlugin::RunBackground() : RunPulse();
  if (SUCCEEDED(initialized)) {
    ::RoUninitialize();
  }
  return result;
}
