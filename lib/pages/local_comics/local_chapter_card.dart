part of '../local_comics_page.dart';

class _LocalChapterCard extends StatelessWidget {
  final DownloadedChapterSummary summary;
  final bool selected;
  final bool isLastRead;
  final bool isLocateHighlighted;
  final bool isRead;
  final bool selectionMode;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback? onRetry;

  const _LocalChapterCard({
    required this.summary,
    required this.selected,
    required this.isLastRead,
    this.isLocateHighlighted = false,
    required this.isRead,
    required this.selectionMode,
    required this.onTap,
    required this.onLongPress,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final brightness = Theme.of(context).brightness;
    final ink = InkTheme.maybeOf(context);
    final radius = ink == null ? AppRadius.mdR : BorderRadius.zero;
    final background = selected
        ? cs.secondaryContainer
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
    final foreground = selected
        ? cs.onSecondaryContainer
        : isLastRead
        ? cs.onPrimaryContainer
        : isRead
        ? cs.onSurface.withValues(
            alpha: brightness == Brightness.dark ? 0.70 : 0.62,
          )
        : cs.onSurface;
    final subtitleColor = selected
        ? foreground.withValues(alpha: 0.8)
        : isRead && !isLastRead
        ? cs.onSurfaceVariant.withValues(
            alpha: brightness == Brightness.dark ? 0.72 : 0.62,
          )
        : cs.onSurfaceVariant;

    final isPartial = summary.isPartial;
    final statusText = '${summary.pageCount}P';
    final partialText = isPartial
        ? l10n.downloadChapterPartialFailed(summary.failedIndices.length)
        : null;
    final subtitle = partialText != null
        ? '$statusText · $partialText'
        : statusText;
    final partialColor = cs.error;

    return Stack(
      children: [
        AnimatedContainer(
          duration: adaptiveDuration(
            context,
            const Duration(milliseconds: 160),
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(
              color: cs.primary.withValues(alpha: isLocateHighlighted ? 1 : 0),
              width: 2,
            ),
          ),
          decoration: BoxDecoration(
            color: background,
            borderRadius: radius,
            border: Border.all(
              color: selected
                  ? cs.primary
                  : ink?.border ??
                        cs.outlineVariant.withValues(
                          alpha: brightness == Brightness.dark ? 0.22 : 0.45,
                        ),
              width: selected
                  ? (ink == null ? 1.4 : 2)
                  : (ink == null ? 0.6 : 1),
            ),
            boxShadow: AppShadows.chapter(context),
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: radius,
            child: InkWell(
              borderRadius: radius,
              onTap: onTap,
              onLongPress: onLongPress,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        summary.chapterName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: tt.bodySmall?.copyWith(
                          color: foreground,
                          fontWeight: isLastRead || selected
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tt.labelSmall?.copyWith(
                          color: isPartial ? partialColor : subtitleColor,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        if (selectionMode)
          Positioned(
            top: 6,
            right: 6,
            child: Icon(
              (selected ? AppGlyph.checkCircleFilled : AppGlyph.circle),
              size: 18,
              color: selected ? cs.primary : cs.onSurfaceVariant,
            ),
          ),
        if (isPartial && !selectionMode && onRetry != null)
          Positioned(
            top: 4,
            left: 4,
            child: InkWell(
              onTap: onRetry,
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: cs.errorContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  AppGlyph.refresh,
                  size: 14,
                  color: cs.onErrorContainer,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
