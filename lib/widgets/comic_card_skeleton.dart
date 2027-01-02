import 'package:flutter/material.dart';

import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import 'shimmer_skeleton.dart';

/// 漫画卡片骨架占位（封面 + 标题 + 副信息条），跟随全局减动效设置。
class ComicCardSkeleton extends StatelessWidget {
  const ComicCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    // ShimmerShell 的透明度为 0.30–0.45，保留原骨架的平均明度。
    final color = Theme.of(
      context,
    ).colorScheme.onSurfaceVariant.withValues(alpha: 0.6);
    final line = BoxDecoration(color: color, borderRadius: AppRadius.xsR);
    return ShimmerShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: color,
                borderRadius: AppRadius.resolve(context, AppRadius.mdR),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Container(width: double.infinity, height: 12, decoration: line),
          const SizedBox(height: AppSpacing.xs),
          Container(width: 60, height: 10, decoration: line),
        ],
      ),
    );
  }
}
