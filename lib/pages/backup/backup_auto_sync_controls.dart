import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../backup/backup_auto_sync_config.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/app_glyph.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_status_colors.dart';
import '../../theme/app_typography.dart';
import '../../theme/ink_theme.dart';
import '../../utils/dialog_width.dart';
import '../../widgets/setting_search_target.dart';
import '../../widgets/setting_tile_group.dart';
import 'backup_labels.dart';

/// 自动同步最近配置变化开关与时间窗口设置。
class BackupAutoSyncControls extends StatelessWidget {
  final BackupAutoSyncConfig config;
  final BackupAutoSyncStatus? lastStatus;
  final bool canEnable;
  final bool enabled;
  final String? hint;
  final ValueChanged<BackupAutoSyncConfig> onChanged;

  const BackupAutoSyncControls({
    super.key,
    required this.config,
    required this.canEnable,
    required this.enabled,
    required this.onChanged,
    this.lastStatus,
    this.hint,
  });

  Future<void> _editWindow(BuildContext context) async {
    final minutes = await showDialog<int>(
      context: context,
      builder: (_) =>
          BackupAutoSyncWindowDialog(initialMinutes: config.windowMinutes),
    );
    if (!context.mounted || !enabled || minutes == null) return;
    if (minutes != config.windowMinutes) {
      onChanged(config.copyWith(windowMinutes: minutes));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final warningColor = AppStatusColors.warningOf(context);

    Widget? subtitle;
    if (hint != null) {
      subtitle = Text(
        hint!,
        style: tt.bodySmall?.copyWith(color: warningColor),
      );
    } else if (lastStatus case final status?) {
      final ink = InkTheme.maybeOf(context);
      final color = ink == null
          ? cs.onSurfaceVariant
          : switch (status.outcome) {
              BackupAutoSyncOutcome.restored ||
              BackupAutoSyncOutcome.upToDate => ink.success,
              BackupAutoSyncOutcome.skippedEncryptedNoPassword ||
              BackupAutoSyncOutcome.skippedEncryptedWrongPassword =>
                ink.warning,
              BackupAutoSyncOutcome.failed => ink.danger,
            };
      subtitle = Text(
        formatAutoSyncStatus(status, l10n),
        style: AppTypography.meta(tt)?.copyWith(color: color),
      );
    }

    return SettingTileGroup(
      children: [
        SettingAnchor(
          id: 'backup.backupAutoSyncTitle',
          child: SwitchListTile(
            secondary: const Icon(AppGlyph.refresh),
            title: Text(l10n.backupAutoSyncTitle),
            subtitle: subtitle,
            value: config.enabled,
            onChanged: enabled && (canEnable || config.enabled)
                ? (value) => onChanged(config.copyWith(enabled: value))
                : null,
          ),
        ),
        if (config.enabled)
          SettingAnchor(
            id: 'backup.backupAutoSyncWindowTitle',
            child: SettingAnchor(
              id: 'backup.backupAutoSyncWindowCustom',
              child: ListTile(
                leading: const Icon(AppGlyph.recent),
                title: Text(l10n.backupAutoSyncWindowTitle),
                subtitle: Text(
                  formatAutoSyncWindow(config.windowMinutes, l10n),
                ),
                trailing: const Icon(AppGlyph.more),
                enabled: enabled,
                onTap: () => _editWindow(context),
              ),
            ),
          ),
      ],
    );
  }
}

/// 预设档位 + 自定义分钟数对话框。
class BackupAutoSyncWindowDialog extends StatefulWidget {
  final int initialMinutes;

  const BackupAutoSyncWindowDialog({super.key, required this.initialMinutes});

  @override
  State<BackupAutoSyncWindowDialog> createState() =>
      _BackupAutoSyncWindowDialogState();
}

class _BackupAutoSyncWindowDialogState
    extends State<BackupAutoSyncWindowDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: '${widget.initialMinutes}',
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  int? get _parsed {
    final value = int.tryParse(_controller.text.trim());
    if (value == null ||
        value < BackupAutoSyncConfig.minWindowMinutes ||
        value > BackupAutoSyncConfig.maxWindowMinutes) {
      return null;
    }
    return value;
  }

  void _selectPreset(int minutes) {
    _controller.text = '$minutes';
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final parsed = _parsed;
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.backupAutoSyncWindowTitle),
      content: SizedBox(
        width: dialogContentWidth(context, 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.backupAutoSyncWindowDialogHint),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final minutes in BackupAutoSyncConfig.presetMinutes)
                  ChoiceChip(
                    label: Text(formatAutoSyncWindow(minutes, l10n)),
                    selected: parsed == minutes,
                    onSelected: (_) => _selectPreset(minutes),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _controller,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(5),
              ],
              decoration: InputDecoration(
                labelText: l10n.backupAutoSyncWindowCustom,
                border: const OutlineInputBorder(),
                errorText: parsed == null && _controller.text.isNotEmpty
                    ? l10n.backupAutoSyncWindowInvalid
                    : null,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancelButton),
        ),
        FilledButton(
          onPressed: parsed != null
              ? () => Navigator.pop(context, parsed)
              : null,
          child: Text(l10n.backupSaveConfiguration),
        ),
      ],
    );
  }
}
