part of 'ink_loading_painter.dart';

class _Panel {
  _Panel(List<Offset> points)
    : path = Path()..addPolygon(points, true),
      // 斜切线 x + 0.3y = 常量，两端各留一个边框的余量。
      start = points.map(_project).reduce(min) - 4,
      end = points.map(_project).reduce(max) + 4;

  static double _project(Offset point) => point.dx + .3 * point.dy;

  final Path path;
  final double start;
  final double end;
}

final _eyePanel = _Panel(const [
  Offset(9, 9),
  Offset(111, 9),
  Offset(111, 49),
  Offset(9, 65),
]);
final _speedPanel = _Panel(const [
  Offset(9, 70),
  Offset(56, 62),
  Offset(40, 111),
  Offset(9, 111),
]);
final _burstPanel = _Panel(const [
  Offset(63, 61),
  Offset(111, 54),
  Offset(111, 111),
  Offset(47, 111),
]);

final _eye = Path()
  ..moveTo(-34, 1)
  ..quadraticBezierTo(-5, -20, 31, -9)
  ..quadraticBezierTo(23, 13, -4, 14)
  ..quadraticBezierTo(-24, 13, -34, 1)
  ..close();
final _lash = Path()
  ..moveTo(-40, 6)
  ..quadraticBezierTo(-17, -20, 31, -13)
  ..lineTo(42, -17)
  ..lineTo(35, -10)
  ..lineTo(41, -10)
  ..quadraticBezierTo(32, -6, 25, -2)
  ..quadraticBezierTo(5, -16, -30, 2)
  ..close();
final _focus = Path()
  ..addPolygon(const [Offset(6, 11), Offset(50, 26), Offset(20, 11)], true)
  ..addPolygon(const [Offset(106, 10), Offset(75, 21), Offset(94, 10)], true)
  ..addPolygon(const [Offset(10, 56), Offset(35, 47), Offset(10, 50)], true);
final _burst = Path()
  ..addPolygon(const [
    Offset(-5, -11),
    Offset(-15, -29),
    Offset(1, -15),
    Offset(11, -33),
    Offset(11, -14),
    Offset(30, -21),
    Offset(16, -5),
    Offset(34, 1),
    Offset(16, 5),
    Offset(26, 22),
    Offset(7, 13),
    Offset(2, 31),
    Offset(-6, 14),
    Offset(-31, 24),
    Offset(-16, 6),
    Offset(-35, -1),
    Offset(-15, -6),
    Offset(-23, -15),
  ], true);
final _exclamation = Path()
  ..addPolygon(const [
    Offset(-3, -11),
    Offset(6, -12),
    Offset(3, 2),
    Offset(-2, 3),
  ], true)
  ..addOval(Rect.fromCircle(center: const Offset(-.5, 8), radius: 3.2));

Path _dots(Rect rect, double step, double radius) {
  final path = Path();
  for (var row = 0; row * step < rect.height; row++) {
    for (var i = row.isOdd ? .5 : 0.0; i * step < rect.width; i++) {
      final center = Offset(rect.left + step * i, rect.top + step * row);
      path.addOval(Rect.fromCircle(center: center, radius: radius));
    }
  }
  return path;
}

final _eyeDots = _dots(const Rect.fromLTWH(8, 11, 102, 23), 4.1, .96);
final _burstDots = _dots(const Rect.fromLTWH(47, 54, 65, 58), 4.8, 1.12);

extension _Comic on _Frame {
  void comic(double t) {
    final phase = (t / 2.1) % 1;
    final border = tiny ? 6.5 : 4.0;
    void panel(_Panel panel, double start, VoidCallback draw) {
      final enter = ((phase - start) / .175).clamp(0.0, 1.0);
      final exit = _smooth((phase - .78 - start * .39) / .103);
      final extent = panel.end - panel.start;
      final left = panel.start + extent * exit;
      final right = panel.start + extent * (1 - (1 - enter) * (1 - enter));
      canvas.save();
      canvas.clipPath(panel.path);
      line(panel.path, border * 1.6, ink.withValues(alpha: .18));
      if (left < right) {
        canvas.clipPath(
          Path()
            ..moveTo(left, 0)
            ..lineTo(right, 0)
            ..lineTo(right - 36, 120)
            ..lineTo(left - 36, 120)
            ..close(),
        );
        draw();
        line(panel.path, border * 2);
      }
      canvas.restore();
    }

    panel(_eyePanel, 0, () => closeUp(phase));
    panel(_speedPanel, .18, () {
      shape(_speedPanel.path, ink);
      for (var j = 0; j < 7; j++) {
        final s = (t * 2.8 + j * .292) % 1;
        mark(-8 + 38 * s, 75.0 + 6 * j, 40, -14, 3.8, paper);
      }
      if (!tiny) mark(12, 108, 27, -22, 5, paper);
    });
    panel(_burstPanel, .36, () {
      if (large) shape(_burstDots, ink);
      final pop = _pulse(phase, .44, .25);
      canvas.save();
      canvas.translate(84, 85);
      canvas.scale(.78 + .32 * pop);
      shape(_burst, paper, 3.9);
      shape(_exclamation, ink);
      canvas.restore();
    });
  }

  void closeUp(double phase) {
    if (large) shape(_eyeDots, ink);
    final blink = 1 - .96 * _pulse(phase, .596, .09);
    canvas.save();
    canvas.translate(58, 35);
    canvas.skew(0, -.13);
    canvas.scale(1, blink);
    shape(_eye, paper, 2.7);
    canvas.save();
    canvas.clipPath(_eye);
    final look = -5 + 10 * _smooth((phase - .27) / .085);
    oval(look, -2, 13, 16, ink);
    oval(look + 4, -6, 4.8, 4.8, paper);
    if (large) {
      oval(look - 4, 6, 2.1, 2.1, paper);
      canvas.drawLine(
        Offset(look + 4, 9),
        Offset(look + 8, 5),
        stroke
          ..color = paper
          ..strokeWidth = 1.6,
      );
    }
    canvas.restore();
    shape(_lash, ink);
    canvas.restore();
    shape(_focus, ink);
  }
}
