part of '../local_comics_page.dart';

extension _LocalComicLayout on _LocalComicDetailPageState {
  List<Widget> _buildInfoSlivers(
    LocalComicInfo info,
    ColorScheme cs,
    TextTheme tt,
  ) {
    final comic = info.comic;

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
                borderRadius: AppRadius.resolve(context, AppRadius.mdR),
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
                    ?buildComicDetailChips(
                      context,
                      comic,
                      cs,
                      displayLabel: (data) => jsonString(data, 'display'),
                    ),
                    ?buildComicDetailStats(context, comic),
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
}
