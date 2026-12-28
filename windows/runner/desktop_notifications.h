#ifndef RUNNER_DESKTOP_NOTIFICATIONS_H_
#define RUNNER_DESKTOP_NOTIFICATIONS_H_

#include <flutter/encodable_value.h>
#include <flutter/flutter_engine.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <map>
#include <memory>
#include <string>

class DesktopNotifications final {
 public:
  static bool IsPackaged();
  static void ConfigureIdentity();

  DesktopNotifications(HWND window, flutter::FlutterEngine* engine);
  ~DesktopNotifications();
  bool HandleMessage(UINT message, WPARAM wparam, LPARAM lparam) noexcept;

 private:
  struct Toast;
  bool Show(const flutter::EncodableMap& args, std::string& reason);
  void Clear() noexcept;
  void OnToastEvent(WPARAM serial, bool activated);
  bool SetTray(bool enabled);
  void OpenWindow();
  void TrayMenu();

  const HWND window_;
  const UINT taskbar_created_ = RegisterWindowMessageW(L"TaskbarCreated");
  flutter::MethodChannel<flutter::EncodableValue> channel_;
  std::map<WPARAM, std::unique_ptr<Toast>> toasts_;
  WPARAM next_serial_ = 0;
  bool tray_enabled_ = false;
  bool hidden_in_tray_ = false;
};

#endif  // RUNNER_DESKTOP_NOTIFICATIONS_H_
