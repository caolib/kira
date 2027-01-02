import 'package:flutter/material.dart';

import '../backup/backup_auto_sync.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';

/// 进行中提示跟随同步状态，不占用结果和其他操作共用的 SnackBar 队列。
class BackupAutoSyncOverlay extends StatelessWidget {
  const BackupAutoSyncOverlay({
    super.key,
    required this.service,
    required this.child,
  });

  final BackupAutoSyncService service;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        ListenableBuilder(listenable: service, builder: _buildIndicator),
      ],
    );
  }

  Widget _buildIndicator(BuildContext context, Widget? _) {
    if (!service.syncing) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final media = MediaQuery.of(context);
    final bottom = media.viewInsets.bottom > 0
        ? media.viewInsets.bottom
        : media.padding.bottom + kBottomNavigationBarHeight;
    final message = AppLocalizations.of(context)!.backupAutoSyncInProgress;
    return IgnorePointer(
      child: SafeArea(
        minimum: EdgeInsets.only(bottom: bottom + AppSpacing.lg),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Semantics(
            liveRegion: true,
            child: Material(
              color: cs.inverseSurface,
              borderRadius: AppRadius.resolve(context, AppRadius.mdR),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.md,
                ),
                child: Text(
                  message,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: cs.onInverseSurface,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
