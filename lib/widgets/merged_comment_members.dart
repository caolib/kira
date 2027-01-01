import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_spacing.dart';
import '../utils/time_format.dart';
import 'comment_text_style.dart';

/// 仅排序弹层的副本，不改变合并条目的主评论和头像顺序。
/// 成员手势和弹层返回类型由章节、作品各自决定。
Widget buildMergedCommentMembers<T>(
  List<T> members, {
  required AppLocalizations l10n,
  required String Function(T) timeOf,
  required TextStyle? Function(TextTheme, ColorScheme) timeStyle,
  required Widget Function(BuildContext, T, AppLocalizations, double) buildCard,
}) {
  DateTime? parseTime(T member) {
    final value = timeOf(member);
    if (value.isEmpty) return null;
    return DateTime.tryParse(value.replaceFirst(' ', 'T'));
  }

  final comments = [...members]
    ..sort((a, b) {
      final ta = parseTime(a);
      final tb = parseTime(b);
      if (ta == null && tb == null) return 0;
      if (ta == null) return 1; // 无法解析的排到最后
      if (tb == null) return -1;
      return tb.compareTo(ta); // 从新到旧
    });

  return Builder(
    builder: (context) {
      final theme = Theme.of(context);
      final earliest = comments.isEmpty
          ? null
          : TimeFormat.relativeOf(timeOf(comments.last), l10n);
      final latest = comments.isEmpty
          ? null
          : TimeFormat.relativeOf(timeOf(comments.first), l10n);
      return ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: MediaQuery.sizeOf(context).height / 3 - 40,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (earliest != null && latest != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.xs,
                  AppSpacing.lg,
                  AppSpacing.sm,
                ),
                child: Text(
                  '$earliest ~ $latest',
                  textAlign: TextAlign.center,
                  style: timeStyle(theme.textTheme, theme.colorScheme),
                ),
              ),
            Flexible(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                shrinkWrap: true,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                    ),
                    child: LayoutBuilder(
                      builder: (context, constraints) => Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: [
                          for (final c in comments)
                            buildCard(context, c, l10n, constraints.maxWidth),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// 姓名、时间始终单行。作品卡片允许压缩，章节卡片按内容宽度排列。
Widget buildMergedMemberLabel(
  BuildContext context,
  AppLocalizations l10n, {
  required String userName,
  required String createAt,
  required TextStyle? timeStyle,
}) {
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  final name = userName.trim();
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        name.isEmpty ? l10n.commentSettingsAnonymousUser : name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: buildCommentUserStyle(
          theme.textTheme,
          cs,
          compact: true,
        )?.copyWith(color: cs.onSurface),
      ),
      const SizedBox(height: 2),
      Text(
        TimeFormat.relativeOf(createAt, l10n),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: timeStyle,
      ),
    ],
  );
}
