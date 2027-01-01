import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_glyph.dart';
import '../../theme/app_icon_sizes.dart';
import '../../theme/app_spacing.dart';
import '../../theme/ink_theme.dart';
import '../../widgets/ink_illustration.dart';

/// 真正的空书架始终显示刷新入口；有收藏但筛选无匹配时只显示提示。
class SliverBookshelfEmptyState extends StatelessWidget {
  const SliverBookshelfEmptyState({
    super.key,
    required this.novel,
    required this.onRefresh,
  }) : showUpdateOnly = false,
       showUnread = false;

  const SliverBookshelfEmptyState.filtered({
    super.key,
    required this.novel,
    required this.showUpdateOnly,
    required this.showUnread,
  }) : assert(showUpdateOnly || showUnread),
       onRefresh = null;

  final bool novel;
  final bool showUpdateOnly;
  final bool showUnread;
  final VoidCallback? onRefresh;

  String _message(AppLocalizations l10n) =>
      switch ((showUpdateOnly, showUnread)) {
        (true, true) =>
          novel ? l10n.noNovelUpdatesOrUnread : l10n.noComicUpdatesOrUnread,
        (true, false) => novel ? l10n.noNovelUpdates : l10n.noComicUpdates,
        (false, true) => novel ? l10n.noUnreadNovels : l10n.noUnreadComics,
        (false, false) => novel ? l10n.novelEmptyShelf : l10n.bookshelfEmpty,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    final tt = theme.textTheme;
    final ink = InkTheme.maybeOf(context) != null;
    final filtered = showUpdateOnly || showUnread;
    final domain = novel ? 'novel' : 'comic';
    final size = filtered
        ? const Size(80, AppIconSize.empty)
        : const Size(96, AppIconSize.display);
    return SliverFillRemaining(
      hasScrollBody: !ink,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (ink)
              SizedBox.fromSize(
                size: size,
                child: InkIllustration(
                  slot: 'bookshelf.$domain.${filtered ? 'filtered' : 'empty'}',
                  width: size.width,
                  height: size.height,
                ),
              )
            else
              Icon(
                filtered ? AppGlyph.caughtUp : AppGlyph.heart,
                size: size.height,
                color: color,
              ),
            SizedBox(height: filtered ? AppSpacing.md : AppSpacing.lg),
            Text(
              _message(l10n),
              style: (filtered ? tt.bodyMedium : tt.titleMedium)?.copyWith(
                color: color,
              ),
            ),
            if (!filtered) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                l10n.goFindSomething(novel ? l10n.novelTitle : l10n.comicLabel),
                style: tt.bodySmall?.copyWith(color: color),
              ),
              const SizedBox(height: AppSpacing.lg),
              FilledButton.tonalIcon(
                onPressed: onRefresh,
                icon: const Icon(AppGlyph.refresh),
                label: Text(l10n.refreshButton),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
