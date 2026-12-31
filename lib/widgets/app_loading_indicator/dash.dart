part of 'ink_loading_painter.dart';

final _puff = Path()
  ..moveTo(8, 2)
  ..quadraticBezierTo(-10, 6, -10, -1)
  ..quadraticBezierTo(-11, -6, -6, -6)
  ..quadraticBezierTo(-4, -12, 1, -8)
  ..quadraticBezierTo(6, -8, 5, -3)
  ..close();
final _paw = Path()
  ..moveTo(-6, -3)
  ..quadraticBezierTo(-2, -7, 4, -4)
  ..quadraticBezierTo(14, -4, 13, 3)
  ..quadraticBezierTo(7, 7, -6, 5)
  ..close();
final _ears = Path()
  ..moveTo(-26, -26)
  ..lineTo(-17, -22)
  ..lineTo(-24, -18)
  ..close()
  ..moveTo(14, -22)
  ..lineTo(20, -28)
  ..lineTo(19, -19)
  ..close();
final _mouth = Path()
  ..moveTo(4, 7)
  ..quadraticBezierTo(6, 10, 8, 6)
  ..quadraticBezierTo(10, 9, 12, 6);
final _cheek = Path()
  ..moveTo(-14, 2)
  ..lineTo(-16, 5)
  ..moveTo(-10, 3)
  ..lineTo(-12, 6);
final _collar = Path()
  ..moveTo(-20, 12)
  ..quadraticBezierTo(-3, 22, 21, 13)
  ..quadraticBezierTo(9, 27, -15, 20)
  ..lineTo(-23, 16)
  ..close();

/// 向右跑：着地的脚随地面从右向左蹬，离地后才向右收回。
(double, double, double) _stepAt(double phase) {
  if (phase < .36) return (83 - 40 * phase / .36, 92, 0);
  final u = (phase - .36) / .64;
  final x = 43 + 40 * _smooth(u) - (40 / .36) * .64 * u * (1 - u) * (1 - 2 * u);
  final y = 92 - 17 * sin(pi * u) * (1 + .29 * sin(_tau * u));
  final tilt = 1.15 * _pulse(u, 0, .59) - .34 * _pulse(u, .59, .41);
  return (x, y, tilt);
}

extension _Dash on _Frame {
  void dash(double t) {
    final step = t / .69;
    final angle = step * _tau;
    final phase = (step * 2 - .36) % 1;
    final bounce = sin(phase * pi);
    final flight = bounce * bounce;
    final y = 62 - 7.5 * flight;
    final lean = 1.6 * sin(_tau * phase);
    oval(62, 98, 23 - 6 * flight, 2.2, shade);
    if (!tiny) trails(t, step);
    foot(-1, (step + .5) % 1, y);
    foot(1, step % 1, y);

    canvas.save();
    canvas.translate(64 + lean, y);
    flutterScarf(angle);
    final squash = .96 + .07 * flight;
    canvas.scale(1 / squash, squash);
    silhouette(3.8 * cos(angle * 2 - .45));
    final blink = 1 - .95 * _pulse(t / 2.76, .82, .043);
    for (final (x, width) in const [(-3.0, 5.6), (16.0, 4.6)]) {
      oval(x, -4, width, 8 * blink, paper, angle: .08);
      if (large && blink > .5) {
        oval(x + 1.6, -3, 2.5, 4.8, ink);
        oval(x + .6, -5, 1.1, 1.3, paper);
      }
    }
    if (!tiny) {
      line(_mouth, 2, paper);
      line(_cheek, 1.8, paper);
      shape(_collar, scarf, 1.7);
      final swing = angle + .07 * _tau;
      final stride = cos(swing);
      oval(
        -13 - 15 * stride,
        14 + 4 * sin(swing),
        8.5,
        6.3,
        ink,
        angle: -.4 + .6 * stride,
        border: 2.3,
      );
      if (large) {
        oval(
          21 + 7 * stride,
          13 - 3 * sin(swing),
          6.5,
          5.3,
          ink,
          angle: -.5,
          border: 2,
        );
      }
    }
    canvas.restore();
  }

  void trails(double t, double step) {
    const heights = [37.0, 50.0, 64.0];
    for (var j = 0; j < heights.length; j++) {
      final q = (t / .36 + j * .32) % 1;
      final s = sin(q * pi);
      mark(43 - 30 * q, heights[j], -(10 + 16 * s), 1, 3.2 * s, ink);
    }
    for (var j = 0; j < 2; j++) {
      final q = (step + j / 2 - .34) % 1;
      canvas.save();
      canvas.translate(45 - q * 41, 91 - 13 * q * q);
      canvas.scale(sin(pi * q));
      shape(_puff, paper, 2.4);
      canvas.restore();
    }
  }

  void foot(int side, double phase, double bodyY) {
    final (x, y, tilt) = _stepAt(phase);
    final kneeX = 65 + (x - 63) * .55 + (92 - y) * .68;
    final kneeY = (y + bodyY + 10) / 2;
    line(
      Path()
        ..moveTo(64.0 + side * 3, bodyY + 8)
        ..quadraticBezierTo(kneeX, kneeY, x, y),
      tiny ? 9 : 7,
    );
    canvas.save();
    canvas.translate(x, y);
    canvas.rotate(tilt);
    shape(_paw, ink, 1.5);
    if (large) {
      canvas.drawLine(
        const Offset(-3, 2),
        const Offset(9, 1),
        stroke
          ..color = paper
          ..strokeWidth = 1.6,
      );
    }
    canvas.restore();
  }

  void flutterScarf(double angle) {
    final wave = sin(angle * 1.5) * 7.5;
    final tip = cos(angle * 1.5) * 6;
    shape(
      Path()
        ..moveTo(-12, 2)
        ..quadraticBezierTo(-26, wave - 8, -37, -1 - wave)
        ..quadraticBezierTo(-44, 3 - wave, -55, tip - 4)
        ..lineTo(-47, tip + 5)
        ..lineTo(-53, tip + 11)
        ..quadraticBezierTo(-45, tip + 14, -36, 11 - wave)
        ..quadraticBezierTo(-26, wave + 2, -13, 14)
        ..close(),
      scarf,
      3.5,
    );
    if (large) {
      shape(
        Path()
          ..moveTo(-13, 10)
          ..quadraticBezierTo(-29, 9 + tip, -41, 18 - tip)
          ..lineTo(-35, 23 - tip)
          ..quadraticBezierTo(-26, 13 + tip, -10, 15)
          ..close(),
        ink,
      );
    }
  }

  void silhouette(double flick) {
    shape(
      Path()
        ..moveTo(-25, -10)
        ..quadraticBezierTo(-31, -24 + flick, -30, -32 + flick)
        ..quadraticBezierTo(-20, -31, -11, -25)
        ..quadraticBezierTo(-2, -28, 8, -24)
        ..quadraticBezierTo(17, -32, 24, -34 - flick)
        ..lineTo(23, -13)
        ..quadraticBezierTo(30, -5, 27, 6)
        ..lineTo(32, 5)
        ..lineTo(27, 12)
        ..quadraticBezierTo(23, 22, 5, 23)
        ..quadraticBezierTo(-14, 25, -23, 17)
        ..lineTo(-31, 18)
        ..lineTo(-27, 10)
        ..lineTo(-35, 8)
        ..quadraticBezierTo(-30, 5, -28, 1)
        ..quadraticBezierTo(-29, -6, -25, -10)
        ..close(),
      ink,
      2.3,
    );
    if (large) shape(_ears, paper);
  }
}
