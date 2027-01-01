part of '../bookshelf_page.dart';

extension _BookshelfGrids on _BookshelfPageState {
  Widget _buildComicGrid(BuildContext context, double hp) {
    final filter = _filter;
    final filtered = filter.apply(_items);
    if (filtered.isEmpty) {
      return SliverBookshelfEmptyState.filtered(
        novel: isNovelShelf,
        showUpdateOnly: filter.showUpdateOnly,
        showUnread: filter.showUnread,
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
