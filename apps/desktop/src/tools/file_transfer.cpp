#include "file_transfer.h"

#include <cstdlib>
#ifdef _WIN32
#include <windows.h>
#include <shlobj.h>
#endif
#include "rd_log.h"
#if defined(__OHOS__)
#include "platform/path_backend.h"
#endif

namespace crossdesk {

FileReceiver::FileReceiver() : FileReceiver(GetDefaultDesktopPath()) {}

FileReceiver::FileReceiver(const std::filesystem::path& output_dir)
    : output_dir_(output_dir), session_(
          [this](const char*, const char* data, size_t size) {
            FileTransferAck ack{};
            return on_send_ack_ && DecodeFileTransferAck(data, size, &ack)
                ? on_send_ack_(ack) : 0;
          }, {}, {false, false, 0, true}, [this](const file_transfer::ReceiveState& progress) {
            if (on_receive_progress_) on_receive_progress_(progress);
          }) {
  session_.SetDirectory(output_dir);
}

std::filesystem::path FileReceiver::GetDefaultDesktopPath() {
#if defined(__OHOS__)
  // Harmony has no process HOME/Desktop. Use writable application storage
  // until the user selects and authorizes a public directory in settings.
  const auto desktop_path = platform::GetCachePath("CrossDesk") / "Received Files";
#else
#ifdef _WIN32
  // Use the shell-known Desktop folder. On managed machines Desktop is often
  // redirected to OneDrive, while %USERPROFILE%\Desktop may not exist or may
  // point at the wrong location, making received files impossible to find.
  PWSTR known_desktop = nullptr;
  std::filesystem::path desktop_path;
  if (SUCCEEDED(SHGetKnownFolderPath(FOLDERID_Desktop, 0, nullptr, &known_desktop)) &&
      known_desktop != nullptr) {
    desktop_path = std::filesystem::path(known_desktop);
    CoTaskMemFree(known_desktop);
  } else {
    const wchar_t* home_env = _wgetenv(L"USERPROFILE");
    if (!home_env) {
      return std::filesystem::path{};
    }
    desktop_path = std::filesystem::path(home_env) / "Desktop";
  }
#else
  const char* home_env = std::getenv("HOME");
  if (!home_env) {
    return std::filesystem::path{};
  }
  std::filesystem::path desktop_path =
      std::filesystem::path(home_env) / "Desktop";
#endif

  std::error_code ec;
  std::filesystem::create_directories(desktop_path, ec);
  if (ec) {
    LOG_ERROR("FileReceiver: failed to create desktop directory: {}",
              ec.message().c_str());
  }

  return desktop_path;
}

}  // namespace crossdesk
