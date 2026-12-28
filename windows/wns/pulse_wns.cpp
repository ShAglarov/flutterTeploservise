#include "bridge.h"

// Built only for MSIX. The framework is resolved from the package graph.
#include <winrt/Microsoft.Windows.AppLifecycle.h>
#include <winrt/Microsoft.Windows.AppNotifications.h>
#include <winrt/Microsoft.Windows.ApplicationModel.WindowsAppRuntime.h>
#include <winrt/Microsoft.Windows.PushNotifications.h>
#include <winrt/Windows.ApplicationModel.Background.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Foundation.Metadata.h>
#include <winrt/Windows.Foundation.h>

#include <cstring>
#include <memory>
#include <string>
#include <string_view>

namespace {
using namespace winrt::Microsoft::Windows::AppLifecycle;
using namespace winrt::Microsoft::Windows::AppNotifications;
using namespace winrt::Microsoft::Windows::ApplicationModel::WindowsAppRuntime;
using namespace winrt::Microsoft::Windows::PushNotifications;
using winrt::Windows::Foundation::AsyncStatus;
using winrt::Windows::Foundation::Metadata::ApiInformation;

// Managed service principal Object ID. The client ID belongs only in the
// push COM class registration in AppxManifest.xml.
constexpr winrt::guid kRemoteId{"c282656a-2c77-4cbc-8f83-e68c4e0e0ab5"};

void EnsurePushSupport() {
  // Older systems rely on the Main / Singleton runtime packages.
  if (!ApiInformation::IsMethodPresent(
          L"Windows.ApplicationModel.Background.BackgroundTaskBuilder",
          L"SetTaskEntryPointClsid") &&
      DeploymentManager::GetStatus().Status() != DeploymentStatus::Ok) {
    DeploymentInitializeOptions options;
    options.OnErrorShowUI(false);
    if (DeploymentManager::Initialize(options).Status() !=
        DeploymentStatus::Ok) {
      winrt::throw_hresult(E_FAIL);
    }
  }
  if (!PushNotificationManager::IsSupported()) winrt::throw_hresult(E_NOTIMPL);
}

void OnClick(HWND window, const AppNotificationActivatedEventArgs& args) {
  const auto raw = args.Argument();
  std::wstring_view value{raw};
  if (value == L"pulse" || value.empty()) {
    // Cloud notifications intentionally open only the current Pulse session.
    PostMessageW(window, kPulseWnsClick, 0, 0);
    return;
  }
  // Local toasts carry a transient ticket. Never interpret incoming text
  // as a URL, an incident id, a command line or navigation instructions.
  if (!value.starts_with(L"pulse:")) return;
  value.remove_prefix(6);
  if (value.empty() || value.size() > 19) return;
  WPARAM serial = 0;
  for (const wchar_t c : value) {
    if (c < L'0' || c > L'9') return;
    serial = serial * 10 + static_cast<WPARAM>(c - L'0');
  }
  if (serial) PostMessageW(window, kPulseWnsClick, serial, 0);
}

// Own both managers on one MTA for the entire Flutter session. The Windows
// app notification service renders wns/toast itself even without this process.
class Session {
 public:
  void RegisterClicks(HWND window) {
    if (!AppNotificationManager::IsSupported()) return;
    clicks_ = AppNotificationManager::Default();
    token_ = clicks_.NotificationInvoked(
        [window](const auto&, const AppNotificationActivatedEventArgs& args) {
          OnClick(window, args);
        });
    clicks_.Register();
    // Register before reading activation arguments. Some SDK versions
    // deliver the first COM invocation here and subsequent ones via the event.
    auto activation = AppInstance::GetCurrent().GetActivatedEventArgs();
    if (activation.Kind() == ExtendedActivationKind::AppNotification) {
      OnClick(window,
              activation.Data().as<AppNotificationActivatedEventArgs>());
    }
  }

  void Request(PulseWnsHost& host) {
    if (!push_) {
      EnsurePushSupport();
      auto manager = PushNotificationManager::Default();
      manager.Register();
      push_ = manager;
    }
    if (host.revoke) {
      // Only an explicit sign-out revokes the channel. Closing the window
      // must preserve remote delivery and the background trigger.
      auto manager = push_;
      push_ = nullptr;
      manager.UnregisterAll();
      channel_ = nullptr;
      return;
    }
    auto done = std::make_shared<winrt::handle>(
        winrt::check_pointer(CreateEventW(nullptr, TRUE, FALSE, nullptr)));
    auto request = push_.CreateChannelAsync(kRemoteId);
    request.Completed(
        [done](const auto&, AsyncStatus) noexcept { SetEvent(done->get()); });
    HANDLE handles[] = {host.stop, done->get()};
    // The SDK may otherwise retry for fifteen minutes. Let Pulse use the
    // authenticated WebSocket immediately on timeout or network failure.
    if (WaitForMultipleObjects(2, handles, FALSE, 10000) != WAIT_OBJECT_0 + 1) {
      request.Cancel();
      winrt::throw_hresult(HRESULT_FROM_WIN32(ERROR_TIMEOUT));
    }
    auto result = request.GetResults();
    if (result.Status() != PushNotificationChannelStatus::CompletedSuccess) {
      winrt::check_hresult(result.ExtendedError());
      winrt::throw_hresult(E_FAIL);
    }
    channel_ = result.Channel();
    auto uri = channel_.Uri();
    if (uri.SchemeName() != L"https") winrt::throw_hresult(E_INVALIDARG);
    // The WNS query is opaque. Avoid normalizing its escaped token.
    const auto text = winrt::to_string(uri.RawUri());
    if (text.empty() || text.size() >= sizeof(host.uri)) {
      winrt::throw_hresult(E_INVALIDARG);
    }
    std::memcpy(host.uri, text.c_str(), text.size() + 1);
  }

  ~Session() {
    try {
      if (push_) push_.Unregister();
    } catch (...) {
    }
    if (clicks_) {
      clicks_.NotificationInvoked(token_);
      try {
        clicks_.Unregister();
      } catch (...) {
      }
    }
  }

 private:
  PushNotificationManager push_{nullptr};
  PushNotificationChannel channel_{nullptr};
  AppNotificationManager clicks_{nullptr};
  winrt::event_token token_{};
};

void Run(PulseWnsHost& host) {
  Session session;
  try {
    session.RegisterClicks(host.window);
  } catch (...) {
    // Cloud registration is independent of foreground click registration.
  }
  HANDLE handles[] = {host.stop, host.work};
  while (WaitForMultipleObjects(2, handles, FALSE, INFINITE) ==
         WAIT_OBJECT_0 + 1) {
    host.uri[0] = '\0';
    try {
      session.Request(host);
      host.status = S_OK;
    } catch (...) {
      host.status = winrt::to_hresult();
    }
    InterlockedExchange(&host.completed, 1);
    PostMessageW(host.window, kPulseWnsReply, 0, 0);
  }
}

void BackgroundActivation() {
  // COM may also launch the app for a raw push. Pulse never treats raw
  // network bytes as a toast or opens a user session on a background wake.
  EnsurePushSupport();
  auto manager = PushNotificationManager::Default();
  manager.Register();
  auto activation = AppInstance::GetCurrent().GetActivatedEventArgs();
  if (activation.Kind() == ExtendedActivationKind::Push) {
    auto args = activation.Data().as<PushNotificationReceivedEventArgs>();
    args.GetDeferral().Complete();
  }
  manager.Unregister();
}
}  // namespace

extern "C" __declspec(dllexport) HRESULT WINAPI
PulseWnsRun(PulseWnsHost* host) noexcept {
  try {
    if (host) {
      Run(*host);
    } else {
      BackgroundActivation();
    }
    return S_OK;
  } catch (...) {
    return winrt::to_hresult();
  }
}
