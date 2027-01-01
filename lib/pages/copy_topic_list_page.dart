import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../l10n/app_localizations.dart';
import '../models/comic.dart' hide Theme;
import '../repositories/copy_topic_repository.dart';
import '../routing/route_contracts.dart';
import '../theme/app_glyph.dart';
import '../theme/app_spacing.dart';
import '../utils/screen_layout.dart';
import '../widgets/app_back_button.dart';
import '../widgets/cover_image.dart';
import 'copy_topic_card.dart';
import 'copy_topic_paging.dart';

/// COPY 漫画专题列表。
class CopyTopicListPage extends ConsumerStatefulWidget {
  const CopyTopicListPage({super.key});

  @override
  ConsumerState<CopyTopicListPage> createState() => _CopyTopicListPageState();
}

class _CopyTopicListPageState extends ConsumerState<CopyTopicListPage>
    with CopyTopicPaging<CopyTopicListPage, MangaTopic> {
  @override
  String get logSource => 'copy_topic_list_page';

  @override
  Future<CopyTopicPageData> fetchMore(int offset) =>
      repository.loadTopics(offset: offset);

  @override
  Future<void> load({bool forceRefresh = false}) async {
    setState(resetPaging);
    try {
      final data = await repository.loadTopics(forceRefresh: forceRefresh);
      if (!mounted) return;
      setState(() => acceptFirstPage(data));
    } catch (e, stack) {
      failFirstPage(e, stack);
    }
  }

  void _openTopic(MangaTopic topic) {
    if (topic.pathWord.isEmpty) return;
    context.pushNamed(
      AppRoutes.copyTopicDetail,
      pathParameters: {'pathWord': topic.pathWord},
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final hp = ScreenLayout.horizontalPadding(MediaQuery.sizeOf(context).width);

    return Scaffold(
      appBar: AppBar(
        leading: AppBackButton.implied(context),
        title: Text(l10n.copyTopics),
      ),
      floatingActionButton: backToTop,
      body: loading ? _buildLoading(hp) : _buildContent(hp),
    );
  }

  Widget _buildLoading(double hp) {
    return ListView.separated(
      padding: EdgeInsets.fromLTRB(hp, 12, hp, 16),
      itemCount: 6,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
      itemBuilder: (_, _) => const CopyTopicSkeleton.list(),
    );
  }

  Widget _buildContent(double hp) {
    return buildResults([
      if (error != null && items.isEmpty)
        errorSliver
      else if (items.isEmpty)
        emptySliver
      else
        SliverPadding(
          padding: EdgeInsets.fromLTRB(hp, 12, hp, 0),
          sliver: SliverList.builder(
            itemCount: items.length,
            itemBuilder: (_, index) {
              final topic = items[index];
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: _CopyTopicCard(
                  topic: topic,
                  onTap: () => _openTopic(topic),
                ),
              );
            },
          ),
        ),
      ...footerSlivers(hp),
    ]);
  }
}

class _CopyTopicCard extends StatelessWidget {
  final MangaTopic topic;
  final VoidCallback onTap;

  const _CopyTopicCard({required this.topic, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return CopyTopicCardFrame(
      cover: CoverImage(url: topic.cover),
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  topic.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: tt.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                ),
                if (topic.period.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    topic.period,
                    style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Icon(AppGlyph.more, color: cs.onSurfaceVariant),
        ],
      ),
    );
  }
}
