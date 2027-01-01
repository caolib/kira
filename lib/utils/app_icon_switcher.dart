import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'app_platform.dart';

class AppIconSwitcher {
  static const _channel = MethodChannel('io.github.caolib.kira/app_icon');

  @visibleForTesting
  static bool? debugSupportedPlatformOverride;

  static bool get isSupportedPlatform =>
      debugSupportedPlatformOverride ??
      (!kIsWeb && (Platform.isAndroid || Platform.isIOS));

  // Windows 只更新当前窗口，不能用已安装的 exe 图标覆盖用户偏好。
  static bool get usesWindowIcon =>
      debugSupportedPlatformOverride == null &&
      Platform.isWindows &&
      AppPlatform.isWindows;

  static Future<bool> needsStartupLogo() async {
    if (Platform.isAndroid) {
      return await _channel.invokeMethod<bool>('usesSystemSplash') == false;
    }
    return Platform.isIOS || Platform.isWindows;
  }

  static Future<void> setAppIcon(int index) async {
    if (!isSupportedPlatform && !usesWindowIcon) return;
    await _channel.invokeMethod<void>('setAppIcon', {'index': index});
  }

  static Future<int> getAppIconIndex() async {
    if (!isSupportedPlatform) return 0;
    final index = await _channel.invokeMethod<int>('getAppIconIndex');
    return index ?? 0;
  }
}
