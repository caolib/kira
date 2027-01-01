import '../l10n/app_localizations.dart';
import 'backup_category.dart';

String backupCategoryLabel(BackupCategory category, AppLocalizations l10n) =>
    switch (category) {
      BackupCategory.settings => l10n.backupCategorySettings,
      BackupCategory.readingHistory => l10n.backupCategoryHistory,
      BackupCategory.readingStatistics => l10n.backupCategoryStatistics,
      BackupCategory.bookmarks => l10n.backupCategoryBookmarks,
      BackupCategory.account => l10n.backupCategoryAccount,
      BackupCategory.aiConnection => l10n.backupCategoryAiConnection,
    };

String backupCategorySettingId(BackupCategory category) => switch (category) {
  BackupCategory.settings => 'backup.backupCategorySettings',
  BackupCategory.readingHistory => 'backup.backupCategoryHistory',
  BackupCategory.readingStatistics => 'backup.backupCategoryStatistics',
  BackupCategory.bookmarks => 'backup.backupCategoryBookmarks',
  BackupCategory.account => 'backup.backupCategoryAccount',
  BackupCategory.aiConnection => 'backup.backupCategoryAiConnection',
};
