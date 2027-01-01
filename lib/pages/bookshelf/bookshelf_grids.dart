part of '../bookshelf_page.dart';

extension _BookshelfGrids on _BookshelfPageState {
  Widget _buildEmptyState(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (InkTheme.maybeOf(context) != null)
            const SizedBox(
              width: 96,
              height: 64,
              child: InkIllustration(
                slot: 'bookshelf.comic.empty',
                width: 96,
                height: 64,
              ),
            )
          else
            Icon(AppGlyph.heart, size: 64, color: cs.onSurfaceVariant),
          const SizedBox(height: AppSpacing.lg),
          Text(
            l10n.bookshelfEmpty,
            style: tt.titleMedium?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            l10n.goFindSomething(l10n.comicLabel),
            style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.lg),
          FilledButton.tonalIcon(
            onPressed: _load,
            icon: const Icon(AppGlyph.refresh),
            label: Text(l10n.refreshButton),
          ),
        ],
      ),
    );
  }

  String _noFilteredMessage(AppLocalizations l10n) {
    if (_showUpdateOnly && _showUnread) {
      return l10n.noComicUpdatesOrUnread;
    }
    return _showUnread ? l10n.noUnreadComics : l10n.noComicUpdates;
  }

  Widget _buildNoUpdates(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (InkTheme.maybeOf(context) != null)
            const SizedBox(
              width: 80,
              height: 48,
              child: InkIllustration(
                slot: 'bookshelf.comic.filtered',
                width: 80,
                height: 48,
              ),
            )
          else
            Icon(AppGlyph.caughtUp, size: 48, color: cs.onSurfaceVariant),
          const SizedBox(height: AppSpacing.md),
          Text(
            _noFilteredMessage(l10n),
            style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _buildComicGrid(BuildContext context, double hp) {
    final filter = _filter;
    final filtered = filter.apply(_items);
    if (filtered.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: InkTheme.maybeOf(context) == null,
        child: _buildNoUpdates(context),
      );
    }
    final skeletonCount = _loadingMore ? 6 : 0;
    final totalCount = filtered.length + skeletonCount;
    return SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: hp),
      sliver: SliverGrid(
        delegate: SliverChildBuilderDelegate((_, i) {
          if (i >= filtered.length) {
            return const ComicCardSkeleton();
          }
          final item = filtered[i];
          final state = _readState(item);
          final heroTagBase = ComicHeroTags.base(
            scope: filter.isActive ? 'bookshelf-updates' : 'bookshelf',
            pathWord: item.comic.pathWord,
            index: i,
          );
          return Stack(
            children: [
              ComicCard(
                comic: item.comic,
                heroTagBase: heroTagBase,
                onTap: () => _openComicDetail(item, heroTagBase),
              ),
              if (state == BookshelfReadState.hasUpdate)
                const UpdateBadge()
              else if (state == BookshelfReadState.unread)
                const UnreadBadge(),
            ],
          );
        }, childCount: totalCount),
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: ScreenLayout.cardExtent(
            MediaQuery.sizeOf(context).width,
          ),
          childAspectRatio: 0.55,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
        ),
      ),
    );
  }

  Future<void> _openComicDetail(BookshelfItem item, String heroTagBase) async {
    final generation = _loadGeneration;
    final pathWord = item.comic.pathWord;
    await context.pushNamed(
      AppRoutes.comicDetail,
      pathParameters: {'pathWord': pathWord},
      extra: ComicDetailExtra(
        initialComic: item.comic,
        heroTagBase: heroTagBase,
        lastBrowseId: item.lastBrowseId,
        lastBrowseName: item.lastBrowseName,
      ),
    );
    if (!_isCurrent(generation)) return;
    if (_user.bookshelfManualRefresh) {
      await _reloadLocalChapters();
      return;
    }

    await _refreshLoaded();
    if (!mounted) return;
    await _reloadLocalChapters();
  }
}
