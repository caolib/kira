import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import '../utils/app_logger.dart';

import 'prefs_store.dart';

/// General app behavior settings.
class GeneralSettings extends PrefsStore {
  static final GeneralSettings _instance = GeneralSettings._();
  factory GeneralSettings() => _instance;
  GeneralSettings._();

  static const _keyAutoCheckClipboardSharedLinks =
      'auto_check_clipboard_shared_links';

  /// 本机阅读记录，不随设置备份迁移。
  static const startupNoticeStateKey = 'startup_notice_state_v1';

  bool _autoCheckClipboardSharedLinks = false;
  String _startupNoticeState = '';

  bool get autoCheckClipboardSharedLinks => _autoCheckClipboardSharedLinks;
  bool get showStartupNotice => !startupNoticeRead;
  bool get startupNoticeRead =>
      _startupNoticeState == 'read' || _startupNoticeState == 'hidden';

  Future<void> initFromPrefs(SharedPreferences prefs) async {
    syncPrefs(prefs);
    _autoCheckClipboardSharedLinks =
        prefs.getBool(_keyAutoCheckClipboardSharedLinks) ?? false;
    final noticeState = prefs.get(startupNoticeStateKey);
    _startupNoticeState = switch (noticeState) {
      'read' => 'read',
      'hidden' => 'hidden',
      _ => '',
    };
  }

  /// 确认公告后标记已读，仅自动显示一次；写入失败不改变内存状态。
  Future<void> completeStartupNotice() async {
    if (startupNoticeRead) return;
    const state = 'read';
    final storage = await prefs;
    final originalValue = storage.get(startupNoticeStateKey);
    final original = originalValue is String ? originalValue : null;
    try {
      if (!await storage.setString(startupNoticeStateKey, state)) {
        throw StateError('Failed to save $startupNoticeStateKey');
      }
    } catch (error, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'general.startup_notice',
        ),
      );
      // 插件可能先更新缓存再写盘；补偿后重载，避免失败状态在下次读取生效。
      try {
        final restored = original == null
            ? await storage.remove(startupNoticeStateKey)
            : await storage.setString(startupNoticeStateKey, original);
        if (!restored) {
          throw StateError('Failed to restore $startupNoticeStateKey');
        }
      } catch (rollbackError, rollbackStack) {
        unawaited(
          AppLogger.instance.recordWarning(
            rollbackError,
            stackTrace: rollbackStack,
            source: 'general.startup_notice.rollback',
          ),
        );
      }
      try {
        await storage.reload();
      } catch (reloadError, reloadStack) {
        unawaited(
          AppLogger.instance.recordWarning(
            reloadError,
            stackTrace: reloadStack,
            source: 'general.startup_notice.reload',
          ),
        );
      }
      rethrow;
    }
    _startupNoticeState = state;
    notifyListeners();
  }

  Future<void> setAutoCheckClipboardSharedLinks(bool enabled) async {
    if (_autoCheckClipboardSharedLinks == enabled) return;
    _autoCheckClipboardSharedLinks = enabled;
    await setBool(_keyAutoCheckClipboardSharedLinks, enabled);
  }
}
