#include "wns_channel_plugin.h"

#include <flutter/standard_method_codec.h>
#include <roapi.h>

#include <string>
#include <string_view>

#include "../wns/bridge.h"
#include "desktop_notifications.h"

namespace {
PulseWnsRunFunction LoadWns() {
  if (!DesktopNotifications::IsPackaged()) return nullptr;
  // Resolve only within our signed MSIX package graph. Retain the module for
  // the process lifetime, including late WinRT cancellation callbacks.
  static HMODULE dll = LoadPackagedLibrary(L"wns\\PulseWns.dll", 0);
  return dll ? reinterpret_cast<PulseWnsRunFunction>(
                   GetProcAddress(dll, "PulseWnsRun"))
             : nullptr;
}
}  // namespace

struct WnsChannelPlugin::Host : PulseWnsHost {
  explicit Host(HWND hwnd) : PulseWnsHost{} {
    window = hwnd;
    work = CreateEventW(nullptr, FALSE, FALSE, nullptr);
    stop = CreateEventW(nullptr, TRUE, FALSE, nullptr);
  }
  ~Host() {
    if (work) CloseHandle(work);
    if (stop) CloseHandle(stop);
  }
};

bool WnsChannelPlugin::IsBackgroundActivation(const wchar_t* arguments) {
  return arguments &&
         std::wstring_view(arguments).find(
             L"----WindowsAppRuntimePushServer:") == 0 &&
         DesktopNotifications::IsPackaged();
}

int WnsChannelPlugin::RunBackground() {
  auto run = LoadWns();
  return run && SUCCEEDED(run(nullptr)) ? EXIT_SUCCESS : EXIT_FAILURE;
}

WnsChannelPlugin::WnsChannelPlugin(HWND window, flutter::FlutterEngine* engine)
    : channel_(engine->messenger(), "com.teploservice/wns",
               &flutter::StandardMethodCodec::GetInstance()) {
  if (auto run = LoadWns()) {
    auto host = std::make_shared<Host>(window);
    if (host->work && host->stop) {
      try {
        worker_ = std::thread([host, run]() {
          if (SUCCEEDED(RoInitialize(RO_INIT_MULTITHREADED))) {
            run(host.get());
            RoUninitialize();
          }
          SetEvent(host->stop);
          PostMessageW(host->window, kPulseWnsReply, 0, 0);
        });
        host_ = host;
      } catch (...) {
        // The socket path continues to work without a runtime worker.
      }
    }
  }
  channel_.SetMethodCallHandler([this](const auto& call, auto result) {
    const bool revoke = call.method_name() == "unregisterWns";
    if (!revoke && call.method_name() != "getWnsChannelUri") {
      result->NotImplemented();
      return;
    }
    pending_.push_back({revoke, std::move(result)});
    if (pending_.size() == 1) SendNext();
  });
}

WnsChannelPlugin::~WnsChannelPlugin() {
  channel_.SetMethodCallHandler(nullptr);
  if (host_) {
    SetEvent(host_->stop);
    // Never block the installer on an unresponsive system service. The
    // worker holds only the bridge buffer, never a Flutter object.
    if (WaitForSingleObject(worker_.native_handle(), 1000) == WAIT_OBJECT_0) {
      worker_.join();
    } else {
      worker_.detach();
    }
  }
  while (!pending_.empty()) Complete(false);
}

void WnsChannelPlugin::SendNext() {
  if (!host_ || WaitForSingleObject(host_->stop, 0) != WAIT_TIMEOUT) {
    while (!pending_.empty()) Complete(false);
    return;
  }
  // Serialize registration and sign-out so an older request cannot finish
  // after revocation or after another profile has obtained its channel.
  host_->revoke = pending_.front().revoke;
  SetEvent(host_->work);
}

void WnsChannelPlugin::Complete(bool success) {
  auto request = std::move(pending_.front());
  pending_.pop_front();
  if (request.revoke) {
    request.result->Success(flutter::EncodableValue(success));
  } else if (success && host_->uri[0]) {
    request.result->Success(flutter::EncodableValue(std::string(host_->uri)));
    SecureZeroMemory(host_->uri, sizeof(host_->uri));
  } else if (DesktopNotifications::IsPackaged()) {
    // Only the unpackaged EXE uses a permanent socket-only registration.
    request.result->Error("WNS_UNAVAILABLE");
  } else {
    request.result->Success();
  }
}

bool WnsChannelPlugin::HandleMessage(UINT message) {
  if (message != kPulseWnsReply) return false;
  if (!host_ || pending_.empty()) return true;
  if (InterlockedExchange(&host_->completed, 0)) {
    Complete(SUCCEEDED(host_->status));
    if (!pending_.empty()) SendNext();
  } else if (WaitForSingleObject(host_->stop, 0) == WAIT_OBJECT_0) {
    while (!pending_.empty()) Complete(false);
  }
  return true;
}
