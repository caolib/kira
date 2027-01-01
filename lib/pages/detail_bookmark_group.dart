import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/ink_theme.dart';
import '../utils/toast.dart';

/// 详情页只添加组头；取消时连同条目一起删除，空组无需确认。
Future<void> toggleDetailBookmarkGroup(
  BuildContext context, {
  required bool hasGroup,
  required int Function() bookmarkCount,
  required Future<void> Function() addGroup,
  required Future<void> Function() removeGroup,
}) async {
  final l10n = AppLocalizations.of(context)!;
  if (hasGroup) {
    final count = bookmarkCount();
    if (count > 0) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l10n.bookmarkRemove),
          content: Text(l10n.bookmarkRemoveGroupContent(count)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.cancelButton),
            ),
            FilledButton(
              style: InkTheme.maybeOf(ctx)?.dangerButtonStyle,
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.deleteButton),
            ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) return;
    }
    await removeGroup();
  } else {
    await addGroup();
  }
  if (!context.mounted) return;
  showToast(context, hasGroup ? l10n.bookmarkRemoved : l10n.bookmarkAdded);
}
