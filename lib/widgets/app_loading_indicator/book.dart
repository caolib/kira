part of 'ink_loading_painter.dart';

final _cover = Path()
  ..moveTo(4, 46)
  ..quadraticBezierTo(32, 41, 60, 53)
  ..quadraticBezierTo(88, 41, 116, 46)
  ..lineTo(116, 99)
  ..quadraticBezierTo(87, 94, 68, 104)
  ..quadraticBezierTo(60, 111, 52, 104)
  ..quadraticBezierTo(31, 95, 4, 99)
  ..close();
final _pageEdges = Path()
  ..moveTo(0, 96)
  ..quadraticBezierTo(16, 82, 51, 87)
  ..lineTo(51, 94)
  ..quadraticBezierTo(18, 91, 0, 101)
  ..close();
final _edgeLine = Path()
  ..moveTo(9, 96)
  ..quadraticBezierTo(21, 91, 43, 91);

extension _Book on _Frame {
  void book(double t) {
    final beat = t / .72;
    final page = beat.floor();
    final phase = beat % 1;
    canvas.translate(0, _pulse(phase, 0, .26) * 1.6 - 1);
    shape(_cover, ink);
    for (final side in const [-1.0, 1.0]) {
      canvas.save();
      canvas.translate(60, 0);
      canvas.scale(side, 1);
      shape(_pageEdges, paper, tiny ? 4 : 2.6);
      if (large) line(_edgeLine, 1.5);
      canvas.restore();
    }

    // 每 0.72 秒掀一页，上一页尚未落下时下一页就已起卷。
    const span = 1.34;
    leaf(1, page - 2);
    leaf(0, page + 1);
    leaf(_smooth((1 + phase) / span), page - 1);
    leaf(_smooth(phase / span), page);

    final speed = _pulse(phase, .38, .54);
    if (tiny || speed <= .05) return;
    final color = ink.withValues(alpha: min(1, 4 * speed));
    mark(23, 26, -9 * speed, -11 * speed, 3.5, color);
    mark(17, 32, -11 * speed, -4 * speed, 3, color);
    if (large) mark(29, 23, -4 * speed, -10 * speed, 2.4, color);
  }

  void leaf(double turn, int page) {
    final lift = sin(turn * pi);
    final slope = cos(turn * pi);

    // u 从书脊到外沿，v 从页眉到页脚。纸面、分格和插画共用同一曲面。
    Offset project(double u, double v) {
      final curl = sin(pi * u);
      return Offset(
        60 + (46 * u * slope + 7.5 * curl * lift) * (1 - .032 * v),
        48 -
            6 * u -
            5.7 * curl -
            lift * (35 * u + 1.3 * curl) +
            v * (48 - 2 * u + lift * 3),
      );
    }

    Path patch(
      double left,
      double top,
      double right,
      double bottom,
      Color color, [
      double width = 0,
    ]) {
      const steps = 12;
      final step = (right - left) / steps;
      final path = Path()
        ..addPolygon([
          for (var i = 0; i <= steps; i++) project(left + step * i, top),
          for (var i = steps; i >= 0; i--) project(left + step * i, bottom),
        ], true);
      shape(path, color, width);
      return path;
    }

    final sheet = patch(0, 0, 1, 1, paper, tiny ? 5 : 3.3);
    if (tiny || slope.abs() < .26) return;
    canvas.save();
    canvas.clipPath(sheet);
    if (slope.abs() < .86) patch(0, .02, 1, .98, shade);
    if ((page + (slope < 0 ? 1 : 0)).isOdd) {
      patch(.16, .16, .85, .55, ink);
      shape(
        Path()..addPolygon([
          project(.22, .49),
          project(.48, .23),
          project(.68, .49),
        ], true),
        paper,
      );
      if (large) {
        final sun = project(.72, .29);
        oval(sun.dx, sun.dy, 2.4 * slope.abs(), 2.4, paper);
      }
      patch(.16, .65, .84, .71, ink);
      patch(.16, .8, .64, .86, ink);
    } else {
      patch(.15, .17, .83, .23, ink);
      patch(.15, .32, .65, .38, ink);
      patch(.15, .47, .48, .84, ink);
      patch(.57, .47, .84, .84, large ? paper : ink, large ? 1.9 : 0);
      if (large) {
        for (var i = 0; i < 3; i++) {
          canvas.drawLine(
            project(.58, .55 + .12 * i),
            project(.83, .49 + .12 * i),
            stroke
              ..color = ink
              ..strokeWidth = 1.1,
          );
        }
      }
    }
    canvas.restore();
  }
}
