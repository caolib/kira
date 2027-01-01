part of '../app_sheet.dart';

/// Pinned top header bar for bottom sheets: compact title and
/// top-right close (`×`) button, staying visible while sheet content scrolls.
class AppSheetHeader extends StatelessWidget {
  const AppSheetHeader({
    super.key,
    this.title,
    this.illustrationSlot,
    this.followsHandle = true,
    this.showCloseButton = true,
    this.closeButtonKey,
    this.closeIcon = AppGlyph.close,
    this.leading,
    this.trailingActions = const [],
  });

  final String? title;
  final String? illustrationSlot;

  /// 自绘弹层也在把手下方使用此标题栏，由标题栏统一留出漫绘斜框的间距。
  final bool followsHandle;
  final bool showCloseButton;
  final Key? closeButtonKey;
  final IconData closeIcon;
  final Widget? leading;
  final List<Widget> trailingActions;

  double get _inkTopGap => followsHandle ? AppSpacing.sm : 0;

  // 与正文的顶部占位共用，避免大字号下标题盖住第一行。
  double _height(BuildContext context) {
    if (title == null || InkTheme.maybeOf(context) == null) return 44;
    final fontSize = Theme.of(context).textTheme.titleMedium?.fontSize ?? 16;
    final scaled = MediaQuery.textScalerOf(context).scale(fontSize);
    return _inkTopGap + (scaled * 1.5 + AppSpacing.lg).clamp(52.0, 80.0);
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final l10n = AppLocalizations.of(context);
    final trailingCount = trailingActions.length + (showCloseButton ? 1 : 0);
    final sidePadding = trailingCount > 1 ? 96.0 : 52.0;
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ...trailingActions,
        if (showCloseButton)
          IconButton(
            key: closeButtonKey ?? const ValueKey('app-sheet-close'),
            tooltip: l10n?.closeButton,
            onPressed: () => Navigator.of(context).maybePop(),
            icon: Icon(closeIcon, size: AppIconSize.lg),
            visualDensity: VisualDensity.compact,
          ),
      ],
    );

    if (title != null && InkTheme.maybeOf(context) != null) {
      return SizedBox(
        height: _height(context),
        child: Padding(
          padding: EdgeInsetsDirectional.only(
            top: _inkTopGap,
            start: leading == null ? AppSpacing.lg : AppSpacing.xs,
            end: trailingCount == 0 ? AppSpacing.lg : AppSpacing.xs,
          ),
          child: Row(
            children: [
              ?leading,
              Expanded(
                child: InkHeading(
                  title: title!,
                  slot: illustrationSlot ?? 'app-sheet.header',
                  lowerRightTip: followsHandle,
                  illustrate: illustrationSlot != null,
                  trailing: trailingCount == 0 ? null : actions,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SizedBox(
      width: double.infinity,
      height: 44,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (leading != null)
            PositionedDirectional(start: AppSpacing.xs, child: leading!),
          if (title != null)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: sidePadding),
              child: Text(
                title!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          if (trailingCount > 0)
            PositionedDirectional(end: AppSpacing.xs, child: actions),
        ],
      ),
    );
  }
}

/// M3-spec drag handle (32x4) with its own top spacing, used by every sheet.
class AppSheetHandle extends StatelessWidget {
  const AppSheetHandle({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Center(
        child: Container(
          width: 32,
          height: 4,
          decoration: BoxDecoration(
            color:
                InkTheme.maybeOf(context)?.border ??
                Theme.of(
                  context,
                ).colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
            borderRadius: AppRadius.fullR,
          ),
        ),
      ),
    );
  }
}
