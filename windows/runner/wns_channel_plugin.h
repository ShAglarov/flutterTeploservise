#ifndef RUNNER_WNS_CHANNEL_PLUGIN_H_
#define RUNNER_WNS_CHANNEL_PLUGIN_H_

#include <flutter/encodable_value.h>
#include <flutter/flutter_engine.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <deque>
#include <memory>
#include <thread>

class WnsChannelPlugin final {
 public:
  static bool IsBackgroundActivation(const wchar_t* arguments);
  static int RunBackground();

  WnsChannelPlugin(HWND window, flutter::FlutterEngine* engine);
  ~WnsChannelPlugin();
  bool HandleMessage(UINT message);

 private:
  struct Host;
  struct Request {
    bool revoke;
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result;
  };
  void SendNext();
  void Complete(bool success);
  flutter::MethodChannel<flutter::EncodableValue> channel_;
  std::deque<Request> pending_;
  std::shared_ptr<Host> host_;
  std::thread worker_;
};

#endif  // RUNNER_WNS_CHANNEL_PLUGIN_H_
