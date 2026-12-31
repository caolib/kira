import 'dart:math';

import 'package:flutter/material.dart';

part 'book.dart';
part 'dash.dart';
part 'comic.dart';

enum InkLoadingScene {
  book(1440, 350),
  dash(2760, 370),
  comic(2100, 1100);

  const InkLoadingScene(this._periodMs, this._stillMs);

  final int _periodMs;
  final int _stillMs;

  Duration get duration => Duration(milliseconds: _periodMs);
  double get stillFrame => _stillMs / _periodMs;
}

class InkLoadingPainter extends CustomPainter {
  InkLoadingPainter(
    this.scene,
    this.progress, {
    required this.ink,
    required this.paper,
  }) : dark = ThemeData.estimateBrightnessForColor(paper) == Brightness.dark,
       super(repaint: progress);

  final InkLoadingScene scene;
  final Animation<double> progress;
  final Color ink;
  final Color paper;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final side = size.shortestSide;
    final frame = _Frame(canvas, side, this);
    final seconds = progress.value * scene._periodMs / 1000;
    canvas.save();
    canvas.translate((size.width - side) / 2, (size.height - side) / 2);
    canvas.scale(side / 120);
    canvas.clipRect(const Rect.fromLTWH(0, 0, 120, 120));
    switch (scene) {
      case InkLoadingScene.book:
        frame.book(seconds);
      case InkLoadingScene.dash:
        frame.dash(seconds);
      case InkLoadingScene.comic:
        frame.comic(seconds);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(InkLoadingPainter oldDelegate) =>
      scene != oldDelegate.scene ||
      progress != oldDelegate.progress ||
      ink != oldDelegate.ink ||
      paper != oldDelegate.paper;
}

const _tau = 2 * pi;

double _smooth(double t) {
  final x = t.clamp(0.0, 1.0);
  return x * x * (3 - 2 * x);
}

double _pulse(double t, double start, double length) =>
    sin(pi * ((t - start) / length).clamp(0.0, 1.0));

/// 统一用 120 × 120 画布；按实际逻辑尺寸决定是否保留细线和网点。
class _Frame {
  _Frame(this.canvas, double side, InkLoadingPainter painter)
    : tiny = side < 26,
      large = side > 50,
      ink = painter.ink,
      paper = painter.paper,
      dark = painter.dark;

  final Canvas canvas;
  final bool tiny;
  final bool large;
  final Color ink;
  final Color paper;
  final bool dark;
  late final shade = Color.lerp(paper, ink, dark ? .235 : .098)!;
  late final scarf = Color.lerp(paper, ink, dark ? .25 : .134)!;

  final fill = Paint();
  final stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  void shape(Path path, Color color, [double width = 0]) {
    canvas.drawPath(path, fill..color = color);
    if (width > 0) line(path, width);
  }

  void line(Path path, double width, [Color? color]) {
    canvas.drawPath(
      path,
      stroke
        ..color = color ?? ink
        ..strokeWidth = width,
    );
  }

  void oval(
    double x,
    double y,
    double rx,
    double ry,
    Color color, {
    double angle = 0,
    double border = 0,
  }) {
    canvas.save();
    canvas.translate(x, y);
    if (angle != 0) canvas.rotate(angle);
    final rect = Rect.fromLTRB(-rx, -ry, rx, ry);
    canvas.drawOval(rect, fill..color = color);
    if (border > 0) {
      canvas.drawOval(
        rect,
        stroke
          ..color = paper
          ..strokeWidth = border,
      );
    }
    canvas.restore();
  }

  /// 粗起笔、尖收笔的速度线。
  void mark(
    double x,
    double y,
    double dx,
    double dy,
    double weight,
    Color color,
  ) {
    final scale = weight / (2 * sqrt(dx * dx + dy * dy));
    final a = dy * scale;
    final b = -dx * scale;
    shape(
      Path()
        ..moveTo(x + a, y + b)
        ..lineTo(x + dx, y + dy)
        ..lineTo(x - a, y - b)
        ..close(),
      color,
    );
  }
}
