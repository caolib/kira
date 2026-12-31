part of '../ink_illustration.dart';

extension _Desk on _Sketch {
  void teacup() {
    lines(
      Path()
        ..moveTo(49, 18)
        ..cubicTo(67, 10, 66, 29, 51, 29)
        ..moveTo(24, 12)
        ..cubicTo(30, 9, 20, 7, 26, 3)
        ..moveTo(35, 11)
        ..cubicTo(42, 7, 31, 7, 38, 3)
        ..moveTo(8, 34)
        ..quadraticBezierTo(34, 37, 61, 34)
        ..quadraticBezierTo(58, 40, 36, 40)
        ..quadraticBezierTo(14, 40, 8, 34)
        ..close(),
    );
    outline(
      Path()
        ..moveTo(14, 16)
        ..quadraticBezierTo(33, 18, 52, 15)
        ..quadraticBezierTo(52, 30, 43, 35)
        ..lineTo(25, 35)
        ..quadraticBezierTo(15, 31, 14, 16)
        ..close(),
    );
    solid(
      Path()
        ..moveTo(33, 24)
        ..cubicTo(28, 17, 20, 25, 33, 31)
        ..cubicTo(46, 23, 37, 17, 33, 24)
        ..close(),
    );
    sparkle(59, 7, 3.3);
  }

  void bookStack() {
    outline(
      Path()
        ..moveTo(14, 28)
        ..lineTo(57, 27)
        ..quadraticBezierTo(62, 33, 58, 39)
        ..lineTo(13, 40)
        ..quadraticBezierTo(8, 35, 14, 28)
        ..close(),
    );
    outline(
      Path()
        ..moveTo(20, 17)
        ..lineTo(62, 18)
        ..quadraticBezierTo(57, 23, 61, 28)
        ..lineTo(20, 27)
        ..cubicTo(13, 27, 13, 17, 20, 17)
        ..close(),
    );
    outline(
      Path()
        ..moveTo(14, 10)
        ..lineTo(52, 4)
        ..quadraticBezierTo(60, 7, 54, 15)
        ..lineTo(16, 20)
        ..quadraticBezierTo(9, 16, 14, 10)
        ..close(),
    );
    lines(
      Path()
        ..moveTo(16, 15)
        ..lineTo(39, 11)
        ..moveTo(30, 22)
        ..lineTo(54, 23)
        ..moveTo(19, 34)
        ..lineTo(36, 33)
        ..moveTo(48, 33)
        ..lineTo(56, 33)
        ..moveTo(49, 5)
        ..quadraticBezierTo(45, 10, 50, 15)
        ..moveTo(16, 29)
        ..quadraticBezierTo(14, 35, 18, 40),
    );
    solid(
      Path()
        ..moveTo(23, 21)
        ..lineTo(31, 21)
        ..lineTo(30, 35)
        ..lineTo(26, 31)
        ..lineTo(22, 35)
        ..close(),
    );
    sparkle(63, 8, 3.4);
    dot(6, 23, 1.6);
  }

  void letter() {
    lines(
      Path()
        ..moveTo(5, 19)
        ..lineTo(13, 18)
        ..moveTo(8, 26)
        ..lineTo(14, 25)
        ..moveTo(4, 33)
        ..lineTo(11, 32)
        ..moveTo(52, 10)
        ..lineTo(59, 5)
        ..moveTo(58, 15)
        ..lineTo(66, 13),
    );
    outline(
      Path()
        ..moveTo(16, 15)
        ..lineTo(55, 10)
        ..lineTo(60, 34)
        ..lineTo(20, 40)
        ..close(),
    );
    lines(
      Path()
        ..moveTo(17, 16)
        ..lineTo(36, 27)
        ..quadraticBezierTo(38, 28, 40, 26)
        ..lineTo(55, 11)
        ..moveTo(21, 38)
        ..lineTo(32, 25)
        ..moveTo(45, 23)
        ..lineTo(59, 33),
    );
    solid(
      Path()
        ..moveTo(38, 24)
        ..cubicTo(31, 16, 24, 26, 39, 33)
        ..cubicTo(51, 22, 43, 16, 38, 24)
        ..close(),
    );
    sparkle(23, 7, 3.5);
  }

  void deskLamp() {
    lines(
      Path()
        ..moveTo(44, 37)
        ..lineTo(55, 24)
        ..lineTo(42, 12)
        ..moveTo(47, 38)
        ..lineTo(61, 24)
        ..lineTo(43, 8)
        ..moveTo(8, 38)
        ..lineTo(64, 39)
        ..moveTo(24, 25)
        ..lineTo(21, 31)
        ..moveTo(13, 21)
        ..lineTo(8, 23)
        ..moveTo(32, 24)
        ..lineTo(33, 28),
    );
    outline(
      Path()
        ..moveTo(13, 20)
        ..quadraticBezierTo(18, 1, 32, 9)
        ..lineTo(36, 4)
        ..lineTo(44, 9)
        ..lineTo(40, 15)
        ..quadraticBezierTo(44, 22, 37, 29)
        ..close(),
    );
    solid(
      Path()
        ..moveTo(18, 22)
        ..quadraticBezierTo(18, 32, 28, 26)
        ..close()
        ..moveTo(33, 38)
        ..quadraticBezierTo(34, 31, 45, 31)
        ..quadraticBezierTo(56, 32, 56, 38)
        ..close(),
    );
    ring(58, 24, 3.6);
    sparkle(61, 9, 3.3);
  }

  void camera() {
    outline(
      Path()
        ..moveTo(12, 18)
        ..quadraticBezierTo(11, 14, 16, 14)
        ..lineTo(25, 13)
        ..lineTo(28, 7)
        ..lineTo(43, 6)
        ..lineTo(47, 12)
        ..lineTo(55, 11)
        ..quadraticBezierTo(59, 11, 59, 15)
        ..lineTo(60, 33)
        ..quadraticBezierTo(60, 37, 56, 37)
        ..lineTo(18, 39)
        ..quadraticBezierTo(14, 39, 14, 36)
        ..close(),
    );
    lines(
      Path()
        ..moveTo(16, 10)
        ..lineTo(21, 10)
        ..moveTo(14, 21)
        ..lineTo(24, 20)
        ..moveTo(47, 19)
        ..lineTo(59, 18)
        ..moveTo(29, 11)
        ..lineTo(37, 10)
        ..moveTo(30, 36)
        ..lineTo(17, 36),
    );
    ring(36, 25, 10);
    solid(
      Path()
        ..moveTo(31, 26)
        ..quadraticBezierTo(32, 31, 37, 30)
        ..quadraticBezierTo(44, 29, 41, 22)
        ..quadraticBezierTo(37, 26, 35, 20)
        ..quadraticBezierTo(31, 21, 31, 26)
        ..close(),
    );
    dot(52, 15, 1.7);
    sparkle(63, 7);
    lines(
      Path()
        ..moveTo(9, 9)
        ..lineTo(5, 6)
        ..moveTo(7, 16)
        ..lineTo(3, 15),
    );
  }

  void headphones() {
    lines(
      Path()
        ..moveTo(16, 26)
        ..cubicTo(11, 0, 54, -6, 55, 21)
        ..moveTo(21, 24)
        ..cubicTo(18, 6, 47, 1, 50, 20)
        ..moveTo(52, 33)
        ..cubicTo(54, 43, 38, 35, 36, 41)
        ..moveTo(6, 20)
        ..lineTo(6, 11)
        ..lineTo(12, 10)
        ..lineTo(12, 16)
        ..moveTo(61, 15)
        ..lineTo(60, 6)
        ..lineTo(66, 8),
    );
    outline(
      Path()
        ..moveTo(13, 28)
        ..quadraticBezierTo(12, 23, 21, 22)
        ..lineTo(25, 37)
        ..quadraticBezierTo(18, 39, 16, 35)
        ..close()
        ..moveTo(51, 19)
        ..quadraticBezierTo(58, 18, 60, 23)
        ..lineTo(61, 28)
        ..quadraticBezierTo(61, 32, 54, 34)
        ..close(),
    );
    solid(
      Path()
        ..moveTo(20, 23)
        ..quadraticBezierTo(21, 19, 26, 20)
        ..lineTo(30, 35)
        ..quadraticBezierTo(29, 39, 24, 38)
        ..close()
        ..moveTo(45, 21)
        ..quadraticBezierTo(46, 17, 51, 18)
        ..lineTo(55, 35)
        ..quadraticBezierTo(49, 39, 48, 35)
        ..close(),
    );
    dot(5, 20, 2.5);
    dot(11, 17, 2.5);
    dot(60, 15, 2.5);
  }

  void inkBottle() {
    outline(
      Path()
        ..moveTo(21, 21)
        ..lineTo(21, 15)
        ..lineTo(34, 15)
        ..lineTo(34, 21)
        ..quadraticBezierTo(44, 23, 44, 28)
        ..lineTo(44, 37)
        ..quadraticBezierTo(44, 40, 40, 40)
        ..lineTo(15, 40)
        ..quadraticBezierTo(11, 40, 11, 36)
        ..lineTo(11, 28)
        ..quadraticBezierTo(11, 23, 21, 21)
        ..close(),
    );
    solid(
      Path()
        ..moveTo(17, 13)
        ..lineTo(37, 12)
        ..lineTo(38, 17)
        ..lineTo(17, 18)
        ..close()
        ..moveTo(15, 28)
        ..quadraticBezierTo(20, 25, 26, 28)
        ..quadraticBezierTo(30, 30, 40, 26)
        ..lineTo(40, 36)
        ..lineTo(15, 36)
        ..close(),
    );
    outline(
      Path()
        ..moveTo(38, 27)
        ..quadraticBezierTo(35, 6, 62, 3)
        ..lineTo(57, 13)
        ..lineTo(51, 15)
        ..lineTo(55, 16)
        ..quadraticBezierTo(51, 25, 38, 27)
        ..close(),
    );
    lines(
      Path()
        ..moveTo(31, 32)
        ..quadraticBezierTo(40, 21, 53, 10)
        ..moveTo(53, 38)
        ..quadraticBezierTo(62, 41, 66, 37),
    );
    dot(57, 32, 3);
    dot(64, 27, 1.65);
    sparkle(10, 13, 3.7);
  }

  void alarmClock() {
    lines(
      Path()
        ..moveTo(25, 35)
        ..lineTo(20, 40)
        ..moveTo(47, 34)
        ..lineTo(51, 40)
        ..moveTo(10, 16)
        ..lineTo(4, 18)
        ..moveTo(12, 22)
        ..lineTo(7, 26)
        ..moveTo(61, 17)
        ..lineTo(67, 19)
        ..moveTo(60, 22)
        ..lineTo(64, 26)
        ..moveTo(32, 5)
        ..lineTo(39, 4)
        ..moveTo(35, 5)
        ..lineTo(35, 9),
    );
    solid(
      Path()
        ..moveTo(13, 12)
        ..quadraticBezierTo(15, 0, 28, 5)
        ..close()
        ..moveTo(43, 4)
        ..quadraticBezierTo(57, 0, 59, 12)
        ..close(),
    );
    ring(36, 23, 15.4);
    lines(
      Path()
        ..moveTo(36, 13)
        ..lineTo(36, 15)
        ..moveTo(26, 23)
        ..lineTo(28, 23)
        ..moveTo(44, 22)
        ..lineTo(46, 22)
        ..moveTo(36, 31)
        ..lineTo(36, 33)
        ..moveTo(31, 18)
        ..lineTo(36, 23)
        ..lineTo(42, 16),
    );
    dot(36, 23, 2.3);
  }
}
