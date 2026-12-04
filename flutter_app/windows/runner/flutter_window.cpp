#include "flutter_window.h"

#include <optional>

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

  window_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "com.falix.river_boat_controller/window",
          &flutter::StandardMethodCodec::GetInstance());
  window_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "enterMainMode") {
          this->TransitionToMainWindow(Win32Window::Size(1280, 760));
          result->Success(flutter::EncodableValue(true));
        } else {
          result->NotImplemented();
        }
      });

  serial_bridge_.SetNotifyHwnd(GetHandle());
  serial_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "com.falix.river_boat_controller/serial",
          &flutter::StandardMethodCodec::GetInstance());
  serial_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "serialOpen") {
          const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
          std::string port;
          int baud = 115200;
          if (args) {
            auto p_it = args->find(flutter::EncodableValue("port"));
            if (p_it != args->end()) {
              if (const auto* s = std::get_if<std::string>(&p_it->second)) {
                port = *s;
              }
            }
            auto b_it = args->find(flutter::EncodableValue("baud"));
            if (b_it != args->end()) {
              if (const auto* b = std::get_if<int>(&b_it->second)) {
                baud = *b;
              }
            }
          }
          bool ok = !port.empty() && serial_bridge_.Open(port, baud);
          result->Success(flutter::EncodableValue(ok));
        } else if (call.method_name() == "serialWriteLine") {
          const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
          std::string line;
          if (args) {
            auto l_it = args->find(flutter::EncodableValue("line"));
            if (l_it != args->end()) {
              if (const auto* s = std::get_if<std::string>(&l_it->second)) {
                line = *s;
              }
            }
          }
          bool ok = serial_bridge_.WriteLine(line);
          result->Success(flutter::EncodableValue(ok));
        } else if (call.method_name() == "serialClose") {
          serial_bridge_.Close();
          result->Success(flutter::EncodableValue(true));
        } else {
          result->NotImplemented();
        }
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
  serial_bridge_.Close();
  serial_channel_.reset();
  window_channel_.reset();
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
    case kWmSerialLineMessage:
      if (serial_channel_) {
        const auto lines = serial_bridge_.DrainLines();
        for (const auto& line : lines) {
          serial_channel_->InvokeMethod(
              "onSerialLine",
              std::make_unique<flutter::EncodableValue>(line));
        }
      }
      return 0;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
