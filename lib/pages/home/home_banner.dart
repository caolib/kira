part of '../home_page.dart';

// ── Banner ──

double _bannerImageHeight(double width) =>
    (width / (16 / 9)).clamp(140.0, 240.0);

class _MangaBannerItem {
  final String cover;
  final String title;
  final String brief;
  final Comic? comic;

  const _MangaBannerItem({
    required this.cover,
    required this.title,
    required this.brief,
    this.comic,
  });

  factory _MangaBannerItem.fromBanner(MangaBanner banner) {
    final comic = banner.comic;
    final title = comic != null && comic.name.isNotEmpty
        ? comic.name
        : banner.brief;
    return _MangaBannerItem(
      cover: banner.cover.isNotEmpty ? banner.cover : (comic?.cover ?? ''),
      title: title,
      brief: banner.brief,
      comic: comic,
    );
  }
}

class _MangaBannerCarousel extends StatefulWidget {
  final List<_MangaBannerItem> items;
  final double hp;
  final ValueChanged<Comic> onTap;

  const _MangaBannerCarousel({
    required this.items,
    required this.hp,
    required this.onTap,
  });

  @override
  State<_MangaBannerCarousel> createState() => _MangaBannerCarouselState();
}

class _MangaBannerCarouselState extends State<_MangaBannerCarousel> {
  int _page = 0;

  @override
  void didUpdateWidget(covariant _MangaBannerCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items.length != widget.items.length) _page = 0;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ink = InkTheme.maybeOf(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final bannerWidth = math.max(1.0, constraints.maxWidth - widget.hp * 2);
        // 在轮播动画外排好每一页，整组共用最高一页的高度。
        final inkLayouts = ink == null
            ? null
            : [
                for (final (page, item) in widget.items.indexed)
                  _InkBannerLayout(
                    context,
                    ink: ink,
                    item: item,
                    width: bannerWidth,
                    page: page,
                    count: widget.items.length,
                  ),
              ];
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: widget.hp),
          child: Column(
            children: [
              SizedBox(
                height:
                    inkLayouts
                        ?.map((layout) => layout.height)
                        .reduce(math.max) ??
                    _bannerImageHeight(bannerWidth) + 8,
                child: CrossfadeCarousel(
                  itemCount: widget.items.length,
                  onPageChanged: (page) => setState(() => _page = page),
                  itemBuilder: (_, i, imageScale) {
                    final item = widget.items[i];
                    final card = _MangaBannerCard(
                      item: item,
                      imageScale: imageScale,
                      onTap: item.comic == null
                          ? null
                          : () => widget.onTap(item.comic!),
                      inkLayout: inkLayouts?[i],
                    );
                    if (inkLayouts != null) return card;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: AspectRatio(aspectRatio: 16 / 9, child: card),
                    );
                  },
                ),
              ),
              if (widget.items.length > 1 && ink == null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < widget.items.length; i++)
                        AnimatedContainer(
                          duration: adaptiveDuration(
                            context,
                            const Duration(milliseconds: 180),
                          ),
                          width: i == _page % widget.items.length ? 16 : 6,
                          height: 6,
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          decoration: BoxDecoration(
                            color: i == _page % widget.items.length
                                ? cs.primary
                                : cs.onSurfaceVariant.withValues(alpha: 0.35),
                            borderRadius: AppRadius.fullR,
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _MangaBannerCard extends StatelessWidget {
  final _MangaBannerItem item;
  final VoidCallback? onTap;
  final double imageScale;
  final _InkBannerLayout? inkLayout;

  const _MangaBannerCard({
    required this.item,
    required this.onTap,
    required this.imageScale,
    required this.inkLayout,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final image = Transform.scale(
      scale: imageScale,
      child: CoverBrightnessFilter(
        child: CoverImage(
          url: item.cover,
          placeholder: const _ImagePlaceholder(icon: AppGlyph.cover),
          errorWidget: const _ImagePlaceholder(icon: AppGlyph.brokenCover),
        ),
      ),
    );
    if (inkLayout case final layout?) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: _InkMangaBanner(layout: layout, image: image),
      );
    }
    final cs = theme.colorScheme;
    final tt = theme.textTheme;
    final isDark = cs.brightness == Brightness.dark;
    final titleColor = isDark ? cs.onSurface : Colors.white;
    final briefColor = isDark
        ? cs.onSurfaceVariant
        : Colors.white.withValues(alpha: 0.85);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ComicCardSurface(
        child: Stack(
          fit: StackFit.expand,
          children: [
            image,
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.72),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 14,
              right: 14,
              bottom: 12,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (item.title.isNotEmpty)
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tt.titleMedium?.copyWith(
                        color: titleColor,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  if (item.brief.isNotEmpty && item.brief != item.title) ...[
                    const SizedBox(height: 2),
                    Text(
                      item.brief,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tt.bodySmall?.copyWith(color: briefColor),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
