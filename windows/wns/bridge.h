#ifndef PULSE_WNS_BRIDGE_H_
#define PULSE_WNS_BRIDGE_H_

#include <windows.h>

// POD-only ABI. The MSIX DLL and Flutter runner use separate CRTs. The
// runner owns this storage and sends one request at a time through the event.
struct PulseWnsHost {
  HWND window;
  HANDLE stop;
  HANDLE work;
  BOOL revoke;
  LONG completed;
  HRESULT status;
  char uri[4096];
};

using PulseWnsRunFunction = HRESULT(WINAPI*)(PulseWnsHost*);
constexpr UINT kPulseWnsReply = WM_APP + 0x312;
constexpr UINT kPulseWnsClick = WM_APP + 0x313;

#endif  // PULSE_WNS_BRIDGE_H_
