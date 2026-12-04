#include "serial_bridge.h"

#include <utility>

SerialBridge::~SerialBridge() {
  Close();
}

void SerialBridge::SetNotifyHwnd(HWND hwnd) {
  std::lock_guard<std::mutex> lock(mutex_);
  notify_hwnd_ = hwnd;
}

std::string SerialBridge::LastError() const {
  std::lock_guard<std::mutex> lock(mutex_);
  return last_error_;
}

std::vector<std::string> SerialBridge::DrainLines() {
  std::lock_guard<std::mutex> lock(mutex_);
  std::vector<std::string> out;
  out.swap(line_queue_);
  return out;
}

bool SerialBridge::Open(const std::string& port, int baud) {
  Close();

  std::string device_path = port;
  if (device_path.rfind("\\\\.\\", 0) != 0) {
    device_path = "\\\\.\\" + port;
  }

  HANDLE h = CreateFileA(
      device_path.c_str(),
      GENERIC_READ | GENERIC_WRITE,
      0,
      nullptr,
      OPEN_EXISTING,
      FILE_ATTRIBUTE_NORMAL,
      nullptr);

  if (h == INVALID_HANDLE_VALUE) {
    DWORD err = GetLastError();
    std::lock_guard<std::mutex> lock(mutex_);
    last_error_ = "CreateFile failed (" + std::to_string(err) + ")";
    return false;
  }

  DCB dcb{};
  dcb.DCBlength = sizeof(DCB);
  if (!GetCommState(h, &dcb)) {
    DWORD err = GetLastError();
    CloseHandle(h);
    std::lock_guard<std::mutex> lock(mutex_);
    last_error_ = "GetCommState failed (" + std::to_string(err) + ")";
    return false;
  }

  dcb.BaudRate = static_cast<DWORD>(baud);
  dcb.ByteSize = 8;
  dcb.Parity = NOPARITY;
  dcb.StopBits = ONESTOPBIT;
  dcb.fBinary = TRUE;
  dcb.fParity = FALSE;
  dcb.fOutxCtsFlow = FALSE;
  dcb.fOutxDsrFlow = FALSE;
  dcb.fDtrControl = DTR_CONTROL_DISABLE;
  dcb.fRtsControl = RTS_CONTROL_DISABLE;
  dcb.fOutX = FALSE;
  dcb.fInX = FALSE;

  if (!SetCommState(h, &dcb)) {
    DWORD err = GetLastError();
    CloseHandle(h);
    std::lock_guard<std::mutex> lock(mutex_);
    last_error_ = "SetCommState failed (" + std::to_string(err) + ")";
    return false;
  }

  COMMTIMEOUTS timeouts{};
  timeouts.ReadIntervalTimeout = 20;
  timeouts.ReadTotalTimeoutConstant = 40;
  timeouts.ReadTotalTimeoutMultiplier = 0;
  timeouts.WriteTotalTimeoutConstant = 200;
  timeouts.WriteTotalTimeoutMultiplier = 0;
  SetCommTimeouts(h, &timeouts);

  PurgeComm(h, PURGE_RXCLEAR | PURGE_TXCLEAR);

  {
    std::lock_guard<std::mutex> lock(mutex_);
    handle_ = h;
    current_port_ = port;
    last_error_.clear();
    line_queue_.clear();
  }

  stop_requested_.store(false);
  reader_thread_ = std::thread(&SerialBridge::ReaderLoop, this);
  return true;
}

bool SerialBridge::WriteLine(const std::string& line) {
  HANDLE h = INVALID_HANDLE_VALUE;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    h = handle_;
  }
  if (h == INVALID_HANDLE_VALUE) {
    return false;
  }
  std::string payload = line;
  if (payload.empty() || payload.back() != '\n') {
    payload.push_back('\n');
  }
  DWORD written = 0;
  BOOL ok = WriteFile(h, payload.data(), static_cast<DWORD>(payload.size()),
                      &written, nullptr);
  return ok && written == payload.size();
}

void SerialBridge::Close() {
  stop_requested_.store(true);

  HANDLE h_to_close = INVALID_HANDLE_VALUE;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    h_to_close = handle_;
    handle_ = INVALID_HANDLE_VALUE;
    current_port_.clear();
  }

  if (h_to_close != INVALID_HANDLE_VALUE) {
    CancelIoEx(h_to_close, nullptr);
  }

  if (reader_thread_.joinable()) {
    reader_thread_.join();
  }

  if (h_to_close != INVALID_HANDLE_VALUE) {
    PurgeComm(h_to_close, PURGE_RXABORT | PURGE_TXABORT | PURGE_RXCLEAR | PURGE_TXCLEAR);
    CloseHandle(h_to_close);
  }
}

void SerialBridge::ReaderLoop() {
  std::string pending;
  char buffer[512];

  while (!stop_requested_.load()) {
    HANDLE h = INVALID_HANDLE_VALUE;
    HWND hwnd = nullptr;
    {
      std::lock_guard<std::mutex> lock(mutex_);
      h = handle_;
      hwnd = notify_hwnd_;
    }
    if (h == INVALID_HANDLE_VALUE) {
      break;
    }

    DWORD bytes_read = 0;
    BOOL ok = ReadFile(h, buffer, sizeof(buffer), &bytes_read, nullptr);
    if (!ok) {
      if (stop_requested_.load()) break;
      Sleep(15);
      continue;
    }
    if (bytes_read == 0) {
      continue;
    }

    pending.append(buffer, bytes_read);
    bool added = false;
    size_t pos = 0;
    while ((pos = pending.find('\n')) != std::string::npos) {
      std::string line = pending.substr(0, pos);
      pending.erase(0, pos + 1);
      if (!line.empty() && line.back() == '\r') {
        line.pop_back();
      }
      if (!line.empty()) {
        std::lock_guard<std::mutex> lock(mutex_);
        if (line_queue_.size() < 256) {
          line_queue_.push_back(std::move(line));
          added = true;
        }
      }
    }

    if (added && hwnd != nullptr) {
      PostMessage(hwnd, kWmSerialLineMessage, 0, 0);
    }
  }
}
