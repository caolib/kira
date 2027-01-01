part of '../main_shell.dart';

typedef _CapsuleMetrics = ({
  EdgeInsets outerPadding,
  EdgeInsets tabPadding,
  double gap,
  double iconSize,
  double labelWidth,
});

// Keep the icon legible at large text sizes, but spend the extra width on
// the label instead of making every inactive tab wider. The GNav package
// lays its tabs in a non-flexing Row, so these values must be derived from
// the actual available width.
_CapsuleMetrics _capsuleMetrics({
  required double width,
  required double textScale,
  required int count,
  required bool showSelectedLabel,
}) {
  final compactness = (width / 360).clamp(0.75, 1.0);
  final iconSize = (24 * textScale.clamp(1.0, 1.1)).clamp(22.0, 26.0);
  final outer = 8 * compactness;
  final hPad = (showSelectedLabel ? 8.0 : 10.0) * compactness;
  // GNav 以非弹性 Row 排列各项，先给每个图标和点击留白预留宽度。
  final labelWidth =
      width - 2 * outer - count * (iconSize + 2 * hPad) - AppSpacing.xs;
  return (
    outerPadding: EdgeInsets.all(outer),
    tabPadding: EdgeInsets.symmetric(
      horizontal: hPad,
      vertical: 10.0 * compactness,
    ),
    gap: showSelectedLabel ? 4.0 * compactness : 0.0,
    iconSize: iconSize,
    labelWidth: labelWidth,
  );
}

extension _CapsuleNavigation on _ShellNavigation {
  Widget _buildCapsuleNavBar(
    BuildContext context, {
    required bool showSelectedLabel,
    required bool floating,
  }) {
    final cs = Theme.of(context).colorScheme;
    final ink = InkTheme.maybeOf(context);
    final speech = floating && ink != null;
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final reducedMotion = prefersReducedMotion(context);
    return LayoutBuilder(
      builder: (layoutContext, constraints) {
        final metrics = _capsuleMetrics(
          width: constraints.maxWidth,
          textScale: textScale,
          count: items.length,
          showSelectedLabel: showSelectedLabel,
        );
        return Padding(
          padding: metrics.outerPadding,
          child: GNav(
            selectedIndex: selectedIndex,
            onTabChange: onSelected,
            gap: metrics.gap,
            iconSize: metrics.iconSize,
            // Match Bettbox's capsule indicator timing/feel.
            duration: adaptiveDuration(
              layoutContext,
              const Duration(milliseconds: 250),
            ),
            // Linear when reduced motion to avoid residual easing drift.
            curve: reducedMotion ? Curves.linear : Curves.easeInOut,
            color: ink?.ink ?? cs.onSurfaceVariant,
            activeColor: speech
                ? ink.ink
                : ink?.onSolid ?? cs.onSecondaryContainer,
            tabBackgroundColor: speech
                ? Colors.transparent
                : ink?.solid ?? cs.secondaryContainer,
            rippleColor: cs.onSurface.withValues(alpha: 0.12),
            hoverColor: cs.onSurface.withValues(alpha: 0.08),
            padding: metrics.tabPadding,
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            tabs: [
              for (var index = 0; index < items.length; index++)
                _buildGButton(
                  context,
                  items[index],
                  metrics: metrics,
                  selected: index == selectedIndex,
                  showSelectedLabel: showSelectedLabel,
                  bubble: speech && index == selectedIndex
                      ? _SpeechBubble(
                          ink.ink,
                          ink.paper,
                          index == items.length - 1,
                        )
                      : null,
                ),
            ],
          ),
        );
      },
    );
  }

  GButton _buildGButton(
    BuildContext context,
    _NavItem item, {
    required _CapsuleMetrics metrics,
    required bool selected,
    required bool showSelectedLabel,
    required _SpeechBubble? bubble,
  }) {
    final label = item.label(l10n);
    final cs = Theme.of(context).colorScheme;
    final ink = InkTheme.maybeOf(context);
    final foreground =
        bubble?.color ??
        (selected
            ? ink?.onSolid ?? cs.onSecondaryContainer
            : ink?.ink ?? cs.onSurfaceVariant);
    final visual = Semantics(
      button: true,
      label: label,
      selected: selected,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            selected ? item.selectedIcon : item.icon,
            size: metrics.iconSize,
            color: foreground,
          ),
          if (showSelectedLabel &&
              selected &&
              label.isNotEmpty &&
              metrics.labelWidth > 0) ...[
            const SizedBox(width: AppSpacing.xs),
            ExcludeSemantics(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: metrics.labelWidth),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: ink == null
                          ? FontWeight.w600
                          : FontWeight.w800,
                      color: foreground,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );

    final leading = item.withBadge(visual);
    return GButton(
      icon: item.selectedIcon,
      // Render the selected label in leading so the package's cloned GButton
      // does not duplicate it in the semantics tree. The localized name and
      // selected/button flags live on the single accessible leading node.
      leading: bubble == null
          ? leading
          : Transform.translate(
              offset: const Offset(0, -9),
              child: Transform.rotate(
                angle: -.065,
                child: CustomPaint(
                  key: const ValueKey('ink-nav-speech'),
                  painter: bubble,
                  child: leading,
                ),
              ),
            ),
    );
  }
}

/// 在 GButton 原有的点击范围内抬高当前项。末项把强调线翻到内侧。
class _SpeechBubble extends CustomPainter {
  const _SpeechBubble(this.color, this.paper, this.flip);
  final Color color;
  final Color paper;
  final bool flip;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width + 14;
    final h = size.height + 15;
    canvas.save();
    canvas.translate(-7, -7.5);
    if (flip) {
      canvas.translate(w, 0);
      canvas.scale(-1, 1);
    }
    final frame = Path()
      ..moveTo(0, 1)
      ..lineTo(w - 1, 0)
      ..lineTo(w, h - 1)
      ..lineTo(w * .44, h)
      ..lineTo(w * .22, h + 10)
      ..lineTo(w * .27, h)
      ..lineTo(0, h - 1)
      ..close();
    final paint = Paint()
      ..color = paper
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      frame,
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6,
    );
    canvas.drawPath(
      frame.shift(const Offset(2.5, 2.5)),
      paint
        ..style = PaintingStyle.fill
        ..color = color,
    );
    canvas.drawPath(frame, paint..color = paper);
    canvas.drawPath(
      frame,
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = color,
    );
    final ticks = Path()
      ..moveTo(w - 5, -4)
      ..lineTo(w - 6, -14)
      ..lineTo(w - 3, -13)
      ..close()
      ..moveTo(w, -3)
      ..lineTo(w + 6, -13)
      ..lineTo(w + 9, -10)
      ..close()
      ..moveTo(w + 3, 1)
      ..lineTo(w + 14, -5)
      ..lineTo(w + 14, -2)
      ..close();
    canvas.drawPath(ticks, paint..style = PaintingStyle.fill);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SpeechBubble oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.paper != paper ||
      oldDelegate.flip != flip;
}
