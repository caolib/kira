import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_spacing.dart';

/// 取消或关闭返回 null；确认后由调用方保存免提醒选择并屏蔽用户。
Future<({bool noRemind})?> showCommentBlockDialog(
  BuildContext context, {
  required String content,
}) {
  final l10n = AppLocalizations.of(context)!;
  var noRemind = false;
  return showDialog<({bool noRemind})>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        title: Text(l10n.chapterCommentsBlockUser),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(content),
            const SizedBox(height: AppSpacing.sm),
            GestureDetector(
              onTap: () => setLocal(() => noRemind = !noRemind),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox.square(
                    dimension: 18,
                    child: Checkbox(
                      value: noRemind,
                      onChanged: (v) => setLocal(() => noRemind = v ?? false),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    l10n.chapterCommentsNoRemindAgain,
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.cancelButton),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, (noRemind: noRemind)),
            child: Text(l10n.chapterCommentsBlock),
          ),
        ],
      ),
    ),
  );
}
