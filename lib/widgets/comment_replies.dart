import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_glyph.dart';
import '../theme/app_icon_sizes.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import 'comment_skeleton.dart';
import 'comment_text_style.dart';
import 'expandable_comment_text.dart';

Widget buildCommentReplyToggle(
  BuildContext context, {
  required bool expanded,
  required String label,
  required VoidCallback onTap,
}) {
  final theme = Theme.of(context);
  final color = theme.colorScheme.onSurfaceVariant;
  return InkWell(
    borderRadius: AppRadius.fullR,
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            expanded ? AppGlyph.collapse : AppGlyph.expand,
            size: AppIconSize.md,
            color: color,
          ),
          const SizedBox(width: 2),
          Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: color,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    ),
  );
}

/// 只展示回复区。宿主决定总数、文案和请求；没有回复时错误显示原因，
/// 已有回复时保留列表，错误仅替换底部的加载按钮。
Widget buildCommentReplySection(
  BuildContext context, {
  required List<Widget> replies,
  required int total,
  required int skeletonCount,
  required String emptyLabel,
  required String? errorLabel,
  required String Function(int loaded, int total) loadMoreLabel,
  required bool loadingMore,
  required VoidCallback onRetry,
  required VoidCallback onLoadMore,
  required double dividerIndent,
}) {
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  final messageStyle = theme.textTheme.bodySmall?.copyWith(
    color: cs.onSurfaceVariant,
  );
  return Container(
    margin: const EdgeInsets.only(top: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (replies.isEmpty && skeletonCount > 0)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: Column(
              children: [
                for (var i = 0; i < skeletonCount; i++) ...[
                  if (i > 0) const SizedBox(height: AppSpacing.md),
                  const CommentReplySkeleton(),
                ],
              ],
            ),
          ),
        if (replies.isEmpty && errorLabel != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Row(
              children: [
                Expanded(child: Text(errorLabel, style: messageStyle)),
                TextButton(
                  onPressed: onRetry,
                  child: Text(AppLocalizations.of(context)!.retryButton),
                ),
              ],
            ),
          ),
        if (replies.isEmpty && skeletonCount == 0 && errorLabel == null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Text(emptyLabel, style: messageStyle),
          ),
        for (var i = 0; i < replies.length; i++)
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.only(left: AppSpacing.md),
                child: replies[i],
              ),
              if (i < replies.length - 1)
                Padding(
                  padding: EdgeInsets.only(left: dividerIndent),
                  child: Divider(
                    height: AppSpacing.xxl,
                    thickness: 0.5,
                    color: cs.outlineVariant.withValues(alpha: 0.4),
                  ),
                ),
            ],
          ),
        if (replies.isNotEmpty &&
            (errorLabel != null || replies.length < total))
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: TextButton.icon(
              onPressed: loadingMore ? null : onLoadMore,
              icon: errorLabel != null
                  ? const Icon(AppGlyph.refresh, size: AppIconSize.sm)
                  : loadingMore
                  ? SizedBox.square(
                      dimension: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: cs.primary,
                      ),
                    )
                  : const Icon(AppGlyph.expand, size: AppIconSize.md),
              label: Text(errorLabel ?? loadMoreLabel(replies.length, total)),
              style: TextButton.styleFrom(
                foregroundColor: errorLabel == null ? cs.primary : null,
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                minimumSize: Size.zero,
              ),
            ),
          ),
      ],
    ),
  );
}

/// 回复楼主时不显示目标。双方都有 ID 时只比 ID，否则回退到名字。
String? commentReplyTarget({
  required String? parentUserId,
  required String? parentUserName,
  required String rootUserId,
  required String rootUserName,
}) {
  final name = parentUserName?.trim() ?? '';
  if (name.isEmpty) return null;
  final parentId = parentUserId?.trim() ?? '';
  final rootId = rootUserId.trim();
  final toRoot = parentId.isNotEmpty && rootId.isNotEmpty
      ? parentId == rootId
      : name == rootUserName.trim();
  return toRoot ? null : name;
}

/// 只共享可见内容；命中区域、头像与时间的溢出规则由各评论区保留。
Widget buildCommentReplyRow(
  BuildContext context, {
  required Widget? avatar,
  required String userName,
  required String? target,
  required Widget? time,
  required Key textKey,
  required String text,
}) {
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  final metaColor = cs.onSurfaceVariant.withValues(alpha: 0.78);
  final userStyle = theme.textTheme.labelSmall?.copyWith(
    color: metaColor,
    fontWeight: FontWeight.w500,
  );
  return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (avatar != null) ...[avatar, const SizedBox(width: AppSpacing.sm)],
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          userName.trim().isEmpty
                              ? AppLocalizations.of(
                                  context,
                                )!.commentSettingsAnonymousUser
                              : userName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: userStyle,
                        ),
                      ),
                      if (target != null) ...[
                        const SizedBox(width: AppSpacing.xs),
                        Icon(
                          AppGlyph.arrowRightAltRounded,
                          size: 14,
                          color: metaColor,
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Flexible(
                          child: Text(
                            target,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: userStyle?.copyWith(
                              color: cs.primary.withValues(alpha: 0.9),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (time != null) ...[
                  const SizedBox(width: AppSpacing.sm),
                  time,
                ],
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            ExpandableCommentText(
              key: textKey,
              text: text,
              style: buildCommentBodyStyle(
                theme.textTheme,
                compact: true,
              )?.copyWith(height: 1.45),
              backgroundColor: cs.surfaceContainerHigh,
            ),
          ],
        ),
      ),
    ],
  );
}
