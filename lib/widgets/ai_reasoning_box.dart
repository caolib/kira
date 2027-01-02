import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_glyph.dart';
import '../theme/app_icon_sizes.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';

/// 章节总结用宿主的滚动控制器限高并跟随流式更新，聊天思考随气泡滚动。
Widget buildAiReasoningBox(
  BuildContext context, {
  required String reasoning,
  required bool expanded,
  required VoidCallback? onToggle,
  ScrollController? summaryScrollController,
}) {
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  final isSummary = summaryScrollController != null;
  final color = cs.onSurfaceVariant.withValues(alpha: 0.78);
  final style = theme.textTheme.bodySmall?.copyWith(
    color: color,
    fontSize: 12,
    height: 1.35,
  );
  Widget? content;
  if (reasoning.isNotEmpty && expanded) {
    final text = Text(reasoning, style: style);
    content = isSummary
        ? ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 200),
            child: SingleChildScrollView(
              controller: summaryScrollController,
              child: text,
            ),
          )
        : text;
  }
  final radius = AppRadius.resolve(context, AppRadius.mdR);
  final box = Container(
    width: double.infinity,
    margin: isSummary
        ? const EdgeInsets.fromLTRB(AppSpacing.xs, 2, AppSpacing.sm, 0)
        : null,
    padding: const EdgeInsets.symmetric(
      horizontal: 10,
      vertical: AppSpacing.sm,
    ),
    decoration: BoxDecoration(
      color: isSummary
          ? cs.surfaceContainerLowest.withValues(alpha: 0.75)
          : cs.surfaceBright.withValues(alpha: 0.72),
      borderRadius: radius,
      border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.7)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(AppGlyph.psychologyAltOutlined, size: 14, color: color),
            const SizedBox(width: AppSpacing.xs),
            Text(
              AppLocalizations.of(context)!.chapterCommentsReasoning,
              style: style?.copyWith(fontWeight: FontWeight.w600),
            ),
            if (reasoning.isNotEmpty && onToggle != null) ...[
              const SizedBox(width: AppSpacing.xs),
              Icon(
                expanded ? AppGlyph.collapse : AppGlyph.expand,
                size: AppIconSize.sm,
                color: color,
              ),
            ],
          ],
        ),
        if (content != null) ...[const SizedBox(height: 6), content],
      ],
    ),
  );
  // 总结尚无思考内容时仅占位；聊天已有思考但未答复时保留禁用的点击层。
  if (reasoning.isEmpty) return box;
  return InkWell(borderRadius: radius, onTap: onToggle, child: box);
}
