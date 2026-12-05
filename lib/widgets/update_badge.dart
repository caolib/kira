import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_status_colors.dart';
import '../theme/app_typography.dart';

/// 书架封面卡右上角的「更新」角标，漫画/小说共用。
class UpdateBadge extends StatelessWidget {
  const UpdateBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return _ShelfCornerBadge(
      label: AppLocalizations.of(context)!.updateBadge,
      backgroundColor: AppStatusColors.updateAccent,
      foregroundColor: AppStatusColors.onUpdateAccent,
    );
  }
}

/// 书架封面卡右上角的「未读」角标，漫画/小说共用。
class UnreadBadge extends StatelessWidget {
  const UnreadBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return _ShelfCornerBadge(
      label: AppLocalizations.of(context)!.unread,
      backgroundColor: AppStatusColors.unreadAccent,
      foregroundColor: AppStatusColors.onUnreadAccent,
    );
  }
}

class _ShelfCornerBadge extends StatelessWidget {
  const _ShelfCornerBadge({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 0,
      right: 0,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: const BorderRadius.only(
            topRight: Radius.circular(12),
            bottomLeft: Radius.circular(10),
          ),
        ),
        child: Text(
          label,
          style: AppTypography.meta(
            Theme.of(context).textTheme,
          )?.copyWith(color: foregroundColor, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}
