part of '../reader_page.dart';

/// Sliding bottom bar with page slider, chapter navigation, and action buttons.
class _ReaderBottomBar extends StatelessWidget {
  final bool showToolbar;
  final int currentPage;
  final int totalPage;
  final bool hasPrev;
  final bool hasNext;
  final int commentCount;
  final bool isPageMode;
  final bool autoScrollEnabled;
  final bool autoScrollActive;
  final bool showAutoScrollButton;
  final double slideOffset;
  final ReaderToolbarStyle bar;
  final ValueChanged<int> onPageChanged;
  final VoidCallback onDragStart;
  final VoidCallback onDragEnd;
  final VoidCallback? onPrevChapter;
  final VoidCallback onCatalog;
  final VoidCallback? onToggleAutoScroll;
  final VoidCallback onComments;
  final VoidCallback onSettings;
  final VoidCallback? onNextChapter;

  const _ReaderBottomBar({
    required this.showToolbar,
    required this.currentPage,
    required this.totalPage,
    required this.hasPrev,
    required this.hasNext,
    required this.commentCount,
    required this.isPageMode,
    required this.autoScrollEnabled,
    required this.autoScrollActive,
    required this.showAutoScrollButton,
    required this.slideOffset,
    required this.bar,
    required this.onPageChanged,
    required this.onDragStart,
    required this.onDragEnd,
    this.onPrevChapter,
    required this.onCatalog,
    this.onToggleAutoScroll,
    required this.onComments,
    required this.onSettings,
    this.onNextChapter,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final pageStyle = AppTypography.meta(
      bar.theme.textTheme,
    )?.copyWith(color: bar.muted);
    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: IgnorePointer(
        ignoring: !showToolbar,
        child: AnimatedSlide(
          duration: adaptiveDuration(
            context,
            const Duration(milliseconds: 200),
          ),
          curve: adaptiveCurve(context, Curves.easeOutCubic),
          offset: Offset(0, showToolbar ? 0 : slideOffset),
          child: ReaderToolbar(
            style: bar,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.sm,
                  AppSpacing.xxl,
                  AppSpacing.sm,
                  AppSpacing.sm,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Page progress slider with tick marks
                    Row(
                      children: [
                        Text('$currentPage', style: pageStyle),
                        Expanded(
                          child: SliderTheme(
                            data: bar.slider.copyWith(
                              tickMarkShape: const RoundSliderTickMarkShape(
                                tickMarkRadius: 2.5,
                              ),
                            ),
                            child: Slider(
                              value: currentPage.toDouble(),
                              min: 1,
                              max: totalPage.toDouble(),
                              divisions: totalPage > 1 ? totalPage - 1 : null,
                              onChangeStart: (_) => onDragStart(),
                              onChangeEnd: (_) => onDragEnd(),
                              onChanged: (v) => onPageChanged(v.round()),
                            ),
                          ),
                        ),
                        Text('$totalPage', style: pageStyle),
                      ],
                    ),
                    // Action button row
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        IconButton(
                          icon: Icon(
                            AppGlyph.skipPrevious,
                            color: hasPrev ? bar.foreground : bar.disabled,
                          ),
                          onPressed: onPrevChapter,
                          tooltip: l10n.readerPreviousChapter,
                        ),
                        IconButton(
                          icon: Icon(AppGlyph.listItems, color: bar.foreground),
                          onPressed: onCatalog,
                          tooltip: l10n.chapterCommentsCatalog,
                        ),
                        if (showAutoScrollButton)
                          IconButton(
                            tooltip: autoScrollEnabled
                                ? (autoScrollActive
                                      ? l10n.readerPauseAutoScroll
                                      : l10n.readerAutoScrollWillResume)
                                : l10n.readerEnableAutoScroll,
                            style: autoScrollActive
                                ? bar.selectedButtonStyle
                                : null,
                            icon: Icon(
                              autoScrollEnabled
                                  ? AppGlyph.pauseCircleFilled
                                  : AppGlyph.playCircle,
                              color: autoScrollEnabled
                                  ? (autoScrollActive
                                        ? bar.ink?.onSolid ?? bar.primary
                                        : bar.primary.withValues(alpha: 0.4))
                                  : bar.foreground,
                            ),
                            onPressed: onToggleAutoScroll,
                          ),
                        IconButton(
                          icon: Badge(
                            isLabelVisible: commentCount > 0,
                            backgroundColor: bar.foreground,
                            textColor: bar.surface,
                            label: Text(
                              '$commentCount',
                              style: const TextStyle(fontSize: 12),
                            ),
                            child: Icon(
                              AppGlyph.comments,
                              color: bar.foreground,
                            ),
                          ),
                          onPressed: onComments,
                          tooltip: l10n.chapterCommentsTitle,
                        ),
                        IconButton(
                          icon: Icon(AppGlyph.gear, color: bar.foreground),
                          onPressed: onSettings,
                          tooltip: l10n.readerSettingsTitle,
                        ),
                        IconButton(
                          icon: Icon(
                            AppGlyph.skipNextRounded,
                            color: hasNext ? bar.foreground : bar.disabled,
                          ),
                          onPressed: onNextChapter,
                          tooltip: l10n.chapterCommentsNext,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
