import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../models/comic.dart' hide Theme;
import '../routing/route_contracts.dart';
import '../theme/app_spacing.dart';
import '../utils/screen_layout.dart';
import '../widgets/back_to_top_button.dart';
import '../widgets/comic_card_skeleton.dart';
import '../widgets/comic_hero_tags.dart';
import '../widgets/load_more_footer.dart';
import 'home_page.dart' show ComicCard;

/// 热辣排行与推荐的网格和滚动交互。分页守卫、重试和到底判断由各页负责。
mixin ComicListingGrid<W extends StatefulWidget> on State<W> {
  // 卡片按需构建，读取页面当前列表和 Hero 作用域，而非上次 build 的快照。
  List<Comic> get listingComics;
  String get listingScope;

  final _scrollController = ScrollController();
  bool _showBackToTop = false;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _scrollToTop() async {
    if (!_scrollController.hasClients) return;
    await _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  bool _onScroll(ScrollNotification notification, VoidCallback onLoadMore) {
    final metrics = notification.metrics;
    if (metrics.axis == Axis.vertical) {
      final shouldShow = metrics.pixels > 400;
      if (shouldShow != _showBackToTop) {
        setState(() => _showBackToTop = shouldShow);
      }
    }
    // 首屏不满时不自动翻页，仍可用页尾按钮手动加载。
    if (metrics.pixels > 0 && metrics.pixels > metrics.maxScrollExtent - 300) {
      onLoadMore();
    }
    return false;
  }

  Widget _buildCard(BuildContext _, int index) {
    if (index >= listingComics.length) return const ComicCardSkeleton();
    final comic = listingComics[index];
    final heroTagBase = ComicHeroTags.base(
      scope: listingScope,
      pathWord: comic.pathWord,
      index: index,
    );
    return ComicCard(
      comic: comic,
      heroTagBase: heroTagBase,
      onTap: () => context.pushNamed(
        AppRoutes.comicDetail,
        pathParameters: {'pathWord': comic.pathWord},
        extra: ComicDetailExtra(initialComic: comic, heroTagBase: heroTagBase),
      ),
    );
  }

  Widget buildComicListing({
    required PreferredSizeWidget appBar,
    required bool loading,
    required bool loadingMore,
    required VoidCallback onLoadMore,
    required String? loadMoreLabel,
    required String? loadMoreError,
    Widget? errorBody,
    Widget? empty,
  }) {
    final screenWidth = MediaQuery.of(context).size.width;
    final hp = ScreenLayout.horizontalPadding(screenWidth);
    final gridDelegate = SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: ScreenLayout.cardExtent(screenWidth),
      childAspectRatio: 0.55,
      mainAxisSpacing: AppSpacing.md,
      crossAxisSpacing: AppSpacing.md,
    );
    // 推荐的首屏错误替换整个正文；排行的错误与空态都在滚动区内。
    final Widget body;
    if (errorBody != null) {
      body = errorBody;
    } else if (loading) {
      body = GridView.builder(
        padding: EdgeInsets.symmetric(horizontal: hp, vertical: AppSpacing.md),
        itemCount: 21,
        gridDelegate: gridDelegate,
        itemBuilder: (_, _) => const ComicCardSkeleton(),
      );
    } else {
      body = NotificationListener<ScrollNotification>(
        onNotification: (n) => _onScroll(n, onLoadMore),
        child: CustomScrollView(
          controller: _scrollController,
          slivers: [
            if (listingComics.isEmpty && empty != null)
              SliverFillRemaining(hasScrollBody: false, child: empty)
            else
              SliverPadding(
                padding: EdgeInsets.fromLTRB(hp, AppSpacing.md, hp, 0),
                sliver: SliverGrid(
                  gridDelegate: gridDelegate,
                  delegate: SliverChildBuilderDelegate(
                    _buildCard,
                    childCount: listingComics.length + (loadingMore ? 6 : 0),
                  ),
                ),
              ),
            if (loadMoreLabel case final label?)
              SliverToBoxAdapter(
                child: LoadMoreFooter(
                  loading: loadingMore,
                  onPressed: onLoadMore,
                  label: label,
                  detail: loadMoreError,
                  horizontalPadding: hp,
                ),
              ),
            const SliverPadding(
              padding: EdgeInsets.only(bottom: AppSpacing.lg),
            ),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: appBar,
      floatingActionButton: _showBackToTop
          ? BackToTopButton(onPressed: _scrollToTop)
          : null,
      body: body,
    );
  }
}
