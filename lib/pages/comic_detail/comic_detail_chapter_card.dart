part of '../comic_detail_page.dart';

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

/// 详情页章节卡片：标题 + 可选状态副标题的紧凑卡片。
/// 在网格中使用时必须以 [chapterTileExtent] 的返回值作为 mainAxisExtent，
/// 否则大字号/高显示缩放下内容会纵向溢出。
class ChapterCard extends StatelessWidget {
  final String name;
  final String? subtitle;
  final bool isSelected;
  final bool isLastRead;
  final bool isLocateHighlighted;
  final bool isRead;
  final bool isDownloaded;
  final double? progressRatio;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const ChapterCard({
    super.key,
    required this.name,
    this.subtitle,
    required this.isSelected,
    required this.isLastRead,
    this.isLocateHighlighted = false,
    required this.isRead,
    required this.isDownloaded,
    required this.onTap,
    this.onLongPress,
    this.progressRatio,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final tt = theme.textTheme;
    final brightness = theme.brightness;
    final ink = InkTheme.maybeOf(context);
    final radius = ink == null ? AppRadius.mdR : BorderRadius.zero;
    final marked = ink != null && isLastRead;
    // 下载多选优先使用原选中底色，书签仍标识上次读到的位置。
    final inverted = marked && !isSelected;
    final borderColor = ink == null
        ? cs.outlineVariant.withValues(
            alpha: brightness == Brightness.dark ? 0.22 : 0.45,
          )
        : marked
        ? ink.solid
        : cs.outlineVariant;

    final backgroundColor = isSelected
        ? cs.secondaryContainer
        : inverted
        ? ink.solid
        : isLastRead
        ? cs.primaryContainer
        : isRead
        ? Color.alphaBlend(
            cs.primary.withValues(
              alpha: brightness == Brightness.dark ? 0.16 : 0.08,
            ),
            cs.surfaceContainerLow,
          )
        : cs.surfaceContainerLow;
    final foregroundColor = isSelected
        ? cs.onSecondaryContainer
        : inverted
        ? ink.onSolid
        : isLastRead
        ? cs.onPrimaryContainer
        : isRead
        ? cs.onSurface.withValues(
            alpha: brightness == Brightness.dark ? 0.70 : 0.62,
          )
        : cs.onSurface;
    final subtitleColor = isSelected || inverted
        ? foregroundColor.withValues(alpha: 0.8)
        : isRead && !isLastRead
        ? cs.onSurfaceVariant.withValues(
            alpha: brightness == Brightness.dark ? 0.72 : 0.62,
          )
        : cs.onSurfaceVariant;

    return AnimatedContainer(
      duration: adaptiveDuration(context, const Duration(milliseconds: 160)),
      foregroundDecoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(
          color: (inverted ? ink.onSolid : cs.primary).withValues(
            alpha: isLocateHighlighted ? 1 : 0,
          ),
          width: 2,
        ),
      ),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: radius,
        border: Border.all(
          color: isSelected ? cs.primary : borderColor,
          width: isSelected ? (ink == null ? 1.4 : 2) : (ink == null ? 0.6 : 1),
        ),
        boxShadow: AppShadows.chapter(context),
      ),
      child: Stack(
        children: [
          Material(
            color: Colors.transparent,
            borderRadius: radius,
            child: InkWell(
              borderRadius: radius,
              onTap: onTap,
              onLongPress: onLongPress,
              child: Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: marked ? 16 : 8,
                    vertical: 6,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: tt.bodySmall?.copyWith(
                          color: foregroundColor,
                          fontWeight: isLastRead || isSelected
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                      if (subtitle case final subtitle?) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: tt.labelSmall?.copyWith(
                            color: subtitleColor,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (marked)
            Positioned(
              top: 0,
              left: 2,
              child: IgnorePointer(
                child: Icon(
                  AppGlyph.chapterMarker,
                  color: foregroundColor,
                  size: 15,
                ),
              ),
            ),
          if (isDownloaded)
            Positioned(
              top: 4,
              right: 4,
              child: IgnorePointer(child: _DownloadedBadge(inverted: inverted)),
            ),
          if (progressRatio != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: ClipRRect(
                borderRadius: ink != null
                    ? BorderRadius.zero
                    : const BorderRadius.vertical(bottom: Radius.circular(10)),
                child: LinearProgressIndicator(
                  minHeight: 3,
                  value: progressRatio,
                  color: inverted ? ink.onSolid : null,
                  backgroundColor: inverted
                      ? ink.onSolid.withValues(alpha: .32)
                      : null,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DownloadedBadge extends StatelessWidget {
  const _DownloadedBadge({required this.inverted});

  final bool inverted;

  @override
  Widget build(BuildContext context) {
    final ink = InkTheme.maybeOf(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: inverted ? ink?.onSolid : ink?.success ?? Colors.green,
        shape: BoxShape.circle,
      ),
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Icon(
          AppGlyph.check,
          size: 12,
          color: inverted ? ink?.success : ink?.onSolid ?? Colors.white,
        ),
      ),
    );
  }
}
