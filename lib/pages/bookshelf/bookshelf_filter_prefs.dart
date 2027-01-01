import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../utils/app_storage.dart';

/// 两个在线书架各自持有筛选状态，首次激活时才读取对应偏好。
mixin BookshelfFilterPrefs<T extends StatefulWidget> on State<T> {
  bool get isNovelShelf;
  void onShelfFilterChanged();

  static const _legacyUpdateKey = 'bookshelf_show_update_only';
  String get _updateKey => isNovelShelf
      ? 'local_novel_bookshelf_show_update_only'
      : 'local_bookshelf_show_update_only';
  String get _unreadKey => isNovelShelf
      ? 'local_novel_bookshelf_show_unread'
      : 'local_bookshelf_show_unread';

  bool _showUpdateOnly = false;
  bool _showUnread = false;
  bool _editedByUser = false;

  bool get showUpdateOnly => _showUpdateOnly;
  bool get showUnread => _showUnread;

  Future<void> loadFilterPrefs() async {
    final prefs = await AppStorage.sharedPreferences();
    var update = prefs.getBool(_updateKey);
    if (!isNovelShelf) {
      final legacy = prefs.getBool(_legacyUpdateKey);
      if (legacy != null) {
        if (update == null) {
          update = legacy;
          await prefs.setBool(_updateKey, legacy);
        }
        await prefs.remove(_legacyUpdateKey);
      }
    }

    // 旧版只存「有更新」；缺少未读键才补勾，显式关闭的选择不覆盖。
    var unread = prefs.getBool(_unreadKey);
    if (unread == null && update == true) {
      unread = true;
      await prefs.setBool(_unreadKey, true);
    }
    if (!mounted || _editedByUser) return;
    _applyFilter(update ?? false, unread ?? false, userEdit: false);
  }

  void setShowUpdateOnly(bool value) =>
      _applyFilter(value, _showUnread, userEdit: true);
  void setShowUnread(bool value) =>
      _applyFilter(_showUpdateOnly, value, userEdit: true);

  void _applyFilter(bool update, bool unread, {required bool userEdit}) {
    if (_showUpdateOnly == update && _showUnread == unread) return;
    if (userEdit) _editedByUser = true;
    setState(() {
      _showUpdateOnly = update;
      _showUnread = unread;
    });
    onShelfFilterChanged();
    if (userEdit) unawaited(_saveFilterPrefs(_showUpdateOnly, _showUnread));
  }

  Future<void> _saveFilterPrefs(bool update, bool unread) async {
    final prefs = await AppStorage.sharedPreferences();
    await prefs.setBool(_updateKey, update);
    await prefs.setBool(_unreadKey, unread);
    if (!isNovelShelf) await prefs.remove(_legacyUpdateKey);
  }
}
