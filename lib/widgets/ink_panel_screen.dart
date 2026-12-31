import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';

/// 分镜网点。首页只落在两个对角，详情横幅则铺满黑白画面。
class InkPanelScreen extends CustomPainter {
  const InkPanelScreen(this.color, {this.corners = false});

  final Color color;
  final bool corners;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final paint = Paint()
      ..color = color.withValues(alpha: .38)
      ..strokeWidth = 1.35
      ..strokeCap = StrokeCap.round;
    final w = size.width;
    final h = size.height;
    final dots = <Offset>[];
    for (double y = 2; y < h; y += 3.6) {
      final end = corners ? w * (.34 - y / h * .66) : w;
      if (end <= 0) break;
      for (double x = 2; x < end; x += 3.6) {
        dots.add(Offset(x, y));
        if (corners) dots.add(Offset(w - x, h - y));
      }
    }
    canvas.drawPoints(PointMode.points, dots, paint);
    if (!corners) return;

    // 集中线沿画框向内收尖，保留中间的原图。
    final rays = Path();
    for (final (start, width, length) in const [
      (.0, .044, .58),
      (.07, .012, .29),
      (.20, .009, .35),
      (.76, .012, .24),
      (.92, .018, .32),
    ]) {
      final x = start * w;
      final tip = Offset(x, 0) + Offset(w / 2 - x, h / 2) * length;
      rays.addPolygon([Offset(x, 0), Offset(x + width * w, 0), tip], true);
    }
    for (final (y, width, length) in const [
      (.06, .025, .21),
      (.16, .013, .13),
      (.74, .011, .15),
      (.82, .026, .24),
    ]) {
      rays.addPolygon([
        Offset(0, y * h),
        Offset(0, (y + width) * h),
        Offset(w * length, (y + (.5 - y) * length * 2) * h),
      ], true);
    }
    canvas.drawPath(rays, paint..color = color);
    canvas.save();
    canvas.translate(w, h);
    canvas.scale(-1, -1);
    canvas.drawPath(rays, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(InkPanelScreen oldDelegate) =>
      color != oldDelegate.color || corners != oldDelegate.corners;
}

/// 首页横幅与漫绘设置标题共用的干笔刷底纹。
class InkBrushStroke extends CustomPainter {
  const InkBrushStroke(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Path()
      ..moveTo(4, 3)
      ..lineTo(w * .74, 0)
      ..lineTo(w * .65, 2)
      ..lineTo(w, 1)
      ..lineTo(w - 9, h * .24)
      ..lineTo(w - 2, h * .21)
      ..lineTo(w - 13, h * .62)
      ..lineTo(w - 4, h * .57)
      ..lineTo(w - 15, h - 7)
      ..lineTo(w - 1, h - 5)
      ..lineTo(1, h - 3)
      ..lineTo(6, h * .7)
      ..lineTo(0, h * .74)
      ..lineTo(6, h * .27)
      ..lineTo(1, h * .3)
      ..close()
      ..moveTo(8, h - 2)
      ..lineTo(w * .75, h - 3)
      ..lineTo(16, h)
      ..close();
    canvas.drawPath(stroke, Paint()..color = color);
  }

  @override
  bool shouldRepaint(InkBrushStroke oldDelegate) => color != oldDelegate.color;
}
