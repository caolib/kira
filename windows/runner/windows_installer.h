#ifndef RUNNER_WINDOWS_INSTALLER_H_
#define RUNNER_WINDOWS_INSTALLER_H_

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>

// The channel must be destroyed before the engine's messenger.
std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
CreateWindowsInstallChannel(flutter::BinaryMessenger* messenger, HWND window);

#endif  // RUNNER_WINDOWS_INSTALLER_H_
