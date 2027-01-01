import 'package:flutter_test/flutter_test.dart';
import 'package:kira/backup/backup_auto_sync.dart';
import 'package:kira/backup/backup_category.dart';
import 'package:kira/l10n/app_localizations_zh.dart';
import 'package:kira/pages/backup/backup_labels.dart';
import 'package:kira/settings/main_setting_entries.dart';

void main() {
  test('备份分类搜索结果与页面锚点、简繁标题一致', () {
    final entries = mainSettingEntries();
    for (final category in BackupCategory.values) {
      final id = backupCategorySettingId(category);
      final entry = entries.singleWhere((entry) => entry.id == id);
      expect(entry.route, 'backup');
      for (final l10n in [AppLocalizationsZh(), AppLocalizationsZhHant()]) {
        expect(entry.title(l10n), backupCategoryLabel(category, l10n));
      }
    }
  });

  test('自动同步消息使用本地备份时间并区分密码缺失、错误与失败', () {
    final l10n = AppLocalizationsZh();
    String message(BackupAutoSyncEventKind kind) => formatAutoSyncEventMessage(
      BackupAutoSyncEvent(kind: kind, backupTime: DateTime(2026, 2, 3, 4, 5)),
      l10n,
    );
    expect(
      message(BackupAutoSyncEventKind.restored),
      '已自动同步 2026-02-03 04:05 的配置',
    );
    expect(
      message(BackupAutoSyncEventKind.skippedEncryptedNoPassword),
      l10n.backupAutoSyncSkippedNoPassword,
    );
    expect(
      message(BackupAutoSyncEventKind.skippedEncryptedWrongPassword),
      l10n.backupAutoSyncSkippedWrongPassword,
    );
    expect(
      message(BackupAutoSyncEventKind.failed),
      l10n.backupAutoSyncFailed(l10n.backupOperationFailed),
    );
  });
}
