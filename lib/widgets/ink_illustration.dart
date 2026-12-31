import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/ink_theme.dart';

part 'ink_illustration_parts/animals.dart';
part 'ink_illustration_parts/desk.dart';
part 'ink_illustration_parts/journeys.dart';

/// A static margin drawing. [slot] identifies a location, not a list index
/// or a widget instance. Use a page prefix when reusing the same layout.
class InkIllustration extends StatelessWidget {
  const InkIllustration({
    super.key,
    required this.slot,
    this.width = 56,
    this.height = 32,
    this.seed,
    this.optional = false,
  });

  final String slot;
  final double width;
  final double height;
  final int? seed;
  final bool optional;

  static final _sessionSeed = math.Random().nextInt(1 << 30);

  @override
  Widget build(BuildContext context) {
    final theme = InkTheme.maybeOf(context);
    if (theme == null || width < 28 || height < 18) {
      return const SizedBox.shrink();
    }

    // Keep both decisions independent of build order, theme and constraints.
    // Use a fixed hash so numbered neighbours stay distinct even if they
    // are built out of order. A new session changes the starting drawing.
    var roll = seed ?? _sessionSeed;
    for (final unit in slot.codeUnits) {
      roll = (roll * 37 + unit) & 0x3fffffff;
    }
    if (optional && math.Random(roll).nextBool()) {
      return const SizedBox.shrink();
    }
    final drawing = _Drawing.values[roll % _Drawing.values.length];
    return LayoutBuilder(
      builder: (context, constraints) {
        if (width > constraints.maxWidth || height > constraints.maxHeight) {
          return const SizedBox.shrink();
        }
        return IgnorePointer(
          child: ExcludeSemantics(
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: CustomPaint(
                size: Size(width, height),
                painter: _InkPainter(drawing, theme.solid, theme.paper),
              ),
            ),
          ),
        );
      },
    );
  }
}

enum _Drawing {
  cat(Size(62, 46)),
  paws(Size(74, 38)),
  comet(Size(78, 40)),
  peekingCat(Size(62, 46)),
  plane(Size(76, 44)),
  sleepingCat(Size(76, 44)),
  book(Size(64, 46)),
  pen(Size(76, 44)),
  rabbit,
  whale,
  sparrow,
  panda,
  jellyfish,
  fox,
  snail,
  owl,
  teacup,
  bookStack,
  letter,
  deskLamp,
  camera,
  headphones,
  inkBottle,
  alarmClock,
  rocket,
  ringedPlanet,
  paperBoat,
  tent,
  rainCloud,
  sprout,
  mountains,
  hotAirBalloon;

  const _Drawing([this.bounds = const Size(72, 44)]);
  final Size bounds;
}

class _InkPainter extends CustomPainter {
  const _InkPainter(this.drawing, this.ink, this.paper);

  final _Drawing drawing;
  final Color ink;
  final Color paper;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.45
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = paper;
    final bounds = drawing.bounds;
    final scale = math.min(
      size.width / bounds.width,
      size.height / bounds.height,
    );
    canvas.save();
    canvas.translate(
      (size.width - bounds.width * scale) / 2,
      (size.height - bounds.height * scale) / 2,
    );
    canvas.scale(scale);
    late final sketch = _Sketch(canvas, stroke, fill);
    switch (drawing) {
      case _Drawing.cat:
        _cat(canvas, stroke, fill);
      case _Drawing.paws:
        _paws(canvas, fill..color = ink);
      case _Drawing.comet:
        _comet(canvas, stroke);
      case _Drawing.peekingCat:
        _peekingCat(canvas, stroke, fill);
      case _Drawing.plane:
        _plane(canvas, stroke);
      case _Drawing.sleepingCat:
        _sleepingCat(canvas, stroke, fill);
      case _Drawing.book:
        _book(canvas, stroke, fill);
      case _Drawing.pen:
        _pen(canvas, stroke, fill..color = ink);
      case _Drawing.rabbit:
        sketch.rabbit();
      case _Drawing.whale:
        sketch.whale();
      case _Drawing.sparrow:
        sketch.sparrow();
      case _Drawing.panda:
        sketch.panda();
      case _Drawing.jellyfish:
        sketch.jellyfish();
      case _Drawing.fox:
        sketch.fox();
      case _Drawing.snail:
        sketch.snail();
      case _Drawing.owl:
        sketch.owl();
      case _Drawing.teacup:
        sketch.teacup();
      case _Drawing.bookStack:
        sketch.bookStack();
      case _Drawing.letter:
        sketch.letter();
      case _Drawing.deskLamp:
        sketch.deskLamp();
      case _Drawing.camera:
        sketch.camera();
      case _Drawing.headphones:
        sketch.headphones();
      case _Drawing.inkBottle:
        sketch.inkBottle();
      case _Drawing.alarmClock:
        sketch.alarmClock();
      case _Drawing.rocket:
        sketch.rocket();
      case _Drawing.ringedPlanet:
        sketch.ringedPlanet();
      case _Drawing.paperBoat:
        sketch.paperBoat();
      case _Drawing.tent:
        sketch.tent();
      case _Drawing.rainCloud:
        sketch.rainCloud();
      case _Drawing.sprout:
        sketch.sprout();
      case _Drawing.mountains:
        sketch.mountains();
      case _Drawing.hotAirBalloon:
        sketch.hotAirBalloon();
    }
    canvas.restore();
  }

  void _cat(Canvas canvas, Paint stroke, Paint fill) {
    final head = Path()
      ..moveTo(11, 30)
      ..cubicTo(10, 25, 12, 22, 13, 20)
      ..lineTo(14, 6)
      ..lineTo(25, 14)
      ..quadraticBezierTo(29, 12, 38, 14)
      ..lineTo(48, 5)
      ..lineTo(49, 21)
      ..quadraticBezierTo(55, 32, 46, 36)
      ..quadraticBezierTo(32, 39, 18, 36)
      ..close();
    canvas.drawPath(head, fill);
    canvas.drawPath(head, stroke);
    canvas.drawPath(
      Path()
        ..moveTo(21, 23)
        ..lineTo(21, 26)
        ..moveTo(38, 23)
        ..lineTo(38, 26)
        ..moveTo(26, 29)
        ..quadraticBezierTo(28, 32, 30, 28)
        ..quadraticBezierTo(32, 32, 35, 29)
        ..moveTo(5, 25)
        ..lineTo(13, 27)
        ..moveTo(5, 33)
        ..lineTo(13, 31)
        ..moveTo(49, 27)
        ..lineTo(57, 24)
        ..moveTo(50, 31)
        ..lineTo(58, 33)
        ..moveTo(8, 37)
        ..lineTo(54, 38),
      stroke,
    );
    for (final x in [15.0, 37.0]) {
      final paw = Path()
        ..moveTo(x, 40)
        ..relativeQuadraticBezierTo(-1, -9, 6, -8)
        ..relativeQuadraticBezierTo(6, 1, 5, 8)
        ..relativeQuadraticBezierTo(-6, 4, -11, 0);
      canvas.drawPath(paw, fill);
      canvas.drawPath(paw, stroke);
    }
  }

  void _paws(Canvas canvas, Paint fill) {
    final pad = Path()
      ..moveTo(-9, 5)
      ..quadraticBezierTo(-11, 2, -7, -2)
      ..lineTo(-3, -7)
      ..quadraticBezierTo(0, -11, 4, -6)
      ..lineTo(9, 0)
      ..quadraticBezierTo(13, 9, 5, 8)
      ..quadraticBezierTo(1, 6, -4, 8)
      ..quadraticBezierTo(-9, 10, -9, 5);
    for (final (x, y, angle, scale) in const [
      (16.0, 27.0, 32, .77),
      (48.0, 17.0, 52, .87),
    ]) {
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(angle * math.pi / 180);
      canvas.scale(scale);
      canvas.drawPath(pad, fill);
      for (final (toe, tilt) in const [
        (Offset(-11, -7), -23),
        (Offset(-4, -13), 0),
        (Offset(4.4, -13), 10),
        (Offset(11.3, -6.5), 30),
      ]) {
        canvas.save();
        canvas.translate(toe.dx, toe.dy);
        canvas.rotate(tilt * math.pi / 180);
        canvas.drawOval(const Rect.fromLTRB(-2.6, -4, 2.6, 4), fill);
        canvas.restore();
      }
      canvas.restore();
    }
  }

  void _comet(Canvas canvas, Paint stroke) {
    canvas.drawPath(
      Path()
        ..moveTo(45, 13)
        ..lineTo(56, 15)
        ..lineTo(64, 6)
        ..lineTo(65, 18)
        ..lineTo(75, 24)
        ..lineTo(63, 26)
        ..lineTo(59, 36)
        ..lineTo(54, 25)
        ..lineTo(43, 24)
        ..lineTo(51, 20)
        ..close()
        ..moveTo(5, 27)
        ..quadraticBezierTo(16, 11, 38, 11)
        ..moveTo(21, 23)
        ..quadraticBezierTo(30, 16, 42, 16)
        ..moveTo(20, 8)
        ..lineTo(14, 9)
        ..moveTo(17, 5)
        ..lineTo(17.5, 12)
        ..moveTo(33, 31)
        ..lineTo(40, 31)
        ..moveTo(37, 27)
        ..lineTo(37, 35),
      stroke,
    );
  }

  void _peekingCat(Canvas canvas, Paint stroke, Paint fill) {
    // A tilted head peering around the edge of the page.
    final head = Path()
      ..moveTo(16, 13)
      ..lineTo(24, 7)
      ..lineTo(34, 12)
      ..lineTo(46, 6)
      ..lineTo(44, 21)
      ..cubicTo(52, 35, 33, 43, 16, 36);
    canvas.drawPath(head, fill);
    canvas.drawPath(head, stroke);
    canvas.drawPath(
      Path()
        ..moveTo(16, 3)
        ..lineTo(16, 43)
        ..moveTo(24, 20)
        ..lineTo(24, 23)
        ..moveTo(36, 22)
        ..lineTo(35.5, 25)
        ..moveTo(26, 28)
        ..quadraticBezierTo(27, 31, 29, 28)
        ..quadraticBezierTo(31, 32, 33, 29)
        ..moveTo(42, 27)
        ..lineTo(50, 26)
        ..moveTo(41, 31)
        ..lineTo(48, 34)
        ..moveTo(51, 15)
        ..lineTo(56, 11)
        ..moveTo(52, 20)
        ..lineTo(59, 20),
      stroke,
    );
    for (final y in [15.0, 30.0]) {
      final paw = Rect.fromLTWH(9, y, 10, 9);
      canvas.drawOval(paw, fill);
      canvas.drawOval(paw, stroke);
      canvas.drawLine(Offset(10, y + 4), Offset(12, y + 4), stroke);
    }
  }

  void _sleepingCat(Canvas canvas, Paint stroke, Paint fill) {
    final body = Path()
      ..moveTo(26, 34)
      ..cubicTo(25, 5, 66, 4, 69, 26)
      ..cubicTo(72, 43, 52, 40, 23, 39)
      ..quadraticBezierTo(18, 38, 26, 34);
    canvas.drawPath(body, fill);
    canvas.drawPath(body, stroke);
    canvas.drawPath(
      Path()
        ..moveTo(64, 24)
        ..cubicTo(65, 37, 40, 26, 39, 35)
        ..quadraticBezierTo(39, 39, 45, 39)
        ..moveTo(51, 12)
        ..lineTo(50, 17)
        ..moveTo(57, 14)
        ..lineTo(55, 18)
        ..moveTo(8, 40)
        ..lineTo(71, 40)
        ..moveTo(4, 13)
        ..lineTo(10, 12)
        ..lineTo(5, 18)
        ..lineTo(11, 17)
        ..moveTo(15, 5)
        ..lineTo(23, 4)
        ..lineTo(17, 11)
        ..lineTo(24, 10),
      stroke,
    );
    final head = Path()
      ..moveTo(12, 30)
      ..lineTo(13, 20)
      ..lineTo(21, 24)
      ..quadraticBezierTo(24, 23, 29, 23)
      ..lineTo(35, 16)
      ..lineTo(38, 29)
      ..cubicTo(44, 41, 5, 43, 12, 30);
    canvas.drawPath(head, fill);
    canvas.drawPath(head, stroke);
    canvas.drawPath(
      Path()
        ..moveTo(17, 31)
        ..quadraticBezierTo(19, 33, 21, 30)
        ..moveTo(29, 30)
        ..quadraticBezierTo(31, 32, 33, 29)
        ..moveTo(24, 33)
        ..lineTo(26, 33)
        ..moveTo(14, 34)
        ..lineTo(7, 33),
      stroke,
    );
  }

  void _plane(Canvas canvas, Paint stroke) {
    canvas.drawPath(
      Path()
        ..moveTo(23, 14)
        ..lineTo(72, 4)
        ..lineTo(53, 38)
        ..lineTo(43, 27)
        ..lineTo(34, 33)
        ..lineTo(35, 21)
        ..close()
        ..moveTo(35, 21)
        ..lineTo(72, 4)
        ..lineTo(40, 24)
        ..lineTo(43, 27)
        ..moveTo(34, 33)
        ..lineTo(40, 24)
        ..moveTo(4, 33)
        ..quadraticBezierTo(7, 38, 12, 38)
        ..moveTo(17, 37)
        ..cubicTo(28, 33, 15, 21, 14, 29)
        ..quadraticBezierTo(14, 34, 20, 33)
        ..moveTo(25, 31)
        ..lineTo(30, 27)
        ..moveTo(11, 11)
        ..lineTo(14, 18)
        ..moveTo(9, 16)
        ..lineTo(16, 13),
      stroke,
    );
  }

  void _book(Canvas canvas, Paint stroke, Paint fill) {
    canvas.drawPath(
      Path()
        ..moveTo(8, 13)
        ..lineTo(4, 14)
        ..lineTo(6, 38)
        ..quadraticBezierTo(20, 36, 32, 42)
        ..quadraticBezierTo(46, 36, 58, 38)
        ..lineTo(60, 14)
        ..lineTo(56, 13),
      stroke,
    );
    final pages = Path()
      ..moveTo(32, 14)
      ..quadraticBezierTo(21, 7, 8, 9)
      ..lineTo(10, 33)
      ..quadraticBezierTo(22, 32, 32, 39)
      ..quadraticBezierTo(43, 32, 54, 33)
      ..lineTo(56, 9)
      ..quadraticBezierTo(42, 7, 32, 14)
      ..lineTo(32, 39);
    canvas.drawPath(pages, fill);
    canvas.drawPath(pages, stroke);
    canvas.drawPath(
      Path()
        ..moveTo(44, 10)
        ..lineTo(43, 23)
        ..lineTo(47, 20)
        ..lineTo(50, 22)
        ..lineTo(51, 9)
        ..moveTo(15, 17)
        ..quadraticBezierTo(21, 17, 26, 20)
        ..moveTo(16, 23)
        ..quadraticBezierTo(20, 23, 23, 25)
        ..moveTo(38, 29)
        ..quadraticBezierTo(43, 26, 48, 27)
        ..moveTo(26, 4)
        ..lineTo(28, 7)
        ..moveTo(35, 3)
        ..lineTo(34, 6),
      stroke,
    );
  }

  void _pen(Canvas canvas, Paint stroke, Paint fill) {
    final barrel = Path()
      ..moveTo(38, 18)
      ..lineTo(59, 4)
      ..quadraticBezierTo(65, 1, 68, 7)
      ..quadraticBezierTo(70, 11, 65, 14)
      ..lineTo(45, 28)
      ..close();
    canvas.drawPath(barrel, fill);
    canvas.drawPath(barrel, stroke);
    canvas.drawPath(
      Path()
        ..moveTo(35, 20)
        ..lineTo(42, 30)
        ..moveTo(36, 22)
        ..lineTo(26, 24)
        ..lineTo(21, 37)
        ..lineTo(36, 35)
        ..lineTo(41, 29)
        ..moveTo(21, 37)
        ..lineTo(31, 30)
        ..moveTo(18, 38)
        ..cubicTo(1, 43, 1, 36, 10, 32)
        ..moveTo(54, 26)
        ..lineTo(69, 16)
        ..moveTo(17, 21)
        ..lineTo(12, 17)
        ..moveTo(22, 16)
        ..lineTo(21, 11),
      stroke,
    );
    canvas.drawCircle(const Offset(31, 30), 2, fill);
    canvas.drawCircle(const Offset(10, 26), 2.5, fill);
  }

  @override
  bool shouldRepaint(_InkPainter oldDelegate) =>
      drawing != oldDelegate.drawing ||
      ink != oldDelegate.ink ||
      paper != oldDelegate.paper;
}

/// 新线稿共用 72 × 44 画布，沿用原有的圆头墨线和纸色填充。
class _Sketch {
  _Sketch(this.canvas, this.stroke, this.paper);

  final Canvas canvas;
  final Paint stroke;
  final Paint paper;
  late final ink = Paint()..color = stroke.color;

  void lines(Path path) => canvas.drawPath(path, stroke);
  void solid(Path path) => canvas.drawPath(path, ink);

  void outline(Path path) {
    canvas.drawPath(path, paper);
    lines(path);
  }

  void dot(double x, double y, [double radius = 1.9]) =>
      canvas.drawCircle(Offset(x, y), radius, ink);

  void ring(double x, double y, double radius) =>
      canvas.drawCircle(Offset(x, y), radius, stroke);

  void sparkle(double x, double y, [double radius = 4]) {
    lines(
      Path()
        ..moveTo(x - radius, y + .5)
        ..lineTo(x + radius, y - .5)
        ..moveTo(x - .5, y - radius)
        ..lineTo(x + .5, y + radius),
    );
  }
}
