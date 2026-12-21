#include "windows_installer.h"

#include <shellapi.h>
#include <flutter/standard_method_codec.h>

#include <cstdint>
#include <memory>
#include <string>
#include <variant>
#include <vector>

#include "utils.h"

namespace {

// Preserve the historical AppId in scripts/build_windows.ps1. Inno unescapes
// '{{' to '{', but leaves both trailing '}' characters in the registry key.
// Match the actual install directory, not elevation or the uninstaller's presence.
constexpr wchar_t kUninstallKey[] =
    L"Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\"
    L"{8C5A1F2E-7E4B-4F3A-9A1D-KIRA-COMIC-READER}}_is1";

bool IsAbsolutePath(const std::wstring& path) {
  return (path.size() >= 3 &&
          ((path[0] >= L'A' && path[0] <= L'Z') ||
           (path[0] >= L'a' && path[0] <= L'z')) &&
          path[1] == L':' && (path[2] == L'\\' || path[2] == L'/')) ||
         (path.size() > 2 && path[0] == L'\\' && path[1] == L'\\');
}

std::wstring DirectoryIdentity(const std::wstring& path, DWORD& error) {
  HANDLE directory = CreateFileW(
      path.c_str(), FILE_READ_ATTRIBUTES,
      FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, nullptr,
      OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS, nullptr);
  if (directory == INVALID_HANDLE_VALUE) {
    error = GetLastError();
    return {};
  }
  const DWORD size = GetFinalPathNameByHandleW(directory, nullptr, 0, 0);
  if (size == 0) {
    error = GetLastError();
    CloseHandle(directory);
    return {};
  }
  std::vector<wchar_t> buffer(static_cast<size_t>(size) + 1);
  const DWORD length = GetFinalPathNameByHandleW(
      directory, buffer.data(), static_cast<DWORD>(buffer.size()), 0);
  error = length == 0 ? GetLastError() : ERROR_SUCCESS;
  CloseHandle(directory);
  if (length == 0 || length >= buffer.size()) {
    if (error == ERROR_SUCCESS) {
      error = ERROR_INSUFFICIENT_BUFFER;
    }
    return {};
  }
  std::wstring identity(buffer.data(), length);
  while (!identity.empty() && identity.back() == L'\\') {
    identity.pop_back();
  }
  return identity;
}

bool FindInstallMode(const std::wstring& directory, bool& all_users,
                     DWORD& error) {
  const std::wstring identity = DirectoryIdentity(directory, error);
  if (identity.empty()) {
    return false;
  }
  bool found = false;
  for (const HKEY root : {HKEY_CURRENT_USER, HKEY_LOCAL_MACHINE}) {
    for (const REGSAM view : {KEY_WOW64_64KEY, KEY_WOW64_32KEY}) {
      HKEY key = nullptr;
      LSTATUS status = RegOpenKeyExW(root, kUninstallKey, 0,
                                    KEY_QUERY_VALUE | view, &key);
      if (status == ERROR_FILE_NOT_FOUND || status == ERROR_PATH_NOT_FOUND) {
        continue;
      }
      if (status != ERROR_SUCCESS) {
        error = static_cast<DWORD>(status);
        return false;
      }
      DWORD bytes = 0;
      status = RegGetValueW(key, nullptr, L"InstallLocation", RRF_RT_REG_SZ,
                            nullptr, nullptr, &bytes);
      if (status == ERROR_FILE_NOT_FOUND) {
        RegCloseKey(key);
        continue;
      }
      if (status != ERROR_SUCCESS) {
        RegCloseKey(key);
        error = static_cast<DWORD>(status);
        return false;
      }
      std::vector<wchar_t> location(
          static_cast<size_t>(bytes) / sizeof(wchar_t) + 1, L'\0');
      status = RegGetValueW(key, nullptr, L"InstallLocation", RRF_RT_REG_SZ,
                            nullptr, location.data(), &bytes);
      RegCloseKey(key);
      if (status != ERROR_SUCCESS) {
        error = static_cast<DWORD>(status);
        return false;
      }
      DWORD location_error = ERROR_SUCCESS;
      const std::wstring installed =
          DirectoryIdentity(location.data(), location_error);
      // A stale record for a different/missing installation is not this app.
      if (installed.empty() ||
          CompareStringOrdinal(identity.c_str(), -1, installed.c_str(), -1,
                               TRUE) != CSTR_EQUAL) {
        continue;
      }
      const bool candidate_all_users = root == HKEY_LOCAL_MACHINE;
      if (found && candidate_all_users != all_users) {
        error = ERROR_DUP_NAME;
        return false;
      }
      all_users = candidate_all_users;
      found = true;
    }
  }
  // Portable copies and conflicting registrations require manual installation:
  // never silently switch scope or overwrite a different registered copy.
  error = found ? ERROR_SUCCESS : ERROR_NOT_FOUND;
  return found;
}

void ReplyWindowsError(flutter::MethodResult<flutter::EncodableValue>& result,
                       DWORD error, const std::string& operation) {
  wchar_t* message = nullptr;
  const DWORD length = FormatMessageW(
      FORMAT_MESSAGE_ALLOCATE_BUFFER | FORMAT_MESSAGE_FROM_SYSTEM |
          FORMAT_MESSAGE_IGNORE_INSERTS,
      nullptr, error, 0, reinterpret_cast<wchar_t*>(&message), 0, nullptr);
  std::string description = operation + " (Windows " + std::to_string(error) + ")";
  if (length != 0 && message != nullptr) {
    description += ": " + Utf8FromUtf16(message);
  }
  if (message != nullptr) {
    LocalFree(message);
  }
  result.Error("windows_install_failed", description,
               flutter::EncodableValue(flutter::EncodableMap{
                   {flutter::EncodableValue("windowsError"),
                    flutter::EncodableValue(static_cast<int64_t>(error))}}));
}

bool InstallerPath(const flutter::EncodableValue* arguments,
                   std::wstring& path, DWORD& error) {
  const auto* values = arguments == nullptr
                           ? nullptr
                           : std::get_if<flutter::EncodableMap>(arguments);
  if (values == nullptr) {
    error = ERROR_INVALID_PARAMETER;
    return false;
  }
  const auto entry = values->find(flutter::EncodableValue("path"));
  const auto* utf8 = entry == values->end()
                         ? nullptr
                         : std::get_if<std::string>(&entry->second);
  if (utf8 == nullptr || utf8->empty() ||
      utf8->find('\0') != std::string::npos) {
    error = ERROR_INVALID_PARAMETER;
    return false;
  }
  const int size = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS,
                                     utf8->c_str(), -1, nullptr, 0);
  if (size == 0) {
    error = GetLastError();
    return false;
  }
  std::vector<wchar_t> buffer(static_cast<size_t>(size));
  if (MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, utf8->c_str(), -1,
                          buffer.data(), size) == 0) {
    error = GetLastError();
    return false;
  }
  path.assign(buffer.data());
  if (!IsAbsolutePath(path) || path.size() < 4 ||
      _wcsicmp(path.c_str() + path.size() - 4, L".exe") != 0) {
    error = ERROR_INVALID_PARAMETER;
    return false;
  }
  const DWORD attributes = GetFileAttributesW(path.c_str());
  if (attributes == INVALID_FILE_ATTRIBUTES) {
    error = GetLastError();
    return false;
  }
  if ((attributes & FILE_ATTRIBUTE_DIRECTORY) != 0) {
    error = ERROR_DIRECTORY;
    return false;
  }
  return true;
}

}  // namespace

std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
CreateWindowsInstallChannel(flutter::BinaryMessenger* messenger, HWND window) {
  auto channel =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          messenger, "io.github.caolib.kira/install_windows",
          &flutter::StandardMethodCodec::GetInstance());
  channel->SetMethodCallHandler(
      [window, installer_process = std::shared_ptr<void>()](
          const flutter::MethodCall<flutter::EncodableValue>& call,
          std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result)
          mutable {
        if (call.method_name() != "installWindows") {
          result->NotImplemented();
          return;
        }
        if (installer_process) {
          DWORD exit_code = 0;
          if (!GetExitCodeProcess(installer_process.get(), &exit_code)) {
            const DWORD error = GetLastError();
            installer_process.reset();
            ReplyWindowsError(*result, error, "Cannot query installer process");
            return;
          }
          if (exit_code == STILL_ACTIVE) {
            ReplyWindowsError(*result, ERROR_BUSY, "Installer already started");
            return;
          }
          // Cancellation/failure must not permanently disable the next attempt.
          installer_process.reset();
        }
        DWORD error = ERROR_SUCCESS;
        std::wstring path;
        if (!InstallerPath(call.arguments(), path, error)) {
          ReplyWindowsError(*result, error, "Invalid installer path");
          return;
        }
        const std::wstring directory = GetExecutableDirectory(error);
        if (directory.empty()) {
          ReplyWindowsError(*result, error, "Cannot locate running executable");
          return;
        }
        bool all_users = false;
        if (!FindInstallMode(directory, all_users, error)) {
          ReplyWindowsError(*result, error,
                            "Cannot determine installation scope; install manually");
          return;
        }
        const std::wstring parameters =
            L"/SILENT /SUPPRESSMSGBOXES /SP- /NORESTART /CLOSEAPPLICATIONS "
            L"/RESTARTAPPLICATIONS " +
            std::wstring(all_users ? L"/ALLUSERS" : L"/CURRENTUSER") +
            L" /DIR=\"" + directory + L"\"";
        SHELLEXECUTEINFOW execute{};
        execute.cbSize = static_cast<DWORD>(sizeof(execute));
        execute.fMask = SEE_MASK_NOCLOSEPROCESS | SEE_MASK_NOASYNC |
                        SEE_MASK_FLAG_NO_UI;
        execute.hwnd = window;
        // Inno's non-elevated stub owns any required UAC and original-user restart.
        execute.lpVerb = L"open";
        execute.lpFile = path.c_str();
        execute.lpParameters = parameters.c_str();
        execute.lpDirectory = directory.c_str();
        execute.nShow = SW_SHOWNORMAL;
        if (!ShellExecuteExW(&execute)) {
          ReplyWindowsError(*result, GetLastError(), "Cannot start installer");
          return;
        }
        installer_process = std::shared_ptr<void>(
            execute.hProcess, [](HANDLE handle) {
              if (handle != nullptr) CloseHandle(handle);
            });
        // Success means handed off. Inno closes/restarts Kira; no blocking wait,
        // forced application exit, PowerShell or separate elevated helper.
        result->Success();
      });
  return channel;
}
