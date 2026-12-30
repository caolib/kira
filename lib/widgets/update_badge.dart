import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_spacing.dart';
import '../theme/app_status_colors.dart';
import '../theme/app_typography.dart';
import '../theme/ink_theme.dart';

/// 书架封面卡右上角的「更新」角标，漫画/小说共用。
class UpdateBadge extends StatelessWidget {
  const UpdateBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return _ShelfCornerBadge(
      label: AppLocalizations.of(context)!.updateBadge,
      isUpdate: true,
    );
  }
}

/// 书架封面卡右上角的「未读」角标，漫画/小说共用。
class UnreadBadge extends StatelessWidget {
  const UnreadBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return _ShelfCornerBadge(
      label: AppLocalizations.of(context)!.unread,
      isUpdate: false,
    );
  }
}

class _ShelfCornerBadge extends StatelessWidget {
  const _ShelfCornerBadge({required this.label, required this.isUpdate});

  final String label;
  final bool isUpdate;

  @override
  Widget build(BuildContext context) {
    final ink = InkTheme.maybeOf(context);
    if (ink != null) {
      final dark = Theme.of(context).brightness == Brightness.dark;
      final lightColor = dark ? ink.ink : ink.paper;
      final darkColor = dark ? ink.paper : ink.solid;
      final text = FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          maxLines: 1,
          style: AppTypography.meta(Theme.of(context).textTheme)?.copyWith(
            color: isUpdate ? lightColor : darkColor,
            height: 1,
            fontWeight: FontWeight.w900,
          ),
        ),
      );

      // 两类书架都将角标叠在整张卡片上。旋转余量计入尺寸，窄列按比例缩小。
      return Positioned.fill(
        child: IgnorePointer(
          child: FractionallySizedBox(
            alignment: Alignment.topRight,
            widthFactor: 0.8,
            heightFactor: 0.4,
            child: FittedBox(
              alignment: Alignment.topRight,
              fit: BoxFit.scaleDown,
              child: isUpdate
                  ? _burst(text, lightColor, darkColor)
                  : _rectangle(text, lightColor, darkColor),
            ),
          ),
        ),
      );
    }
    return Positioned(
      top: 0,
      right: 0,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: isUpdate
              ? AppStatusColors.updateAccent
              : AppStatusColors.unreadAccent,
          borderRadius: const BorderRadius.only(
            topRight: Radius.circular(12),
            bottomLeft: Radius.circular(10),
          ),
        ),
        child: Text(
          label,
          style: AppTypography.meta(Theme.of(context).textTheme)?.copyWith(
            color: isUpdate
                ? AppStatusColors.onUpdateAccent
                : AppStatusColors.onUnreadAccent,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _burst(Widget text, Color outline, Color fill) {
    return InkBurstBadge(outline: outline, fill: fill, child: text);
  }

  Widget _rectangle(Widget text, Color fill, Color outline) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs, right: 7),
      child: Container(
        width: 40,
        height: 22,
        decoration: BoxDecoration(
          color: fill,
          border: Border.all(color: outline, width: 1.5),
        ),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
        child: text,
      ),
    );
  }
}

/// 墨线主题共用的爆炸形角标。书架更新角标和评论合并人数角标使用同一轮廓。
class InkBurstBadge extends StatelessWidget {
  const InkBurstBadge({
    super.key,
    required this.outline,
    required this.fill,
    required this.child,
    this.width = 54,
    this.height = 40,
    this.padding = const EdgeInsets.all(AppSpacing.md),
    this.layoutHeight,
  });

  final Color outline;
  final Color fill;
  final Widget child;
  final double width;
  final double height;
  final EdgeInsetsGeometry padding;
  final double? layoutHeight;

  @override
  Widget build(BuildContext context) {
    final visual = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: 3,
        vertical: AppSpacing.xs,
      ),
      child: Transform.rotate(
        angle: 8 * math.pi / 180,
        child: CustomPaint(
          painter: InkBurstPainter(outline, fill),
          child: SizedBox(
            width: width,
            height: height,
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
    if (layoutHeight == null) return visual;
    return SizedBox(
      width: width + 6,
      height: layoutHeight,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            top: (layoutHeight! - height - AppSpacing.xs * 2) / 2,
            child: visual,
          ),
        ],
      ),
    );
  }
}

class InkBurstPainter extends CustomPainter {
  const InkBurstPainter(this.outline, this.fill);

  final Color outline;
  final Color fill;

  // 预览稿的百分比坐标。两次填充同一轮廓，尖角不会因描边斜接向外延伸。
  static final _burst = Path()
    ..moveTo(0, 19)
    ..lineTo(23, 25)
    ..lineTo(20, 0)
    ..lineTo(40, 18)
    ..lineTo(53, 0)
    ..lineTo(60, 18)
    ..lineTo(87, 2)
    ..lineTo(81, 29)
    ..lineTo(100, 24)
    ..lineTo(90, 48)
    ..lineTo(100, 70)
    ..lineTo(80, 71)
    ..lineTo(86, 99)
    ..lineTo(58, 81)
    ..lineTo(42, 100)
    ..lineTo(39, 81)
    ..lineTo(10, 94)
    ..lineTo(18, 69)
    ..lineTo(0, 64)
    ..lineTo(10, 46)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    void layer(Color color, double inset) {
      canvas.save();
      canvas.translate(inset, inset);
      canvas.scale(
        (size.width - inset * 2) / 100,
        (size.height - inset * 2) / 100,
      );
      canvas.drawPath(_burst, Paint()..color = color);
      canvas.restore();
    }

    layer(outline, 0);
    layer(fill, 2.5);
  }

  @override
  bool shouldRepaint(InkBurstPainter oldDelegate) =>
      outline != oldDelegate.outline || fill != oldDelegate.fill;
}
