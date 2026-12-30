import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_icon_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/ink_theme.dart';
import 'ink_illustration.dart';

/// 先为操作区留宽，标题优先于右侧手绘。
class InkHeading extends StatelessWidget {
  const InkHeading({
    super.key,
    required this.title,
    required this.slot,
    this.icon,
    this.titleStyle,
    this.trailing,
    this.illustrate = true,
    this.optional = false,
    this.seed,
  });

  final String title;
  final String slot;
  final IconData? icon;
  final TextStyle? titleStyle;
  final Widget? trailing;
  final bool illustrate;
  final bool optional;
  final int? seed;

  @override
  Widget build(BuildContext context) {
    final ink = InkTheme.maybeOf(context);
    final stamp = InkStamp._heading(
      title: title,
      icon: icon,
      titleStyle: titleStyle,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (!constraints.hasBoundedWidth) {
                return stamp;
              }
              return Row(
                children: [
                  ConstrainedBox(
                    constraints: constraints.loosen(),
                    child: stamp,
                  ),
                  if (ink != null)
                    Expanded(
                      child: IgnorePointer(
                        child: LayoutBuilder(
                          builder: (context, space) => _gutter(space),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: AppSpacing.sm),
          trailing!,
        ],
      ],
    );
  }

  Widget _gutter(BoxConstraints space) {
    final width = math.min(52.0, space.maxWidth - AppSpacing.md);
    if (!illustrate || width < 36 || space.maxHeight < 32) {
      return const SizedBox.shrink();
    }
    return Align(
      alignment: AlignmentDirectional.centerStart,
      heightFactor: 1,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: AppSpacing.sm),
        child: InkIllustration(
          slot: slot,
          width: width,
          seed: seed,
          optional: optional,
        ),
      ),
    );
  }
}

/// 同一斜切框用于分区标题和书架标签，标签采用紧凑布局。
class InkStamp extends StatelessWidget {
  const InkStamp({super.key, required this.title, this.icon, this.titleStyle})
    : _tab = true;

  const InkStamp._heading({
    required this.title,
    required this.icon,
    required this.titleStyle,
  }) : _tab = false;

  final String title;
  final IconData? icon;
  final TextStyle? titleStyle;
  final bool _tab;

  @override
  Widget build(BuildContext context) {
    final ink = InkTheme.maybeOf(context);
    final style = titleStyle ?? Theme.of(context).textTheme.titleMedium;
    final em = MediaQuery.textScalerOf(context).scale(style?.fontSize ?? 16);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final compact = _tab || width < 128 || constraints.maxHeight < 42;
        // 中文字体有额外字距，按整字宽度恰好分配时，最后一个字可能变成省略号。
        const spacingAllowance = 2.0;
        final textWidth =
            title.runes.length * (em + (style?.letterSpacing ?? 0)) +
            spacingAllowance;
        const iconSpace = AppIconSize.lg + AppSpacing.sm;
        final showIcon = icon != null && width >= textWidth + iconSpace + 16;
        final iconWidth = showIcon ? iconSpace : 0.0;
        // 宽标题收窄两侧装饰，极窄时由 Text 自身省略。
        final side = ((width - textWidth - iconWidth) / 2).clamp(
          8.0,
          compact ? 14.0 : 50.0,
        );
        final lineHeight = em * (style?.height ?? 1.5);
        final vertical = compact
            ? 4.0
            : ((constraints.maxHeight - lineHeight) / 2).clamp(4.0, 12.0);
        final label = Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (showIcon) ...[
              Icon(icon, size: AppIconSize.lg, color: ink?.ink),
              const SizedBox(width: AppSpacing.sm),
            ],
            Flexible(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ink == null
                    ? style
                    : style?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: ink.ink,
                      ),
              ),
            ),
          ],
        );
        if (ink == null) return label;
        // 按实际可用宽度缩放短标题。超长文字仍省略，避免整行被缩得看不清。
        // 标签保留至少 12dp，分区标题最多收至放大后字号的六成。
        final fit = _tab
            ? math.max(1.0, em / 12)
            : (em / (style?.fontSize ?? 16)).clamp(1.0, 1 / .6);
        return CustomPaint(
          painter: _FocusFrame(ink.ink, side, vertical),
          child: Container(
            constraints: BoxConstraints(minHeight: compact ? 32 : 50),
            padding: EdgeInsets.symmetric(horizontal: side, vertical: vertical),
            child: Transform.rotate(
              angle: compact ? 0 : -.04,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth:
                        math.max(0, width - 2 * side) * fit + spacingAllowance,
                  ),
                  child: label,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FocusFrame extends CustomPainter {
  const _FocusFrame(this.color, this.side, this.vertical);
  final Color color;
  final double side;
  final double vertical;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.shortestSide < 6) return;
    final w = size.width;
    final h = size.height;
    final center = size.center(Offset.zero);
    final slant = math.min(side * .42, 12.0);
    final rise = math.min(vertical * .38, 5.0);
    final corners = [
      Offset(slant + 1.5, rise + 1.5),
      Offset(w - 1.5, 1.5),
      Offset(w - slant - 1.5, h - rise - 1.5),
      Offset(1.5, h - 1.5),
    ];
    final paint = Paint()..color = color;
    canvas.drawPath(
      Path()..addPolygon(corners, true),
      paint
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = side < 20 ? 1.7 : 2.5,
    );
    if (side < 20 || h < 38) return;

    // 每条边取少量不同粗细的三角形，尖端沿对角线收束到文字留白区外。
    const horizontal = [
      (.035, 4.0, .97),
      (.065, 1.6, .67),
      (.15, 2.4, .63),
      (.32, 2.5, .83),
      (.675, 2.0, .76),
      (.82, 2.7, .6),
      (.925, 1.9, .7),
      (.958, 4.2, .93),
    ];
    const lateral = [
      (.18, 2.2, .78),
      (.27, 1.0, .52),
      (.51, 1.6, .57),
      (.75, 2.7, .93),
      (.83, 1.2, .63),
    ];
    final safeX = math.max(1.0, center.dx - side + 5);
    final safeY = math.max(1.0, center.dy - vertical + 5);
    final rays = Path();
    for (var i = 0; i < 4; i++) {
      final edge = corners[(i + 1) % 4] - corners[i];
      final unit = edge / edge.distance;
      for (final (t, width, length) in i.isEven ? horizontal : lateral) {
        final base = corners[i] + edge * t;
        final delta = center - base;
        final stop =
            1 - math.min(safeX / delta.dx.abs(), safeY / delta.dy.abs());
        if (stop <= 0) continue;
        final half = unit * (width / 2);
        rays.addPolygon([
          base - half,
          base + half,
          base + delta * (stop * length),
        ], true);
      }
    }
    canvas.drawPath(rays, paint..style = PaintingStyle.fill);
  }

  @override
  bool shouldRepaint(_FocusFrame oldDelegate) =>
      color != oldDelegate.color ||
      side != oldDelegate.side ||
      vertical != oldDelegate.vertical;
}
