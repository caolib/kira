part of '../local_comics_page.dart';

extension _LocalComicLayout on _LocalComicDetailPageState {
  // 宽屏与漫画详情页同款双栏：左侧封面信息和简介，右侧章节分组和网格。
  Widget _buildDetailLayout(
    Size size,
    ColorScheme cs, {
    required List<Widget> infoSlivers,
    required List<Widget> chapterSlivers,
  }) {
    if (!comicDetailUsesTwoPane(size)) {
      return CustomScrollView(slivers: [...infoSlivers, ...chapterSlivers]);
    }
    final leftWidth = comicDetailInfoPaneWidth(size);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: leftWidth,
          child: CustomScrollView(slivers: infoSlivers),
        ),
        VerticalDivider(
          width: 1,
          thickness: 1,
          color: cs.outlineVariant.withValues(alpha: 0.6),
        ),
        Expanded(child: CustomScrollView(slivers: chapterSlivers)),
      ],
    );
  }

  List<Widget> _buildInfoSlivers(
    LocalComicInfo info,
    ColorScheme cs,
    TextTheme tt,
    AppLocalizations l10n,
  ) {
    final comic = info.comic;
    final authors = comic.authors
        .where((author) => author.name.trim().isNotEmpty)
        .toList();

    return <Widget>[
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          // 信息卡与漫画详情页同款：作者/状态/地区/主题 chips、热度、更新时间；
          // 以下载的 comic.json 实际包含的字段为准，缺失的行不显示。
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: AppRadius.mdR,
                child: SizedBox(
                  width: 120,
                  height: 160,
                  child:
                      info.coverPath != null &&
                          File(info.coverPath!).existsSync()
                      ? CoverBrightnessFilter(
                          child: Image.file(
                            File(info.coverPath!),
                            fit: BoxFit.cover,
                          ),
                        )
                      : Container(
                          color: cs.surfaceContainerHighest,
                          child: Icon(
                            AppGlyph.brokenCover,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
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
                              icon: AppGlyph.recent,
                              label: comic.status!['display']?.toString() ?? '',
                              color: cs.primaryContainer,
                              textColor: cs.onPrimaryContainer,
                            ),
                          if (comic.region != null)
                            InfoChip(
                              icon: AppGlyph.region,
                              label: comic.region!['display']?.toString() ?? '',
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
                          Icon(AppGlyph.heat, size: 14, color: cs.primary),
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
                    if (comic.datetimeUpdated != null &&
                        comic.datetimeUpdated!.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Row(
                        children: [
                          Icon(
                            AppGlyph.updated,
                            size: 14,
                            color: cs.onSurfaceVariant,
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Text(
                            TimeFormat.relativeOf(comic.datetimeUpdated!, l10n),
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
      ),
      if (comic.brief != null && comic.brief!.isNotEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            // 与漫画详情页一致：竖屏默认折叠 3 行，点击展开/收起；
            // 宽屏左栏空间充裕，默认展开。
            child: Builder(
              builder: (context) {
                final expanded =
                    _briefExpanded ||
                    comicDetailUsesTwoPane(MediaQuery.sizeOf(context));
                return GestureDetector(
                  onTap: _toggleBrief,
                  child: Text(
                    comic.brief!,
                    maxLines: expanded ? null : 3,
                    overflow: expanded ? null : TextOverflow.ellipsis,
                    style: tt.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
    ];
  }

  void _openAuthorWorks(comic_model.Author author) {
    final authorPathWord = author.pathWord.trim();
    if (authorPathWord.isEmpty) {
      showToast(
        context,
        AppLocalizations.of(context)!.comicDetailAuthorUnavailable,
        isError: true,
      );
      return;
    }

    final authorName = author.name.trim().isEmpty
        ? authorPathWord
        : author.name.trim();
    context.pushNamed(
      AppRoutes.ranking,
      extra: RankingExtra(
        authorPathWord: authorPathWord,
        authorName: authorName,
      ),
    );
  }

  void _openThemeWorks(comic_model.Theme theme) {
    final themePathWord = theme.pathWord.trim();
    if (themePathWord.isEmpty) {
      showToast(
        context,
        AppLocalizations.of(context)!.comicDetailThemeUnavailable,
        isError: true,
      );
      return;
    }

    final themeName = theme.name.trim().isEmpty
        ? themePathWord
        : theme.name.trim();
    context.pushNamed(
      AppRoutes.ranking,
      extra: RankingExtra(themePathWord: themePathWord, themeName: themeName),
    );
  }
}
