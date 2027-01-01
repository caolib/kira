part of '../reader_page.dart';

/// Shared button style for chapter divider action buttons.
final _chapterActionButtonStyle = ReaderChrome.outlinedActionStyle;

/// Shared primary button style for "next chapter" actions.
final _chapterPrimaryButtonStyle = ReaderChrome.filledActionStyle;

/// Action buttons shown in chapter dividers: catalog and comments.
class _ChapterDividerActions extends StatelessWidget {
  final int commentCount;
  final VoidCallback onCatalog;
  final VoidCallback onComments;

  const _ChapterDividerActions({
    required this.commentCount,
    required this.onCatalog,
    required this.onComments,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        OutlinedButton.icon(
          onPressed: onCatalog,
          icon: const Icon(AppGlyph.listItems),
          label: Text(l10n.chapterCommentsCatalog),
          style: _chapterActionButtonStyle,
        ),
        OutlinedButton.icon(
          onPressed: onComments,
          icon: const Icon(AppGlyph.comments),
          label: Text(
            commentCount > 0 ? '$commentCount' : l10n.chapterCommentsComment,
          ),
          style: _chapterActionButtonStyle,
        ),
      ],
    );
  }
}

/// 连续阅读中章间「目录/评论条」在竖向滚动模式下的紧凑高度。
/// 最后一话的「加载下一话」位置同样渲染本条（仅按钮行），
/// 追加下一话完成替换时内容不变，不会产生跳动。
const double _chapterBridgeStripHeight = 80;

/// Divider shown between chained chapters in continuous scroll mode.
class _ChapterDivider extends StatelessWidget {
  final int commentCount;
  final bool isHorizontalScroll;
  final double tailExtent;
  final VoidCallback onCatalog;
  final VoidCallback onComments;

  const _ChapterDivider({
    required this.commentCount,
    required this.isHorizontalScroll,
    required this.tailExtent,
    required this.onCatalog,
    required this.onComments,
  });

  @override
  Widget build(BuildContext context) {
    final actions = _ChapterDividerActions(
      commentCount: commentCount,
      onCatalog: onCatalog,
      onComments: onComments,
    );

    if (isHorizontalScroll) {
      // 与末尾空白页一致：横向滚动时随内容收缩，不占满整屏宽；
      // item 高度被列表紧约束为视口高，内容保持竖直居中。
      // 不能套 Align/Center：宽度有界时它们会撑满约束，退回整屏宽。
      return ColoredBox(
        color: ReaderChrome.surface,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: tailExtent),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: actions,
              ),
            ],
          ),
        ),
      );
    }

    return ColoredBox(
      color: ReaderChrome.surface,
      child: SizedBox(
        height: _chapterBridgeStripHeight,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: actions,
          ),
        ),
      ),
    );
  }
}

/// "First chapter" header shown when there is no previous chapter.
class _FirstChapterHead extends StatelessWidget {
  final bool isHorizontalScroll;
  final double tailExtent;

  const _FirstChapterHead({
    required this.isHorizontalScroll,
    required this.tailExtent,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final message = Center(
      child: Text(
        l10n.readerAlreadyFirstChapter,
        style: const TextStyle(
          color: ReaderChrome.onSurfaceSubtle,
          fontSize: 14,
        ),
      ),
    );

    if (isHorizontalScroll) {
      return SizedBox(
        width: tailExtent,
        child: Padding(padding: const EdgeInsets.all(32), child: message),
      );
    }

    return Padding(padding: const EdgeInsets.all(32), child: message);
  }
}

/// 连续阅读滚动模式链首触发区：链首之上还有上一话时显示在第一张图前，
/// 高度与章间分隔条一致。上滑使其进入视口即预取拼接上一话
/// （见 `_maybePrependPrevChainOnScroll`），拼接完成后本区成为新链首的触发区。
class _PrevChapterHead extends StatelessWidget {
  final bool isHorizontalScroll;
  final double tailExtent;
  final bool isLoading;

  const _PrevChapterHead({
    required this.isHorizontalScroll,
    required this.tailExtent,
    required this.isLoading,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final message = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isLoading) ...[
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: ReaderChrome.onSurfaceSubtle,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
        ],
        Text(
          isLoading
              ? l10n.readerLoadingPrevChapter
              : l10n.readerScrollUpPrevChapter,
          style: const TextStyle(
            color: ReaderChrome.onSurfaceSubtle,
            fontSize: 14,
          ),
        ),
      ],
    );

    if (isHorizontalScroll) {
      // 与章间分隔条一致：横向滚动时随内容收缩，不占满整屏宽；
      // item 高度被列表紧约束为视口高，Column 撑满高度后竖直居中。
      // 不能套 Align/Center：宽度有界时它们会撑满约束，退回整屏宽。
      return ColoredBox(
        color: ReaderChrome.surface,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: tailExtent),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: message,
              ),
            ],
          ),
        ),
      );
    }

    return ColoredBox(
      color: ReaderChrome.surface,
      child: SizedBox(
        height: _chapterBridgeStripHeight,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: message,
          ),
        ),
      ),
    );
  }
}

/// End-of-chapter action row: catalog, comments, and optional next chapter.
class _ChapterEndActionsRow extends StatelessWidget {
  final bool hasNext;
  final int commentCount;
  final VoidCallback onCatalog;
  final VoidCallback onComments;
  final VoidCallback? onNextChapter;

  const _ChapterEndActionsRow({
    required this.hasNext,
    required this.commentCount,
    required this.onCatalog,
    required this.onComments,
    this.onNextChapter,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        OutlinedButton.icon(
          onPressed: onCatalog,
          icon: const Icon(AppGlyph.listItems),
          label: Text(l10n.chapterCommentsCatalog),
          style: _chapterActionButtonStyle,
        ),
        OutlinedButton.icon(
          onPressed: onComments,
          icon: const Icon(AppGlyph.comments),
          label: Text(
            commentCount > 0 ? '$commentCount' : l10n.chapterCommentsComment,
          ),
          style: _chapterActionButtonStyle,
        ),
        if (hasNext)
          FilledButton.icon(
            onPressed: onNextChapter,
            icon: const Icon(AppGlyph.skipNextRounded),
            label: Text(l10n.chapterCommentsNext),
            style: _chapterPrimaryButtonStyle,
          ),
      ],
    );
  }
}

/// End-of-chapter actions for page mode (with SafeArea and hint text).
class _PageModeEndActions extends StatelessWidget {
  final bool hasNext;
  final int commentCount;
  final VoidCallback onCatalog;
  final VoidCallback onComments;
  final VoidCallback? onNextChapter;

  const _PageModeEndActions({
    required this.hasNext,
    required this.commentCount,
    required this.onCatalog,
    required this.onComments,
    this.onNextChapter,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ColoredBox(
      color: ReaderChrome.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 12, 32, 16),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _ChapterEndActionsRow(
                  hasNext: hasNext,
                  commentCount: commentCount,
                  onCatalog: onCatalog,
                  onComments: onComments,
                  onNextChapter: onNextChapter,
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    hasNext
                        ? l10n.readerContinuePageNextChapter
                        : l10n.readerAlreadyLastChapter,
                    style: const TextStyle(
                      color: ReaderChrome.onSurfaceSubtle,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tail shown at the end of scroll mode when there is no next chapter.
class _NextChapterTail extends StatelessWidget {
  final bool hasNext;
  final bool isHorizontalScroll;
  final double tailExtent;
  final int commentCount;
  final VoidCallback onCatalog;
  final VoidCallback onComments;
  final VoidCallback? onNextChapter;

  const _NextChapterTail({
    required this.hasNext,
    required this.isHorizontalScroll,
    required this.tailExtent,
    required this.commentCount,
    required this.onCatalog,
    required this.onComments,
    this.onNextChapter,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final content = Padding(
      // 竖向滚动末尾卡是紧接在末图下方的"页脚"，上边距取 32 与左右一致，
      // 文字紧贴黑底顶部；横向滚动末尾卡是整屏高的"末页"，保留 72 的上边距。
      padding: EdgeInsets.fromLTRB(32, isHorizontalScroll ? 72 : 32, 32, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            hasNext
                ? l10n.readerContinueScrollOrTapNextChapter
                : l10n.readerAlreadyLastChapter,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: ReaderChrome.onSurfaceMuted,
              fontSize: 16,
              height: 1.6,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _ChapterEndActionsRow(
            hasNext: hasNext,
            commentCount: commentCount,
            onCatalog: onCatalog,
            onComments: onComments,
            onNextChapter: onNextChapter,
          ),
        ],
      ),
    );

    if (isHorizontalScroll) {
      // 横向滚动时各图片按自身宽高比依次排列，末尾空白页同样随内容收缩，
      // 占满整屏宽会显得过宽；最多不超过视口宽，超出时文字换行、按钮换行。
      // 不能套 Align/Center：宽度有界时它们会撑满约束，退回整屏宽；
      // content 自带上内边距，紧约束高度下 Column 默认顶对齐，无需再包一层。
      return ColoredBox(
        color: ReaderChrome.surface,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: tailExtent),
          child: content,
        ),
      );
    }

    return ColoredBox(
      color: ReaderChrome.surface,
      child: SizedBox(
        height: tailExtent,
        child: Align(alignment: Alignment.topCenter, child: content),
      ),
    );
  }
}
