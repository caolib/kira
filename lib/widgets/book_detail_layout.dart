import 'package:flutter/material.dart';

/// 章节卡片内容高度 = 内边距 12 + 标题行高 16s + 间距 2 + 副标题行高 ~17.5s，
/// 实测约 15.5 + 33.5s（s 为文字缩放），再加安全余量取 18 + 33.5s。
/// 网格 mainAxisExtent 固定 52 时 s≈1.14 起即纵向溢出，
/// 故按缩放推导卡片高度，最低保持 52。
double chapterTileExtent(double textScale) {
  final extent = 18 + 33.5 * textScale;
  return extent > 52 ? extent : 52;
}

/// 详情页是否启用横屏左右分栏：宽 > 高（横屏/宽窗口）且宽度 ≥640。
/// 竖屏（包括平板竖持）维持单列滚动布局。
bool comicDetailUsesTwoPane(Size size) =>
    size.width > size.height && size.width >= 640;

/// 分栏布局左侧信息栏宽度：约为窗口 36%，夹在 300~420 之间，
/// 保证按钮和 chips 不会过窄也不会被拉满整行。
double comicDetailInfoPaneWidth(Size size) =>
    (size.width * 0.36).clamp(300.0, 420.0);

/// 本地漫画和小说共用滚动布局：窄屏连排，宽屏的作品信息与目录独立滚动。
Widget buildLocalDetailContent(
  BuildContext context, {
  required List<Widget> infoSlivers,
  required List<Widget> catalogSlivers,
}) {
  final size = MediaQuery.sizeOf(context);
  if (!comicDetailUsesTwoPane(size)) {
    return CustomScrollView(slivers: [...infoSlivers, ...catalogSlivers]);
  }
  final cs = Theme.of(context).colorScheme;
  return Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(
        width: comicDetailInfoPaneWidth(size),
        child: CustomScrollView(slivers: infoSlivers),
      ),
      VerticalDivider(
        width: 1,
        thickness: 1,
        color: cs.outlineVariant.withValues(alpha: 0.6),
      ),
      Expanded(child: CustomScrollView(slivers: catalogSlivers)),
    ],
  );
}
