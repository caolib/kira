part of '../home_page.dart';

/// 书名笔刷跨在画面下沿，旁白单独占位。只有图框里的封面随轮播缩放。
class _InkBannerLayout {
  _InkBannerLayout(
    BuildContext context, {
    required this.ink,
    required _MangaBannerItem item,
    required this.width,
    required this.page,
    required this.count,
  }) : title = item.title.trim(),
       brief = item.brief.trim() == item.title.trim() ? '' : item.brief.trim() {
    final theme = Theme.of(context).textTheme;
    final defaults = DefaultTextStyle.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final heightFactor =
        MediaQuery.maybeLineHeightScaleFactorOverrideOf(context) ?? 1.12;
    final bold = MediaQuery.boldTextOf(context);
    final long = title.characters.length > 7;
    final font = long
        ? (width * .072).clamp(20.0, 26.0)
        : (width * .096).clamp(23.0, 36.0);
    titleStyle = defaults.style
        .merge(theme.headlineMedium)
        .copyWith(
          color: ink.onSolid,
          fontSize: font,
          height: heightFactor,
          fontWeight: bold ? FontWeight.bold : FontWeight.w900,
          fontStyle: FontStyle.italic,
        );
    captionStyle = defaults.style
        .merge(theme.labelLarge)
        .copyWith(
          fontSize: 13,
          height: heightFactor,
          letterSpacing: MediaQuery.maybeLetterSpacingOverrideOf(context),
          fontWeight: bold ? FontWeight.bold : FontWeight.w800,
          color: ink.ink,
        );

    final imageHeight = _bannerImageHeight(width);
    final captionBounds = BoxConstraints(
      maxWidth: math.max(0, width * .2 - railSpacing.horizontal),
      maxHeight: imageHeight * .76,
    );
    // 字数只用于跳过长文。竖排逐行取整，末行也要放得进窄栏。
    if (brief.isNotEmpty &&
        brief.characters.length * scaler.scale(13) <= captionBounds.maxHeight &&
        !brief.contains(RegExp(r'[a-zA-Z0-9\s]'))) {
      final text = brief.characters.join('\n');
      final painter = TextPainter(
        text: TextSpan(text: text, style: captionStyle),
        textDirection: Directionality.of(context),
        textScaler: scaler,
        locale: Localizations.maybeLocaleOf(context),
        textHeightBehavior:
            defaults.textHeightBehavior ??
            DefaultTextHeightBehavior.maybeOf(context),
      )..layout();
      final insets = verticalPadding.add(border.dimensions);
      if (captionBounds.deflate(insets).isSatisfiedBy(painter.size)) {
        verticalText = text;
        railWidth = painter.width + insets.horizontal + railSpacing.horizontal;
      }
      painter.dispose();
    }
    frameHeight = _bannerImageHeight(width - railWidth);
    titleLineHeight = (scaler.scale(font) * heightFactor).ceilToDouble();
    final panelHeight = title.isEmpty
        ? frameHeight
        : titleCenter +
              (titlePadding.vertical + titleLineHeight) / 2 +
              tiltSpace;
    final captionHeight = horizontalBrief
        ? (scaler.scale(13) * heightFactor).ceilToDouble() +
              captionPadding.vertical +
              border.dimensions.vertical
        : 0.0;
    final pagerHeight = count > 1
        ? (scaler.scale(14) * heightFactor).ceilToDouble()
        : 0.0;
    footerHeight = math.max(captionHeight, pagerHeight);
    height =
        panelHeight +
        (footerHeight > 0 ? footerHeight + footerPadding.vertical : 0);
  }

  final InkTheme ink;
  final String title;
  final String brief;
  final double width;
  final int page;
  final int count;
  late final TextStyle titleStyle;
  late final TextStyle captionStyle;
  late final double titleLineHeight;
  late final double frameHeight;
  late final double footerHeight;
  late final double height;
  late final border = Border.all(color: ink.border, width: 1.5);
  String? verticalText;
  double railWidth = 0;

  bool get horizontalBrief => brief.isNotEmpty && verticalText == null;
  double get titleCenter => frameHeight - ComicCardSurface.inkBottomInset;

  // 绕笔刷中心旋转，两端各留半个倾斜跨度。
  static const tiltSpace = AppSpacing.sm / 2;
  static const titlePadding = EdgeInsets.fromLTRB(12, 6, 18, 8);
  static const captionPadding = EdgeInsets.symmetric(
    horizontal: 8,
    vertical: 4,
  );
  static const verticalPadding = EdgeInsets.symmetric(
    horizontal: 5,
    vertical: 8,
  );
  static const railSpacing = EdgeInsets.only(left: 6, right: 2);
  static const footerPadding = EdgeInsets.fromLTRB(2, 3, 2, 4);
}

class _InkMangaBanner extends StatelessWidget {
  const _InkMangaBanner({required this.layout, required this.image});

  final _InkBannerLayout layout;
  final Widget image;

  Widget _caption() {
    final vertical = layout.verticalText != null;
    return Container(
      padding: vertical
          ? _InkBannerLayout.verticalPadding
          : _InkBannerLayout.captionPadding,
      decoration: BoxDecoration(
        color: layout.ink.paper,
        border: layout.border,
        boxShadow: [
          BoxShadow(color: layout.ink.shadow, offset: const Offset(2, 2)),
        ],
      ),
      child: Text(
        layout.verticalText ?? layout.brief,
        semanticsLabel: layout.brief,
        textAlign: TextAlign.center,
        maxLines: vertical ? null : 1,
        overflow: TextOverflow.ellipsis,
        style: layout.captionStyle,
      ),
    );
  }

  Widget _panel(BuildContext context, BoxConstraints bounds) {
    final ink = layout.ink;
    // 各页共用轮播高度。多出来的空间可供长标题换行，中心仍对齐画面下沿。
    final half = math.min(
      layout.titleCenter,
      bounds.maxHeight - layout.titleCenter,
    );
    final room =
        (half - _InkBannerLayout.tiltSpace) * 2 -
        _InkBannerLayout.titlePadding.vertical;
    return Stack(
      children: [
        SizedBox(
          height: layout.frameHeight,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ComicCardSurface(
                  child: CustomPaint(
                    foregroundPainter: InkPanelScreen(ink.ink, corners: true),
                    child: image,
                  ),
                ),
              ),
              if (layout.verticalText != null)
                SizedBox(
                  width: layout.railWidth,
                  child: Padding(
                    padding: _InkBannerLayout.railSpacing,
                    child: Center(child: _caption()),
                  ),
                ),
            ],
          ),
        ),
        if (layout.title.isNotEmpty)
          Positioned(
            left: AppSpacing.sm,
            right: layout.railWidth + AppSpacing.sm,
            top: layout.titleCenter - half,
            height: half * 2,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Transform.rotate(
                angle: -math.min(.04, AppSpacing.sm / layout.width),
                child: CustomPaint(
                  painter: InkBrushStroke(layout.ink.solid),
                  child: Padding(
                    padding: _InkBannerLayout.titlePadding,
                    child: Text(
                      layout.title,
                      maxLines: room >= layout.titleLineHeight * 2 ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: layout.titleStyle,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ink = layout.ink;
    return ColoredBox(
      color: ink.paper,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: LayoutBuilder(builder: _panel)),
          if (layout.footerHeight > 0)
            Padding(
              padding: _InkBannerLayout.footerPadding,
              child: Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: layout.horizontalBrief ? _caption() : null,
                    ),
                  ),
                  if (layout.count > 1) ...[
                    const SizedBox(width: AppSpacing.sm),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: layout.width * .45,
                        maxHeight: layout.footerHeight,
                      ),
                      child: _InkBannerPager(
                        ink: ink,
                        page: layout.page,
                        count: layout.count,
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _InkBannerPager extends StatelessWidget {
  const _InkBannerPager({
    required this.ink,
    required this.page,
    required this.count,
  });
  final InkTheme ink;
  final int page;
  final int count;

  @override
  Widget build(BuildContext context) {
    String number(int n) => n.toString().padLeft(2, '0');
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerRight,
      child: Padding(
        padding: const EdgeInsets.only(left: 3, right: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (count <= 10)
              Transform(
                transform: Matrix4.skewX(-.35),
                child: Row(
                  children: [
                    for (var i = 0; i < count; i++)
                      Container(
                        width: 11,
                        height: 8,
                        margin: const EdgeInsets.only(right: 3),
                        color: i == page
                            ? ink.solid
                            : ink.ink.withValues(alpha: .22),
                      ),
                  ],
                ),
              ),
            const SizedBox(width: AppSpacing.xs),
            Text(
              '${number(page + 1)} / ${number(count)}',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: ink.ink,
                fontSize: 14,
                height: 1.12,
                fontWeight: FontWeight.w900,
                fontStyle: FontStyle.italic,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
