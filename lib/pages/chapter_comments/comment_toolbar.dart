import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_glyph.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/fab_frame.dart';

class ChapterCommentToolbar extends StatelessWidget {
  const ChapterCommentToolbar({
    super.key,
    required this.onComment,
    required this.onCatalog,
    required this.onScrollToTop,
    required this.onClose,
    this.hasNextChapter = false,
    this.onNextChapter,
  });

  final VoidCallback onComment;
  final VoidCallback onCatalog;
  final VoidCallback onScrollToTop;
  final VoidCallback onClose;
  final bool hasNextChapter;
  final VoidCallback? onNextChapter;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        floatingToolbarButton(
          context,
          key: const ValueKey('chapter_comment_action'),
          tooltip: l10n.chapterCommentsComment,
          backgroundColor: cs.primary,
          foregroundColor: cs.onPrimary,
          onPressed: onComment,
          icon: const Icon(AppGlyph.commentOutlined),
        ),
        const SizedBox(width: AppSpacing.sm),
        floatingToolbarButton(
          context,
          key: const ValueKey('chapter_catalog_action'),
          tooltip: l10n.chapterCommentsCatalog,
          onPressed: onCatalog,
          icon: const Icon(AppGlyph.listItems),
        ),
        if (hasNextChapter) ...[
          const SizedBox(width: AppSpacing.sm),
          Flexible(
            child: floatingToolbarButton(
              context,
              key: const ValueKey('chapter_next_action'),
              onPressed: onNextChapter,
              icon: const Icon(AppGlyph.skipNextRounded),
              label: Text(
                l10n.chapterCommentsNext,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ],
        const SizedBox(width: AppSpacing.sm),
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            floatingToolbarButton(
              context,
              key: const ValueKey('chapter_scroll_top_action'),
              tooltip: l10n.backToTop,
              onPressed: onScrollToTop,
              icon: const Icon(AppGlyph.ascending),
            ),
            const SizedBox(height: AppSpacing.sm),
            floatingToolbarButton(
              context,
              key: const ValueKey('chapter_close_action'),
              tooltip: l10n.closeButton,
              onPressed: onClose,
              icon: const Icon(AppGlyph.expand),
            ),
          ],
        ),
      ],
    );
  }
}
