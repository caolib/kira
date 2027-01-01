import 'dart:math' as math;

import 'package:flutter/material.dart';

/// 漫绘集中线，尖端只在四边留白内活动。标题用斜框，热评用直框。
class InkFocusLines extends CustomPainter {
  const InkFocusLines(this.color, {required this.reach});

  final Color color;
  final Offset reach;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    draw(canvas, size, color, reach, [
      rect.topLeft,
      rect.topRight,
      rect.bottomRight,
      rect.bottomLeft,
    ]);
  }

  static void draw(
    Canvas canvas,
    Size size,
    Color color,
    Offset reach,
    List<Offset> corners,
  ) {
    if (size.shortestSide < 6) return;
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
    final center = size.center(Offset.zero);
    final safeX = math.max(1.0, center.dx - reach.dx);
    final safeY = math.max(1.0, center.dy - reach.dy);
    final rays = Path();
    for (var i = 0; i < 4; i++) {
      final edge = corners[(i + 1) % 4] - corners[i];
      if (edge.distance < 6) continue;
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
    canvas.drawPath(rays, Paint()..color = color);
  }

  @override
  bool shouldRepaint(InkFocusLines oldDelegate) =>
      color != oldDelegate.color || reach != oldDelegate.reach;
}
