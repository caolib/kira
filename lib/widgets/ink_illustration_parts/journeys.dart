part of '../ink_illustration.dart';

extension _Journeys on _Sketch {
  void rocket() {
    lines(
      Path()
        ..moveTo(29, 21)
        ..quadraticBezierTo(16, 17, 10, 27)
        ..lineTo(24, 28)
        ..moveTo(42, 29)
        ..quadraticBezierTo(45, 40, 29, 41)
        ..lineTo(33, 32)
        ..moveTo(21, 31)
        ..lineTo(15, 37)
        ..moveTo(12, 31)
        ..lineTo(5, 35)
        ..moveTo(13, 13)
        ..lineTo(20, 14),
    );
    outline(
      Path()
        ..moveTo(23, 24)
        ..quadraticBezierTo(35, 4, 62, 4)
        ..quadraticBezierTo(57, 24, 33, 34)
        ..close(),
    );
    solid(
      Path()
        ..moveTo(47, 6)
        ..quadraticBezierTo(57, 6, 62, 4)
        ..quadraticBezierTo(60, 11, 55, 16)
        ..close()
        ..moveTo(21, 26)
        ..lineTo(30, 35)
        ..lineTo(25, 37)
        ..lineTo(18, 30)
        ..close(),
    );
    ring(40, 18, 4.7);
    sparkle(29, 7, 3);
    sparkle(59, 31);
  }

  void ringedPlanet() {
    outline(
      Path()
        ..moveTo(19, 23)
        ..cubicTo(15, 1, 48, 0, 52, 18)
        ..cubicTo(60, 39, 26, 49, 19, 23)
        ..close(),
    );
    lines(
      Path()
        ..moveTo(19, 21)
        ..cubicTo(-29, 57, 103, -6, 52, 15)
        ..moveTo(24, 17)
        ..quadraticBezierTo(29, 10, 36, 11)
        ..moveTo(35, 34)
        ..quadraticBezierTo(40, 34, 45, 29),
    );
    sparkle(61, 31, 4.7);
    sparkle(9, 13, 3.5);
    dot(14, 7, 1.6);
    dot(51, 38, 1.4);
  }

  void paperBoat() {
    outline(
      Path()
        ..moveTo(16, 21)
        ..lineTo(36, 4)
        ..lineTo(54, 21)
        ..lineTo(45, 30)
        ..lineTo(23, 30)
        ..close(),
    );
    lines(
      Path()
        ..moveTo(36, 5)
        ..lineTo(33, 25),
    );
    outline(
      Path()
        ..moveTo(6, 17)
        ..lineTo(34, 25)
        ..lineTo(64, 15)
        ..lineTo(50, 34)
        ..lineTo(20, 35)
        ..close(),
    );
    lines(
      Path()
        ..moveTo(34, 25)
        ..lineTo(43, 34)
        ..moveTo(6, 38)
        ..quadraticBezierTo(10, 34, 14, 38)
        ..quadraticBezierTo(18, 41, 22, 38)
        ..moveTo(41, 39)
        ..quadraticBezierTo(46, 36, 51, 39)
        ..quadraticBezierTo(56, 42, 61, 38)
        ..lineTo(66, 37)
        ..moveTo(5, 9)
        ..lineTo(12, 11)
        ..moveTo(16, 6)
        ..lineTo(19, 10),
    );
    sparkle(55, 8, 3.5);
  }

  void tent() {
    outline(
      Path()
        ..moveTo(11, 37)
        ..lineTo(31, 9)
        ..lineTo(47, 13)
        ..lineTo(63, 36)
        ..lineTo(44, 38)
        ..close(),
    );
    solid(
      Path()
        ..moveTo(19, 37)
        ..lineTo(30, 19)
        ..lineTo(36, 37)
        ..close(),
    );
    lines(
      Path()
        ..moveTo(31, 9)
        ..lineTo(45, 37)
        ..moveTo(26, 4)
        ..lineTo(31, 9)
        ..lineTo(35, 4)
        ..moveTo(5, 38)
        ..lineTo(19, 38)
        ..moveTo(56, 37)
        ..lineTo(68, 37)
        ..moveTo(47, 21)
        ..lineTo(54, 32)
        ..moveTo(9, 32)
        ..lineTo(5, 28)
        ..moveTo(62, 30)
        ..lineTo(65, 25),
    );
    sparkle(56, 9, 4.4);
    sparkle(12, 15, 3.7);
    dot(19, 6, 1.6);
  }

  void rainCloud() {
    outline(
      Path()
        ..moveTo(20, 27)
        ..cubicTo(4, 30, 6, 12, 19, 14)
        ..cubicTo(21, 1, 43, 0, 46, 12)
        ..cubicTo(60, 7, 67, 27, 51, 26)
        ..close(),
    );
    lines(
      Path()
        ..moveTo(23, 17)
        ..quadraticBezierTo(25, 21, 28, 17)
        ..moveTo(39, 17)
        ..quadraticBezierTo(42, 20, 44, 16)
        ..moveTo(32, 21)
        ..lineTo(35, 21)
        ..moveTo(18, 33)
        ..lineTo(15, 38)
        ..moveTo(29, 32)
        ..lineTo(25, 40)
        ..moveTo(51, 31)
        ..lineTo(48, 38)
        ..moveTo(62, 29)
        ..lineTo(60, 33),
    );
    solid(
      Path()
        ..moveTo(38, 29)
        ..lineTo(46, 29)
        ..lineTo(40, 34)
        ..lineTo(44, 34)
        ..lineTo(34, 42)
        ..lineTo(37, 36)
        ..lineTo(33, 36)
        ..close(),
    );
    sparkle(61, 7, 3.3);
  }

  void sprout() {
    outline(
      Path()
        ..moveTo(34, 29)
        ..quadraticBezierTo(9, 32, 7, 12)
        ..quadraticBezierTo(29, 9, 34, 29)
        ..close()
        ..moveTo(36, 22)
        ..quadraticBezierTo(39, 1, 64, 5)
        ..quadraticBezierTo(61, 24, 36, 22)
        ..close(),
    );
    lines(
      Path()
        ..moveTo(19, 19)
        ..quadraticBezierTo(38, 26, 35, 38)
        ..moveTo(35, 30)
        ..quadraticBezierTo(37, 18, 53, 12)
        ..moveTo(13, 39)
        ..quadraticBezierTo(33, 34, 56, 38)
        ..moveTo(25, 32)
        ..lineTo(28, 35)
        ..moveTo(43, 34)
        ..lineTo(49, 29),
    );
    sparkle(29, 8, 3.8);
    dot(59, 29, 2.2);
    dot(9, 32, 1.6);
  }

  void mountains() {
    ring(46, 13, 8);
    outline(
      Path()
        ..moveTo(27, 36)
        ..lineTo(49, 15)
        ..quadraticBezierTo(51, 13, 53, 17)
        ..lineTo(68, 36)
        ..close(),
    );
    outline(
      Path()
        ..moveTo(5, 36)
        ..lineTo(26, 8)
        ..quadraticBezierTo(28, 5, 30, 9)
        ..lineTo(46, 36)
        ..close(),
    );
    lines(
      Path()
        ..moveTo(18, 19)
        ..lineTo(24, 22)
        ..lineTo(28, 18)
        ..lineTo(32, 23)
        ..lineTo(36, 20)
        ..moveTo(44, 20)
        ..lineTo(50, 25)
        ..lineTo(55, 21)
        ..moveTo(10, 30)
        ..lineTo(10, 39)
        ..moveTo(6, 32)
        ..lineTo(10, 25)
        ..lineTo(14, 32)
        ..moveTo(55, 31)
        ..lineTo(58, 36)
        ..moveTo(58, 9)
        ..lineTo(64, 8)
        ..moveTo(6, 12)
        ..quadraticBezierTo(10, 11, 13, 15)
        ..quadraticBezierTo(14, 11, 18, 10),
    );
    solid(
      Path()
        ..moveTo(28, 8)
        ..lineTo(33, 17)
        ..lineTo(28, 14)
        ..lineTo(24, 17)
        ..close(),
    );
  }

  void hotAirBalloon() {
    outline(
      Path()
        ..moveTo(29, 31)
        ..cubicTo(-5, -1, 73, -9, 44, 30)
        ..close(),
    );
    lines(
      Path()
        ..moveTo(33, 30)
        ..quadraticBezierTo(20, 12, 35, 5)
        ..moveTo(40, 30)
        ..quadraticBezierTo(52, 12, 36, 5)
        ..moveTo(29, 30)
        ..lineTo(33, 36)
        ..moveTo(44, 30)
        ..lineTo(42, 36)
        ..moveTo(9, 28)
        ..quadraticBezierTo(1, 28, 7, 24)
        ..quadraticBezierTo(9, 18, 15, 21)
        ..quadraticBezierTo(20, 20, 20, 26)
        ..lineTo(9, 28)
        ..moveTo(54, 17)
        ..lineTo(67, 16)
        ..quadraticBezierTo(68, 12, 63, 12)
        ..quadraticBezierTo(59, 5, 55, 12),
    );
    solid(
      Path()
        ..moveTo(31, 35)
        ..lineTo(44, 34)
        ..lineTo(43, 41)
        ..lineTo(33, 41)
        ..close()
        ..moveTo(19, 17)
        ..quadraticBezierTo(36, 21, 51, 15)
        ..lineTo(50, 20)
        ..quadraticBezierTo(36, 25, 21, 22)
        ..close(),
    );
    sparkle(11, 10, 3.7);
    sparkle(58, 30, 4.1);
  }
}
