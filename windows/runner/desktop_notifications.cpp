#include "desktop_notifications.h"

#include <appmodel.h>
#include <flutter/standard_method_codec.h>
#include <mmsystem.h>
#include <shellapi.h>
#include <shobjidl.h>
#include <winrt/Windows.Data.Xml.Dom.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.UI.Notifications.h>

#include <algorithm>
#include <cstdio>
#include <string>

#include "../wns/bridge.h"
#include "resource.h"

namespace {
using flutter::EncodableMap;
using flutter::EncodableValue;
using winrt::Windows::Data::Xml::Dom::XmlDocument;
using namespace winrt::Windows::UI::Notifications;

// Keep in sync with the Start menu shortcut in installer.iss.
constexpr wchar_t kDesktopId[] = L"ShAglarov.Pulse.Desktop";
constexpr wchar_t kGroup[] = L"PulseDesktop";
constexpr UINT kToastEvent = WM_APP + 0x310;
constexpr UINT kTrayEvent = WM_APP + 0x311;
constexpr size_t kMaxToasts = 128;

std::string HResultCode(HRESULT code) {
  char text[11]{};
  std::snprintf(text, sizeof(text), "0x%08X", static_cast<unsigned int>(code));
  return text;
}

bool CanShow(const ToastNotifier& notifier, bool packaged, std::string& reason) {
  NotificationSetting setting;
  try {
    setting = notifier.Setting();
  } catch (const winrt::hresult_error& error) {
    // On Win32 the settings lookup may fail before Shell has indexed the
    // shortcut. Show still enforces the user's settings and group policy.
    if (packaged || static_cast<HRESULT>(error.code()) == E_ACCESSDENIED) throw;
    return true;
  }
  switch (setting) {
    case NotificationSetting::Enabled:
      return true;
    case NotificationSetting::DisabledForApplication:
      reason = "disabled_app";
      break;
    case NotificationSetting::DisabledForUser:
      reason = "disabled_user";
      break;
    case NotificationSetting::DisabledByGroupPolicy:
      reason = "disabled_policy";
      break;
    case NotificationSetting::DisabledByManifest:
      reason = "disabled_manifest";
      break;
    default:
      reason = "unavailable";
      break;
  }
  return false;
}

template <typename T>
const T* Field(const EncodableMap& args, const char* name) {
  const auto it = args.find(EncodableValue(name));
  return it == args.end() ? nullptr : std::get_if<T>(&it->second);
}

winrt::hstring DisplayText(std::string text) {
  // XML 1.0 disallows most control characters even in a text node.
  std::replace_if(
      text.begin(), text.end(),
      [](unsigned char ch) {
        return ch < 0x20 && ch != '\n' && ch != '\r' && ch != '\t';
      },
      ' ');
  return winrt::to_hstring(text);
}

NOTIFYICONDATAW TrayIcon(HWND window) {
  NOTIFYICONDATAW icon{};
  icon.cbSize = sizeof(icon);
  icon.hWnd = window;
  icon.uID = 1;
  return icon;
}
}  // namespace

// WinRT callbacks may run after logout or window teardown. Pass only scalar
// values back to the UI thread, never a pointer to a channel, toast or window
// object. Clearing the map invalidates even events already in the queue.
struct DesktopNotifications::Toast {
  const std::string id;
  ToastNotification notification;
  winrt::event_token activated{};
  winrt::event_token failed{};

  Toast(const std::string& tag, const XmlDocument& xml)
      : id(tag), notification(xml) {}

  ~Toast() {
    if (activated.value) notification.Activated(activated);
    if (failed.value) notification.Failed(failed);
  }
};

bool DesktopNotifications::IsPackaged() {
  UINT32 length = 0;
  return GetCurrentPackageFullName(&length, nullptr) ==
         ERROR_INSUFFICIENT_BUFFER;
}

void DesktopNotifications::ConfigureIdentity() {
  if (!IsPackaged()) {
    SetCurrentProcessExplicitAppUserModelID(kDesktopId);
  }
}

DesktopNotifications::DesktopNotifications(HWND window,
                                           flutter::FlutterEngine* engine)
    : window_(window),
      channel_(engine->messenger(), "com.teploservice/desktop_notifications",
               &flutter::StandardMethodCodec::GetInstance()) {
  channel_.SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() == "clear") {
      Clear();
      result->Success();
      return;
    }
    const auto* args = call.arguments()
                           ? std::get_if<EncodableMap>(call.arguments())
                           : nullptr;
    bool success = false;
    if (call.method_name() == "show") {
      std::string reason = "unavailable";
      try {
        success = args && Show(*args, reason);
      } catch (const winrt::hresult_error& error) {
        reason = HResultCode(static_cast<HRESULT>(error.code()));
      } catch (...) {
        // Never forward message contents or OS error strings to the client.
      }
      if (!success) {
        result->Error("WINDOWS_NOTIFICATION", reason);
        return;
      }
    } else if (call.method_name() == "playSound") {
      // Only for the in-app banner. Background toasts use Windows audio.
      success = PlaySoundW(L"Notification.Default", nullptr,
                           SND_ALIAS | SND_ASYNC | SND_SYSTEM | SND_NODEFAULT) != FALSE;
    } else if (call.method_name() == "setTray") {
      const auto* enabled = args ? Field<bool>(*args, "enabled") : nullptr;
      success = enabled && SetTray(*enabled);
    } else {
      result->NotImplemented();
      return;
    }
    result->Success(EncodableValue(success));
  });
}

DesktopNotifications::~DesktopNotifications() {
  channel_.SetMethodCallHandler(nullptr);
  hidden_in_tray_ = false;
  SetTray(false);
  Clear();
}

bool DesktopNotifications::Show(const EncodableMap& args, std::string& reason) {
  const auto* id = Field<std::string>(args, "id");
  const auto* title = Field<std::string>(args, "title");
  const auto* body = Field<std::string>(args, "body");
  if (!id || id->empty() || id->size() > 16 || !title || !body ||
      !std::all_of(id->begin(), id->end(),
                   [](unsigned char c) { return c >= 0x21 && c <= 0x7e; })) {
    return false;
  }

  const bool packaged = IsPackaged();
  auto notifier =
      packaged ? ToastNotificationManager::CreateToastNotifier()
               : ToastNotificationManager::CreateToastNotifier(kDesktopId);
  if (!CanShow(notifier, packaged, reason)) return false;

  XmlDocument xml;
  const auto* silent = Field<bool>(args, "silent");
  xml.LoadXml(L"<toast><visual><binding template=\"ToastGeneric\">"
              L"<text/><text/></binding></visual><audio/></toast>");
  const auto audio = xml.GetElementsByTagName(L"audio").Item(0)
                         .as<winrt::Windows::Data::Xml::Dom::XmlElement>();
  if (silent && *silent) {
    audio.SetAttribute(L"silent", L"true");
  } else {
    audio.SetAttribute(L"src", L"ms-winsoundevent:Notification.Default");
  }
  const auto lines = xml.GetElementsByTagName(L"text");
  lines.Item(0).InnerText(DisplayText(*title));
  lines.Item(1).InnerText(DisplayText(*body));

  const WPARAM serial = ++next_serial_;
  if (packaged) {
    xml.DocumentElement().SetAttribute(L"launch",
                                       L"pulse:" + std::to_wstring(serial));
  }
  auto toast = std::make_unique<Toast>(*id, xml);
  toast->notification.Tag(winrt::to_hstring(*id));
  toast->notification.Group(kGroup);
  toast->activated = toast->notification.Activated(
      [window = window_, serial](const auto&, const auto&) noexcept {
        PostMessageW(window, kToastEvent, serial, 1);
      });
  toast->failed = toast->notification.Failed(
      [window = window_, serial](const auto&, const auto&) noexcept {
        PostMessageW(window, kToastEvent, serial, 0);
      });
  notifier.Show(toast->notification);

  // Keep the handlers alive for clicks after the banner has timed out.
  for (auto it = toasts_.begin(); it != toasts_.end(); ++it) {
    if (it->second->id == *id) {
      toasts_.erase(it);
      break;
    }
  }
  if (toasts_.size() >= kMaxToasts) toasts_.erase(toasts_.begin());
  toasts_.emplace(serial, std::move(toast));
  return true;
}

void DesktopNotifications::Clear() noexcept {
  toasts_.clear();
  try {
    auto history = ToastNotificationManager::History();
    if (IsPackaged()) {
      history.RemoveGroup(kGroup);
    } else {
      history.RemoveGroup(kGroup, kDesktopId);
    }
  } catch (...) {
    // History is best effort. All local click handlers are already detached.
  }
}

void DesktopNotifications::OnToastEvent(WPARAM serial, bool activated) {
  const auto it = toasts_.find(serial);
  if (it == toasts_.end()) return;
  auto id = std::make_unique<EncodableValue>(it->second->id);
  toasts_.erase(it);
  if (activated) OpenWindow();
  channel_.InvokeMethod(activated ? "activated" : "failed", std::move(id));
}

bool DesktopNotifications::SetTray(bool enabled) {
  auto icon = TrayIcon(window_);
  if (!enabled) {
    if (tray_enabled_) Shell_NotifyIconW(NIM_DELETE, &icon);
    tray_enabled_ = false;
    if (hidden_in_tray_) OpenWindow();
    return true;
  }
  if (tray_enabled_) return true;
  if (!taskbar_created_) return false;
  icon.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP | NIF_SHOWTIP;
  icon.uCallbackMessage = kTrayEvent;
  icon.hIcon =
      LoadIconW(GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON));
  wcscpy_s(icon.szTip, L"Pulse");
  if (!icon.hIcon || !Shell_NotifyIconW(NIM_ADD, &icon)) return false;
  icon.uVersion = NOTIFYICON_VERSION_4;
  if (!Shell_NotifyIconW(NIM_SETVERSION, &icon)) {
    Shell_NotifyIconW(NIM_DELETE, &icon);
    return false;
  }
  tray_enabled_ = true;
  return true;
}

void DesktopNotifications::OpenWindow() {
  hidden_in_tray_ = false;
  ShowWindow(window_, IsIconic(window_) ? SW_RESTORE : SW_SHOW);
  SetForegroundWindow(window_);
}

void DesktopNotifications::TrayMenu() {
  // TrackPopupMenu runs a nested message loop. A shutdown in that loop may
  // already have destroyed this handler when it returns.
  const HWND window = window_;
  HMENU menu = CreatePopupMenu();
  if (!menu) return;
  AppendMenuW(menu, MF_STRING, 1, L"Открыть Pulse");
  AppendMenuW(menu, MF_STRING, 2, L"Выход");
  POINT cursor{};
  GetCursorPos(&cursor);
  SetForegroundWindow(window);
  const auto command =
      TrackPopupMenu(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON | TPM_NONOTIFY,
                     cursor.x, cursor.y, 0, window, nullptr);
  DestroyMenu(menu);
  PostMessageW(window, WM_NULL, 0, 0);
  if (command == 1) PostMessageW(window, kTrayEvent, 0, NIN_SELECT);
  if (command == 2) PostMessageW(window, WM_CLOSE, 0, 0);
}

bool DesktopNotifications::HandleMessage(UINT message, WPARAM wparam,
                                         LPARAM lparam) noexcept {
  if (message == kPulseWnsClick) {
    if (wparam) {
      OnToastEvent(wparam, true);
    } else {
      OpenWindow();
    }
    return true;
  }
  if (message == kToastEvent) {
    OnToastEvent(wparam, lparam != 0);
    return true;
  }
  if (!tray_enabled_) return false;
  if (message == taskbar_created_) {
    // Explorer restarted. Never leave Pulse hidden without a working icon.
    tray_enabled_ = false;
    if (!SetTray(true) && hidden_in_tray_) OpenWindow();
  } else if (message == kTrayEvent) {
    switch (LOWORD(lparam)) {
      case NIN_SELECT:
      case NIN_KEYSELECT:
        OpenWindow();
        break;
      case WM_CONTEXTMENU:
        TrayMenu();
        break;
    }
    return true;
  } else if (message == WM_SYSCOMMAND && (wparam & 0xfff0) == SC_CLOSE) {
    // Only the user's X / Alt+F4. Leave WM_CLOSE, WM_QUERYENDSESSION and
    // WM_ENDSESSION to Flutter and Windows for Exit and installer updates.
    hidden_in_tray_ = true;
    ShowWindow(window_, SW_HIDE);
    return true;
  }
  return false;
}
