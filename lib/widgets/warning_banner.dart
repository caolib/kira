import 'package:flutter/material.dart';

import '../theme/app_glyph.dart';
import '../theme/app_icon_sizes.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_status_colors.dart';
import '../theme/ink_theme.dart';

/// 多行警告在漫绘下只强调图标，说明文字和底纹保持灰阶。
class WarningBanner extends StatelessWidget {
  const WarningBanner({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final ink = InkTheme.maybeOf(context);
    final warning = AppStatusColors.warningOf(context);
    final text = Theme.of(context).textTheme.bodySmall;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppStatusColors.fill(ink?.ink ?? warning),
        borderRadius: ink == null ? AppRadius.mdR : BorderRadius.zero,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(AppGlyph.warning, size: AppIconSize.lg, color: warning),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: text?.copyWith(color: ink?.ink ?? warning),
            ),
          ),
        ],
      ),
    );
  }
}
