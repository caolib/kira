import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_glyph.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../utils/toast.dart';
import 'app_sheet.dart';

/// 漫画与小说的作品评论菜单。合并评论不提供整组屏蔽，成员仍可单独屏蔽。
Future<void> showCommentActionMenu(
  BuildContext context, {
  required String content,
  required String userName,
  required Future<void> Function(String) onPlusOne,
  required Future<void> Function()? onBlock,
}) async {
  final l10n = AppLocalizations.of(context)!;
  content = content.trim();
  if (content.isEmpty) return;

  final action = await showAppSheet<String>(
    context,
    title: l10n.chapterCommentsActionTitle,
    child: Builder(
      builder: (sheetContext) {
        final cs = Theme.of(sheetContext).colorScheme;
        final tt = Theme.of(sheetContext).textTheme;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest,
                  borderRadius: AppRadius.resolve(sheetContext, AppRadius.mdR),
                  border: Border.all(color: cs.outlineVariant),
                ),
                child: Text(
                  content,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: tt.bodyMedium,
                ),
              ),
              const SizedBox(height: 10),
              ListTile(
                leading: const Icon(AppGlyph.copyText),
                title: Text(l10n.copyButton),
                onTap: () => Navigator.of(sheetContext).pop('copy'),
              ),
              ListTile(
                leading: const Icon(AppGlyph.addCommentOutlined),
                title: const Text('+1'),
                subtitle: Text(l10n.chapterCommentsPlusOneSubtitle),
                onTap: () => Navigator.of(sheetContext).pop('plus_one'),
              ),
              if (onBlock != null)
                ListTile(
                  leading: const Icon(AppGlyph.blockOutlined),
                  title: Text(l10n.chapterCommentsBlockUser),
                  subtitle: Text(
                    l10n.chapterCommentsHideUserComments(userName),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => Navigator.of(sheetContext).pop('block'),
                ),
            ],
          ),
        );
      },
    ),
  );

  if (!context.mounted || action == null) return;
  if (action == 'copy') {
    await Clipboard.setData(ClipboardData(text: content));
    if (!context.mounted) return;
    showToast(context, l10n.comicCommentCopied);
  } else if (action == 'plus_one') {
    await onPlusOne(content);
  } else if (action == 'block') {
    await onBlock?.call();
  }
}
