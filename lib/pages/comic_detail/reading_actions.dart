import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_icon_sizes.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';

class ComicDetailReadingActions extends StatelessWidget {
  const ComicDetailReadingActions({
    super.key,
    required this.continueLabel,
    required this.onContinue,
    this.nextLabel,
    this.onNext,
    this.onBackToTop,
  });

  static const _extendedPadding = EdgeInsetsDirectional.only(
    start: AppSpacing.md,
    end: AppSpacing.lg,
  );
  static const _extendedIconLabelSpacing = AppSpacing.sm;

  final String continueLabel;
  final VoidCallback? onContinue;
  final String? nextLabel;
  final VoidCallback? onNext;
  final VoidCallback? onBackToTop;

  Widget _buildExtendedAction({
    required Key key,
    required Object heroTag,
    required Color backgroundColor,
    required Color foregroundColor,
    required VoidCallback onPressed,
    required IconData icon,
    required String label,
    required TextStyle? labelStyle,
  }) {
    // FloatingActionButton.extended 内部通过 _ChildOverflowBox 解除子组件宽度约束，
    // 这里按实际分配到的最大宽度限制文本，避免长章节名把图标与文字挤出按钮边界。
    return LayoutBuilder(
      builder: (context, constraints) {
        final labelMaxWidth = constraints.hasBoundedWidth
            ? (constraints.maxWidth -
                      _extendedPadding.horizontal -
                      AppIconSize.lg -
                      _extendedIconLabelSpacing)
                  .clamp(0.0, double.infinity)
            : double.infinity;

        return FloatingActionButton.extended(
          key: key,
          heroTag: heroTag,
          clipBehavior: Clip.antiAlias,
          backgroundColor: backgroundColor,
          foregroundColor: foregroundColor,
          extendedPadding: _extendedPadding,
          extendedIconLabelSpacing: _extendedIconLabelSpacing,
          onPressed: onPressed,
          icon: Icon(icon, size: AppIconSize.lg),
          label: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: labelMaxWidth),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: labelStyle,
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final labelStyle = AppTypography.fabLabel(theme.textTheme);

    final hasReading = onNext != null || onContinue != null;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        // 回顶出现前预留左槽，避免小屏或大字号下右侧按钮移位。
        SizedBox(
          width: 56,
          child: onBackToTop == null
              ? null
              : FloatingActionButton(
                  key: const ValueKey('comic_back_to_top_action'),
                  heroTag: null,
                  tooltip: l10n.backToTop,
                  backgroundColor: cs.secondaryContainer,
                  foregroundColor: cs.onSecondaryContainer,
                  onPressed: onBackToTop,
                  child: const Icon(
                    Icons.vertical_align_top,
                    size: AppIconSize.xl,
                  ),
                ),
        ),
        if (hasReading) const SizedBox(width: AppSpacing.md),
        if (hasReading)
          Flexible(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (onNext != null)
                  Flexible(
                    child: _buildExtendedAction(
                      key: const ValueKey('comic_next_action'),
                      heroTag: 'next_chapter',
                      backgroundColor: cs.primaryContainer,
                      foregroundColor: cs.onPrimaryContainer,
                      onPressed: onNext!,
                      icon: Icons.skip_next,
                      label: nextLabel ?? '',
                      labelStyle: labelStyle,
                    ),
                  ),
                if (onNext != null && onContinue != null)
                  const SizedBox(width: AppSpacing.md),
                if (onContinue != null)
                  Flexible(
                    child: _buildExtendedAction(
                      key: const ValueKey('comic_continue_action'),
                      heroTag: 'continue_reading',
                      backgroundColor: onNext == null
                          ? cs.primaryContainer
                          : cs.secondaryContainer,
                      foregroundColor: onNext == null
                          ? cs.onPrimaryContainer
                          : cs.onSecondaryContainer,
                      onPressed: onContinue!,
                      icon: Icons.play_arrow,
                      label: continueLabel,
                      labelStyle: labelStyle,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
