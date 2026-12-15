#include "flutter_window.h"

#include <optional>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <shellapi.h>
#include "resource.h"

namespace {
NOTIFYICONDATAW TrayIcon(HWND window) {
  NOTIFYICONDATAW icon{};
  icon.cbSize = sizeof(icon);
  icon.hWnd = window;
  icon.uID = 1;
  icon.uFlags = NIF_ICON | NIF_TIP;
  icon.hIcon = LoadIconW(GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON));
  wcscpy_s(icon.szTip, L"Audio Translator");
  return icon;
}
}  // namespace

#include "flutter/generated_plugin_registrant.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  flutter::MethodChannel<flutter::EncodableValue>(
      flutter_controller_->engine()->messenger(), "translator/local",
      &flutter::StandardMethodCodec::GetInstance())
      .SetMethodCallHandler([this](const auto& call, auto result) {
        auto icon = TrayIcon(GetHandle());
        if (call.method_name() == "enable") {
          Shell_NotifyIconW(NIM_DELETE, &icon);
          if (!Shell_NotifyIconW(NIM_ADD, &icon)) {
            result->Error("tray", "Could not enable Windows notifications.");
            return;
          }
        } else if (call.method_name() == "disable") {
          Shell_NotifyIconW(NIM_DELETE, &icon);
        } else if (call.method_name() == "complete") {
          icon.uFlags = NIF_INFO;
          icon.dwInfoFlags = NIIF_INFO;
          wcscpy_s(icon.szInfoTitle, L"Audio Translator");
          wcscpy_s(icon.szInfo, L"A recording is ready to review.");
          if (!Shell_NotifyIconW(NIM_MODIFY, &icon)) {
            result->Error("tray", "Could not show Windows notification.");
            return;
          }
        } else if (call.method_name() != "initial") {
          result->NotImplemented();
          return;
        }
        result->Success();
      });
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  auto icon = TrayIcon(GetHandle());
  Shell_NotifyIconW(NIM_DELETE, &icon);
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
