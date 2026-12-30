part of '../comic_detail_page.dart';

/// 两类详情共用固定槽位。实影在槽内，亮度过滤只作用于封面内容。
class DetailCover extends StatelessWidget {
  const DetailCover({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final image = CoverBrightnessFilter(child: child);
    return SizedBox(
      width: 120,
      height: 160,
      child: InkTheme.maybeOf(context) == null
          ? ClipRRect(borderRadius: AppRadius.mdR, child: image)
          : ComicCardSurface(child: image),
    );
  }
}

/// 书名优先占宽，只有行末留白放得下时才画。
class DetailTitle extends StatelessWidget {
  const DetailTitle({super.key, required this.name, required this.slot});
  final String name;
  final String slot;

  @override
  Widget build(BuildContext context) {
    final title = Text(
      name,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(
        context,
      ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
    );
    if (InkTheme.maybeOf(context) == null) return title;
    return LayoutBuilder(
      builder: (_, constraints) => Row(
        children: [
          ConstrainedBox(constraints: constraints.loosen(), child: title),
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: InkIllustration(
                slot: slot,
                width: 40,
                height: 20,
                optional: true,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

extension _ComicDetailSlivers on _ComicDetailPageState {
  Widget _buildComicInfo(ColorScheme cs, TextTheme tt, Comic comic) {
    final authors = comic.authors
        .where((author) => author.name.trim().isNotEmpty)
        .toList();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── 漫画信息卡片 ──
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _hero(
                ComicHeroTags.cover,
                DetailCover(
                  child: CoverImage(
                    url: comic.cover,
                    width: 120,
                    height: 160,
                    placeholder: ColoredBox(color: cs.surfaceContainerHighest),
                    errorWidget: Container(
                      color: cs.surfaceContainerHighest,
                      child: Icon(
                        Icons.broken_image,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DetailTitle(name: comic.name, slot: 'comic.detail.title'),
                    const SizedBox(height: AppSpacing.sm),
                    if (authors.isNotEmpty ||
                        comic.status != null ||
                        comic.region != null ||
                        comic.themes.isNotEmpty)
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final author in authors)
                            AuthorChip(
                              author: author,
                              onTap: () => _openAuthorWorks(author),
                            ),
                          if (comic.status != null)
                            InfoChip(
                              icon: Icons.timelapse,
                              label: comic.status!['display'] ?? '',
                              color: cs.primaryContainer,
                              textColor: cs.onPrimaryContainer,
                            ),
                          if (comic.region != null)
                            InfoChip(
                              icon: Icons.public,
                              label: comic.region!['display'] ?? '',
                              color: cs.secondaryContainer,
                              textColor: cs.onSecondaryContainer,
                            ),
                          for (final theme in comic.themes)
                            ThemeChip(
                              theme: theme,
                              onTap: () => _openThemeWorks(theme),
                              color: cs.tertiaryContainer,
                              textColor: cs.onTertiaryContainer,
                            ),
                        ],
                      ),
                    if (comic.popular > 0) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Icon(
                            Icons.local_fire_department,
                            size: 14,
                            color: cs.primary,
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Text(
                            formatPopularCount(context, comic.popular),
                            style: tt.labelSmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (comic.datetimeUpdated != null) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Row(
                        children: [
                          Icon(
                            Icons.update,
                            size: 14,
                            color: cs.onSurfaceVariant,
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Text(
                            TimeFormat.relativeOf(
                              comic.datetimeUpdated!,
                              AppLocalizations.of(context)!,
                            ),
                            style: tt.labelSmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        // ── 简介 ──（横屏左栏空间充裕，默认展开；竖屏仍折叠 3 行）
        if (comic.brief != null && comic.brief!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Builder(
              builder: (context) {
                final expanded =
                    _briefExpanded ||
                    comicDetailUsesTwoPane(MediaQuery.sizeOf(context));
                return BookBrief(
                  text: comic.brief!,
                  expanded: expanded,
                  onToggle: () =>
                      _setState(() => _briefExpanded = !_briefExpanded),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildDetailActionRow(Comic comic) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
    child: _buildDetailActions(comic),
  );

  List<Widget> _buildChapterControls(ColorScheme cs, Comic comic) {
    final paged = _totalPages > 1;
    final ink = InkTheme.maybeOf(context);
    final groups = comic.groups?.isNotEmpty == true
        ? _buildGroupSegments(comic)
        : null;
    const groupPadding = EdgeInsets.fromLTRB(
      AppSpacing.lg,
      AppSpacing.md,
      AppSpacing.lg,
      0,
    );
    return [
      if (paged && groups != null)
        Padding(padding: groupPadding, child: groups),
      Padding(
        padding: paged
            ? const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.sm,
              )
            : groupPadding,
        child: Row(
          children: [
            if (!paged)
              Expanded(child: groups ?? const SizedBox.shrink())
            else
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: List.generate(_totalPages, (i) {
                      final isSelected = i == _chapterPage;
                      final pageButtonShape = RoundedRectangleBorder(
                        borderRadius: ink == null
                            ? AppRadius.mdR
                            : BorderRadius.zero,
                      );
                      return isSelected
                          ? FilledButton(
                              onPressed: () {},
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(38, 38),
                                maximumSize: const Size(38, 38),
                                fixedSize: const Size(38, 38),
                                padding: EdgeInsets.zero,
                                backgroundColor: cs.primary,
                                foregroundColor: cs.onPrimary,
                                disabledBackgroundColor: cs.primary,
                                disabledForegroundColor: cs.onPrimary,
                                shape: pageButtonShape,
                                tapTargetSize: MaterialTapTargetSize.padded,
                                visualDensity: VisualDensity.standard,
                              ),
                              child: Text('${i + 1}'),
                            )
                          : FilledButton.tonal(
                              onPressed: () => _loadChapterPage(page: i),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(38, 38),
                                maximumSize: const Size(38, 38),
                                fixedSize: const Size(38, 38),
                                padding: EdgeInsets.zero,
                                backgroundColor: cs.surfaceContainerHigh,
                                foregroundColor: cs.onSurfaceVariant,
                                shape: pageButtonShape,
                                side: BorderSide(
                                  color: ink?.border ?? controlOutlineColor(cs),
                                  width: ink == null ? 0.5 : 1,
                                ),
                                tapTargetSize: MaterialTapTargetSize.padded,
                                visualDensity: VisualDensity.standard,
                              ),
                              child: Text('${i + 1}'),
                            );
                    }),
                  ),
                ),
              ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 160),
              child: _refreshingComic
                  ? const Padding(
                      key: ValueKey('comic_detail_refreshing'),
                      padding: EdgeInsets.only(left: 8),
                      child: SizedBox.square(
                        dimension: 38,
                        child: Center(
                          child: SizedBox.square(
                            dimension: 22,
                            child: ExpressiveLoadingIndicator(),
                          ),
                        ),
                      ),
                    )
                  : const SizedBox.shrink(
                      key: ValueKey('comic_detail_not_refreshing'),
                    ),
            ),
            _buildChapterListActions(cs),
          ],
        ),
      ),
      _buildDownloadToolbar(),
    ];
  }

  List<Widget> _buildChapterSlivers() {
    return [
      if (_loadingChapters &&
          (!_keepShowingCachedChapters || _chapters.isEmpty))
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: ExpressiveLoadingIndicator()),
          ),
        )
      else if (_chapters.isNotEmpty)
        _buildChapterGrid(),
      SliverPadding(
        padding: EdgeInsets.only(bottom: _readingActionsBottomPadding),
      ),
    ];
  }

  Widget _buildChapterGrid() {
    final chapters = _displayChapters;
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      sliver: SliverGrid(
        key: _chapterGridKey,
        delegate: SliverChildBuilderDelegate(
          (_, i) => _buildChapterCard(chapters[i]),
          childCount: chapters.length,
        ),
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 150,
          mainAxisExtent: chapterTileExtent(
            MediaQuery.textScalerOf(context).scale(1),
          ),
          mainAxisSpacing: 6,
          crossAxisSpacing: 6,
        ),
      ),
    );
  }
}
