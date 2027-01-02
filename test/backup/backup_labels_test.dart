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

  for (final l10n in [AppLocalizationsZh(), AppLocalizationsZhHant()]) {
    test('同步完成的 ${l10n.localeName} 提示覆盖分钟、小时、缺失和未来时间', () {
      final now = DateTime.now();
      for (final (time, expected) in [
        (
          now.subtract(const Duration(minutes: 5)),
          l10n.relativeTimeMinutesAgo(5),
        ),
        (now.subtract(const Duration(hours: 2)), l10n.relativeTimeHoursAgo(2)),
        (null, l10n.relativeTimeJustNow),
        (now.add(const Duration(minutes: 2)), l10n.relativeTimeJustNow),
      ]) {
        expect(
          formatAutoSyncEventMessage(
            BackupAutoSyncEvent(
              kind: BackupAutoSyncEventKind.restored,
              backupTime: time,
            ),
            l10n,
          ),
          l10n.backupAutoSyncRestored(expected),
        );
      }
    });
  }

  test('自动同步消息使用相对备份时间并区分密码缺失、错误与失败', () {
    final l10n = AppLocalizationsZh();
    String message(BackupAutoSyncEventKind kind) => formatAutoSyncEventMessage(
      BackupAutoSyncEvent(
        kind: kind,
        backupTime: DateTime.now().subtract(const Duration(minutes: 5)),
      ),
      l10n,
    );
    expect(message(BackupAutoSyncEventKind.restored), '已自动同步 5分钟前 的配置');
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
