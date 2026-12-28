import 'dart:async';

import '../models/user_manager.dart';
import '../utils/app_logger.dart';
import 'api_client.dart';

/// 自动更新 COPY 高级设置（API host + app version + versionCode）。
///
/// 策略：仅在应用启动时检查一次。若距上次更新已超过 [staleThreshold]，
/// 则后台自动拉取最新值并写入；失败静默（只记录日志），不打扰用户。
/// 不保证每次启动都更新——只在「过时」时才尝试。
class CopySettingsAutoUpdater {
  CopySettingsAutoUpdater._();

  static const staleThreshold = Duration(days: 1);

  /// 应用启动时在后台调用一次。地址和版本来自不同站点，互不阻塞。
  static Future<void> maybeUpdateOnStartup() async {
    final user = UserManager();
    if (!user.copyAutoUpdate) return;

    final last = user.copySettingsUpdatedAt;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (last != null && now - last < staleThreshold.inMilliseconds) {
      return; // 未过时，跳过
    }

    await Future.wait([_updateHosts(user), _updateVersions(user)]);

    // 即使请求失败也记录本次尝试，避免启动时反复请求。
    await user.markCopySettingsUpdated();
  }

  static Future<void> _updateHosts(UserManager user) async {
    try {
      final hosts = await ApiClient().network.fetchCopyApiHosts();
      if (hosts.isEmpty) return;
      await user.cacheCopyApiHosts(hosts);
      // 已选地址仍在列表中时保留选择，失效后才切换到首个地址。
      if (!hosts.contains(user.copyApiHost)) {
        await user.setCopyApiHost(hosts.first);
      }
    } catch (e, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: stack,
          source: 'copy_auto_update.hosts',
        ),
      );
    }
  }

  static Future<void> _updateVersions(UserManager user) async {
    try {
      final versions = await ApiClient().network.fetchCopyVersions();
      if (versions == null) return;
      await Future.wait([
        if (versions.versionName case final name?) user.setCopyAppVersion(name),
        if (versions.versionCode case final code?)
          user.setCopyVersionCode(code),
      ]);
    } catch (e, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: stack,
          source: 'copy_auto_update.versions',
        ),
      );
    }
  }
}
