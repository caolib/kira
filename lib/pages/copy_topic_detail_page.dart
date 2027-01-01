import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../l10n/app_localizations.dart';
import '../models/comic.dart' hide Theme;
import '../repositories/copy_topic_repository.dart';
import '../routing/route_contracts.dart';
import '../theme/app_spacing.dart';
import '../utils/screen_layout.dart';
import '../widgets/app_back_button.dart';
import '../widgets/comic_card_skeleton.dart';
import '../widgets/comic_hero_tags.dart';
import '../widgets/cover_image.dart';
import 'copy_topic_card.dart';
import 'copy_topic_paging.dart';
import 'home_page.dart' show ComicCard;

/// COPY 专题详情及其漫画列表。
class CopyTopicDetailPage extends ConsumerStatefulWidget {
  final String pathWord;

  const CopyTopicDetailPage({super.key, required this.pathWord});

  @override
  ConsumerState<CopyTopicDetailPage> createState() =>
      _CopyTopicDetailPageState();
}

class _CopyTopicDetailPageState extends ConsumerState<CopyTopicDetailPage>
    with CopyTopicPaging<CopyTopicDetailPage, Comic> {
  static const _pageSize = 20;

  MangaTopic? _topic;

  String get _scope => 'copy-topic-${widget.pathWord}';

  @override
  String get logSource => 'copy_topic_detail_page';

  @override
  Future<CopyTopicComicPageData> fetchMore(int offset) =>
      repository.loadTopicComics(widget.pathWord, offset: offset);

  @override
  Future<void> load({bool forceRefresh = false}) async {
    setState(() {
      resetPaging();
      _topic = null;
    });
    try {
      final topic = await repository.loadTopic(
        widget.pathWord,
        forceRefresh: forceRefresh,
      );
      final data = await repository.loadTopicComics(
        widget.pathWord,
        forceRefresh: forceRefresh,
      );
      if (!mounted) return;
      setState(() {
        _topic = topic;
        acceptFirstPage(data);
      });
    } catch (e, stack) {
      failFirstPage(e, stack);
    }
  }

  void _openComic(Comic comic, String heroTagBase) {
    context.pushNamed(
      AppRoutes.comicDetail,
      pathParameters: {'pathWord': comic.pathWord},
      extra: ComicDetailExtra(initialComic: comic, heroTagBase: heroTagBase),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final hp = ScreenLayout.horizontalPadding(screenWidth);
    final cardExtent = ScreenLayout.cardExtent(screenWidth);
    final gridDelegate = SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: cardExtent,
      childAspectRatio: 0.55,
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
    );

    return Scaffold(
      appBar: AppBar(
        leading: AppBackButton.implied(context),
        title: Text(
          _topic?.title ?? l10n.copyTopicComics,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      floatingActionButton: backToTop,
      body: loading
          ? _buildLoading(hp, gridDelegate)
          : _buildContent(hp, gridDelegate),
    );
  }

  Widget _buildLoading(
    double hp,
    SliverGridDelegateWithMaxCrossAxisExtent gridDelegate,
  ) {
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(hp, 12, hp, 12),
          sliver: const SliverToBoxAdapter(child: CopyTopicSkeleton.header()),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(hp, 0, hp, 0),
          sliver: SliverGrid(
            gridDelegate: gridDelegate,
            delegate: SliverChildBuilderDelegate(
              (_, _) => const ComicCardSkeleton(),
              childCount: _pageSize,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildContent(
    double hp,
    SliverGridDelegateWithMaxCrossAxisExtent gridDelegate,
  ) {
    return buildResults([
      if (error != null && _topic == null && items.isEmpty)
        errorSliver
      else ...[
        if (_topic != null)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(hp, 12, hp, 12),
            sliver: SliverToBoxAdapter(child: _CopyTopicHeader(topic: _topic!)),
          ),
        if (items.isEmpty)
          emptySliver
        else
          SliverPadding(
            padding: EdgeInsets.fromLTRB(hp, 0, hp, 0),
            sliver: SliverGrid(
              gridDelegate: gridDelegate,
              delegate: SliverChildBuilderDelegate((_, index) {
                if (index >= items.length) {
                  return const ComicCardSkeleton();
                }
                final comic = items[index];
                final heroTagBase = ComicHeroTags.base(
                  scope: _scope,
                  pathWord: comic.pathWord,
                  index: index,
                );
                return ComicCard(
                  comic: comic,
                  heroTagBase: heroTagBase,
                  onTap: () => _openComic(comic, heroTagBase),
                );
              }, childCount: items.length + (loadingMore ? 6 : 0)),
            ),
          ),
        ...footerSlivers(hp),
      ],
    ]);
  }
}

class _CopyTopicHeader extends StatelessWidget {
  final MangaTopic topic;

  const _CopyTopicHeader({required this.topic});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return CopyTopicCardFrame(
      cover: CoverImage(url: topic.cover),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            topic.title,
            style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          if (topic.period.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              topic.period,
              style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
          ],
          if (topic.brief.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              topic.brief,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }
}
