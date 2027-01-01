part of '../reader_page.dart';

/// Sliding top bar with back button and chapter title.
class _ReaderTopBar extends StatelessWidget {
  final ReaderToolbarStyle bar;
  final bool showToolbar;
  final String chapterName;
  final double slideOffset;
  final VoidCallback onBack;
  final bool isBookmarked;
  final VoidCallback? onToggleBookmark;
  final bool isRefreshing;
  final VoidCallback? onRefresh;
  final VoidCallback? onEditTapRegions;

  const _ReaderTopBar({
    required this.bar,
    required this.showToolbar,
    required this.chapterName,
    required this.slideOffset,
    required this.onBack,
    this.isBookmarked = false,
    this.onToggleBookmark,
    this.isRefreshing = false,
    this.onRefresh,
    this.onEditTapRegions,
  });

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 0,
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
          offset: Offset(0, showToolbar ? 0 : -slideOffset),
          child: ReaderToolbar(
            style: bar,
            top: true,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xs),
                child: Row(
                  children: [
                    IconButton(
                      icon: Icon(AppGlyph.back, color: bar.foreground),
                      tooltip: MaterialLocalizations.of(
                        context,
                      ).backButtonTooltip,
                      onPressed: onBack,
                    ),
                    Expanded(
                      child: ReaderToolbarTitle(
                        chapterName,
                        style: bar.theme.textTheme.bodyMedium?.copyWith(
                          color: bar.foreground,
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    if (onEditTapRegions != null)
                      IconButton(
                        icon: Icon(AppGlyph.tap, color: bar.foreground),
                        tooltip: AppLocalizations.of(
                          context,
                        )!.readerTapRegionsTitle,
                        onPressed: onEditTapRegions,
                      ),
                    if (onRefresh != null)
                      IconButton(
                        icon: isRefreshing
                            ? SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: bar.foreground,
                                ),
                              )
                            : Icon(AppGlyph.refresh, color: bar.foreground),
                        tooltip: AppLocalizations.of(context)!.readerRefresh,
                        onPressed: isRefreshing ? null : onRefresh,
                      ),
                    if (onToggleBookmark != null)
                      IconButton(
                        icon: Icon(
                          isBookmarked
                              ? AppGlyph.bookmarkFilled
                              : AppGlyph.bookmarks,
                          color: isBookmarked ? bar.bookmark : bar.foreground,
                        ),
                        tooltip: isBookmarked
                            ? AppLocalizations.of(context)!.bookmarkRemove
                            : AppLocalizations.of(context)!.bookmarkAdd,
                        onPressed: onToggleBookmark,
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
