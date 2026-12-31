import 'package:flutter/material.dart';

import '../../backup/backup_category.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/app_glyph.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../widgets/section_header.dart';
import '../../widgets/setting_search_target.dart';
import '../../widgets/setting_tile_group.dart';
import 'backup_labels.dart';

class BackupContentControls extends StatelessWidget {
  final Set<BackupCategory> selected;

  /// Entry sizes per category, absent until the first measurement completes.
  final Map<BackupCategory, int>? sizes;
  final bool enabled;
  final void Function(BackupCategory category, bool selected) onSelect;
  final ValueChanged<bool> onSelectAll;

  /// 本地页签在备份内容下方展示加密设置；WebDAV 页签改用
  /// [BackupEncryptionControls] 放进 WebDAV 设置区，这里传 null。
  final Widget? encryption;

  const BackupContentControls({
    super.key,
    required this.selected,
    required this.sizes,
    required this.enabled,
    required this.onSelect,
    required this.onSelectAll,
    this.encryption,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final sizes = this.sizes;
    final tt = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SettingAnchor(
          id: 'backup.backupContent',
          child: SectionHeader(
            title: l10n.backupContent,
            icon: AppGlyph.checklist,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        SettingTileGroup(
          children: [
            SettingAnchor(
              id: 'backup.selectAll',
              child: CheckboxListTile(
                title: Text(l10n.selectAll),
                subtitle: sizes == null
                    ? null
                    : Text(
                        formatBackupBytes(
                          sizes.values.fold<int>(
                            0,
                            (total, size) => total + size,
                          ),
                        ),
                        style: AppTypography.meta(tt),
                      ),
                value: selected.length == BackupCategory.values.length,
                onChanged: enabled
                    ? (value) => onSelectAll(value ?? false)
                    : null,
              ),
            ),
            for (final category in BackupCategory.values)
              SettingAnchor(
                id: backupCategorySettingId(category),
                child: CheckboxListTile(
                  title: Text(backupCategoryLabel(category, l10n)),
                  subtitle: sizes == null
                      ? null
                      : Text(
                          formatBackupBytes(sizes[category] ?? 0),
                          style: AppTypography.meta(tt),
                        ),
                  value: selected.contains(category),
                  onChanged: enabled
                      ? (value) => onSelect(category, value ?? false)
                      : null,
                ),
              ),
          ],
        ),
        if (encryption != null) ...[
          const SizedBox(height: AppSpacing.xxl),
          encryption!,
        ],
      ],
    );
  }
}

/// 备份文件加密开关与密码入口。
class BackupEncryptionControls extends StatelessWidget {
  final bool enabled;
  final bool encrypted;
  final bool passwordSet;
  final bool passwordRemembered;
  final ValueChanged<bool> onEncryptionChanged;
  final VoidCallback onPassword;

  const BackupEncryptionControls({
    super.key,
    required this.enabled,
    required this.encrypted,
    required this.passwordSet,
    required this.passwordRemembered,
    required this.onEncryptionChanged,
    required this.onPassword,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SettingTileGroup(
      children: [
        SettingAnchor(
          id: 'backup.backupEncryption',
          child: SwitchListTile(
            title: Text(l10n.backupEncryption),
            value: encrypted,
            onChanged: enabled ? onEncryptionChanged : null,
          ),
        ),
        if (encrypted)
          SettingAnchor(
            id: 'backup.backupPassword',
            child: SettingAnchor(
              id: 'backup.backupConfirmPassword',
              child: SettingAnchor(
                id: 'backup.backupRememberPassword',
                child: ListTile(
                  leading: const Icon(AppGlyph.passwordRounded),
                  title: Text(l10n.backupPassword),
                  subtitle: Text(
                    passwordSet
                        ? (passwordRemembered
                              ? l10n.backupPasswordRemembered
                              : l10n.backupPasswordSessionOnly)
                        : l10n.backupPasswordNotSet,
                  ),
                  trailing: const Icon(AppGlyph.more),
                  onTap: enabled ? onPassword : null,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
