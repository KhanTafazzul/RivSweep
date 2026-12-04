#ifndef RUNNER_SERIAL_BRIDGE_H_
#define RUNNER_SERIAL_BRIDGE_H_

#include <windows.h>

#include <atomic>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

constexpr UINT kWmSerialLineMessage = WM_APP + 101;

// Thread-safe Win32 COM port reader/writer for ESP32 USB Serial telemetry & commands.
class SerialBridge {
 public:
  SerialBridge() = default;
  ~SerialBridge();

  // Associates a UI HWND so the reader thread can wake the UI thread with kWmSerialLineMessage.
  void SetNotifyHwnd(HWND hwnd);

  // Opens |port| (e.g. "COM5") at |baud| (e.g. 115200). Closes any previous handle cleanly.
  bool Open(const std::string& port, int baud);

  // Writes UTF-8 bytes + '\n' to the open port.
  bool WriteLine(const std::string& line);

  // Stops reader thread cleanly and closes the Win32 COM handle immediately.
  void Close();

  bool IsOpen() const { return handle_ != INVALID_HANDLE_VALUE; }
  std::string CurrentPort() const { return current_port_; }
  std::string LastError() const;

  // Drains pending incoming complete lines safely on the UI thread.
  std::vector<std::string> DrainLines();

 private:
  void ReaderLoop();

  HWND notify_hwnd_ = nullptr;
  HANDLE handle_ = INVALID_HANDLE_VALUE;
  std::string current_port_;
  std::string last_error_;
  std::atomic<bool> stop_requested_{false};
  std::thread reader_thread_;
  mutable std::mutex mutex_;
  std::vector<std::string> line_queue_;
};

#endif  // RUNNER_SERIAL_BRIDGE_H_
