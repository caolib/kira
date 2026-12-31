part of '../ink_illustration.dart';

extension _Animals on _Sketch {
  void rabbit() {
    lines(
      Path()
        ..moveTo(5, 20)
        ..lineTo(15, 19)
        ..moveTo(9, 26)
        ..lineTo(12, 26)
        ..moveTo(8, 38)
        ..quadraticBezierTo(13, 36, 20, 37)
        ..moveTo(45, 38)
        ..lineTo(55, 37),
    );
    ring(18, 23, 4.2);
    outline(
      Path()
        ..moveTo(21, 27)
        ..cubicTo(19, 19, 26, 15, 35, 17)
        ..cubicTo(31, 14, 18, 14, 20, 8)
        ..cubicTo(22, 4, 34, 8, 41, 13)
        ..cubicTo(34, 4, 40, 1, 45, 6)
        ..quadraticBezierTo(49, 10, 50, 14)
        ..cubicTo(62, 16, 63, 28, 52, 28)
        ..cubicTo(62, 36, 51, 37, 45, 31)
        ..quadraticBezierTo(38, 34, 32, 32)
        ..cubicTo(18, 43, 13, 35, 21, 27)
        ..close(),
    );
    lines(
      Path()
        ..moveTo(26, 29)
        ..quadraticBezierTo(33, 24, 35, 31)
        ..moveTo(54, 24)
        ..quadraticBezierTo(57, 26, 59, 23)
        ..moveTo(27, 10)
        ..lineTo(32, 12),
    );
    dot(50, 20);
    dot(59, 21, 1.5);
    sparkle(63, 10, 3.5);
  }

  void whale() {
    outline(
      Path()
        ..moveTo(8, 25)
        ..cubicTo(9, 13, 27, 10, 40, 21)
        ..quadraticBezierTo(55, 32, 55, 21)
        ..cubicTo(49, 19, 47, 16, 47, 11)
        ..quadraticBezierTo(55, 10, 59, 16)
        ..quadraticBezierTo(63, 10, 69, 11)
        ..cubicTo(68, 17, 65, 20, 61, 21)
        ..cubicTo(59, 34, 48, 38, 29, 37)
        ..quadraticBezierTo(8, 37, 8, 25)
        ..close(),
    );
    lines(
      Path()
        ..moveTo(9, 28)
        ..quadraticBezierTo(17, 32, 22, 28)
        ..moveTo(29, 28)
        ..quadraticBezierTo(40, 25, 36, 32)
        ..quadraticBezierTo(34, 35, 29, 32)
        ..moveTo(22, 12)
        ..quadraticBezierTo(19, 5, 14, 7)
        ..moveTo(26, 11)
        ..quadraticBezierTo(27, 4, 33, 4)
        ..moveTo(4, 35)
        ..quadraticBezierTo(7, 38, 10, 35)
        ..moveTo(49, 39)
        ..quadraticBezierTo(52, 36, 55, 38)
        ..quadraticBezierTo(58, 40, 62, 37),
    );
    dot(19, 23, 2.1);
    dot(11, 10, 1.6);
    dot(37, 7, 1.7);
  }

  void sparrow() {
    lines(
      Path()
        ..moveTo(7, 39)
        ..quadraticBezierTo(32, 36, 62, 33)
        ..moveTo(29, 32)
        ..lineTo(27, 37)
        ..moveTo(37, 32)
        ..lineTo(37, 36)
        ..moveTo(52, 34)
        ..quadraticBezierTo(60, 25, 66, 27)
        ..quadraticBezierTo(65, 34, 52, 34)
        ..moveTo(16, 19)
        ..lineTo(9, 17)
        ..lineTo(16, 14),
    );
    outline(
      Path()
        ..moveTo(15, 17)
        ..cubicTo(16, 4, 30, 3, 36, 14)
        ..quadraticBezierTo(41, 21, 47, 21)
        ..lineTo(59, 16)
        ..lineTo(55, 24)
        ..lineTo(59, 27)
        ..lineTo(46, 26)
        ..cubicTo(37, 40, 12, 36, 15, 17)
        ..close(),
    );
    solid(
      Path()
        ..moveTo(29, 20)
        ..quadraticBezierTo(38, 17, 46, 23)
        ..quadraticBezierTo(35, 33, 29, 20)
        ..close(),
    );
    lines(
      Path()
        ..moveTo(19, 9)
        ..lineTo(18, 5)
        ..moveTo(22, 8)
        ..lineTo(25, 3)
        ..moveTo(8, 12)
        ..lineTo(5, 10)
        ..moveTo(47, 12)
        ..lineTo(48, 4)
        ..lineTo(54, 6),
    );
    dot(22, 15);
    dot(44.5, 12, 2.8);
  }

  void panda() {
    dot(22, 12, 7);
    dot(49, 10, 7);
    outline(
      Path()
        ..moveTo(17, 26)
        ..cubicTo(14, 8, 42, 2, 51, 17)
        ..cubicTo(63, 39, 19, 43, 17, 26)
        ..close(),
    );
    solid(
      Path()
        ..moveTo(22, 23)
        ..quadraticBezierTo(26, 15, 31, 20)
        ..quadraticBezierTo(33, 25, 26, 28)
        ..quadraticBezierTo(21, 29, 22, 23)
        ..close()
        ..moveTo(39, 18)
        ..quadraticBezierTo(44, 14, 48, 21)
        ..quadraticBezierTo(51, 27, 45, 26)
        ..quadraticBezierTo(38, 23, 39, 18)
        ..close(),
    );
    canvas.drawCircle(const Offset(27, 22), 1.45, paper);
    canvas.drawCircle(const Offset(43, 20.5), 1.45, paper);
    lines(
      Path()
        ..moveTo(32, 28)
        ..quadraticBezierTo(35, 32, 39, 27)
        ..moveTo(8, 38)
        ..lineTo(61, 36)
        ..moveTo(56, 39)
        ..lineTo(61, 10),
    );
    solid(
      Path()
        ..moveTo(60, 17)
        ..quadraticBezierTo(49, 14, 54, 5)
        ..quadraticBezierTo(61, 7, 60, 17)
        ..moveTo(60, 22)
        ..quadraticBezierTo(62, 11, 69, 13)
        ..quadraticBezierTo(68, 20, 60, 22),
    );
    dot(35, 25, 1.6);
    dot(22, 35, 5.6);
    dot(48, 34, 5.6);
  }

  void jellyfish() {
    lines(
      Path()
        ..moveTo(20, 23)
        ..cubicTo(12, 27, 27, 29, 17, 36)
        ..moveTo(28, 23)
        ..cubicTo(20, 31, 33, 31, 25, 40)
        ..moveTo(37, 23)
        ..cubicTo(32, 29, 44, 34, 34, 37)
        ..moveTo(46, 21)
        ..cubicTo(39, 27, 55, 34, 46, 39)
        ..moveTo(52, 20)
        ..quadraticBezierTo(48, 26, 56, 31),
    );
    outline(
      Path()
        ..moveTo(15, 22)
        ..cubicTo(12, 2, 48, -4, 55, 17)
        ..quadraticBezierTo(59, 26, 49, 22)
        ..quadraticBezierTo(45, 28, 39, 24)
        ..quadraticBezierTo(34, 30, 28, 25)
        ..quadraticBezierTo(19, 31, 15, 22)
        ..close(),
    );
    lines(
      Path()
        ..moveTo(21, 15)
        ..quadraticBezierTo(23, 11, 28, 10)
        ..moveTo(32, 18)
        ..quadraticBezierTo(35, 22, 38, 17),
    );
    dot(27, 18);
    dot(42, 16);
    ring(62, 8, 3);
    ring(8, 28, 3);
    dot(60, 36, 1.6);
    dot(11, 19, 1.4);
  }

  void fox() {
    outline(
      Path()
        ..moveTo(32, 25)
        ..quadraticBezierTo(51, 12, 59, 28)
        ..cubicTo(70, 46, 27, 41, 26, 32)
        ..close(),
    );
    outline(
      Path()
        ..moveTo(28, 32)
        ..cubicTo(15, 34, 15, 20, 5, 24)
        ..cubicTo(6, 34, 20, 43, 42, 39)
        ..quadraticBezierTo(55, 37, 50, 31)
        ..quadraticBezierTo(47, 27, 42, 29)
        ..close(),
    );
    lines(
      Path()
        ..moveTo(22, 31)
        ..lineTo(17, 33)
        ..lineTo(23, 35)
        ..lineTo(19, 37),
    );
    outline(
      Path()
        ..moveTo(17, 21)
        ..lineTo(17, 5)
        ..lineTo(28, 12)
        ..quadraticBezierTo(33, 10, 39, 12)
        ..lineTo(50, 4)
        ..lineTo(49, 20)
        ..lineTo(53, 24)
        ..quadraticBezierTo(43, 24, 34, 32)
        ..quadraticBezierTo(26, 26, 14, 24)
        ..close(),
    );
    solid(
      Path()
        ..moveTo(20, 10)
        ..lineTo(25, 14)
        ..lineTo(20, 17)
        ..close()
        ..moveTo(47, 9)
        ..lineTo(42, 14)
        ..lineTo(47, 16)
        ..close(),
    );
    lines(
      Path()
        ..moveTo(23, 20)
        ..quadraticBezierTo(26, 23, 29, 20)
        ..moveTo(38, 20)
        ..quadraticBezierTo(41, 23, 44, 19)
        ..moveTo(57, 12)
        ..lineTo(62, 7)
        ..moveTo(60, 17)
        ..lineTo(67, 16),
    );
    dot(34, 26, 2.2);
  }

  void snail() {
    lines(
      Path()
        ..moveTo(46, 23)
        ..lineTo(44, 12)
        ..moveTo(54, 22)
        ..lineTo(59, 10)
        ..moveTo(5, 40)
        ..lineTo(56, 40)
        ..moveTo(61, 40)
        ..lineTo(65, 40),
    );
    dot(44, 11, 2.7);
    dot(59, 9, 2.7);
    outline(
      Path()
        ..moveTo(10, 35)
        ..quadraticBezierTo(23, 30, 38, 29)
        ..cubicTo(45, 26, 39, 19, 51, 18)
        ..cubicTo(64, 16, 65, 32, 52, 32)
        ..quadraticBezierTo(50, 38, 44, 37)
        ..lineTo(12, 37)
        ..quadraticBezierTo(6, 37, 10, 35)
        ..close(),
    );
    outline(
      Path()
        ..moveTo(14, 31)
        ..cubicTo(9, 15, 19, 4, 32, 7)
        ..cubicTo(45, 10, 45, 31, 36, 32)
        ..lineTo(18, 33)
        ..quadraticBezierTo(15, 33, 14, 31)
        ..close(),
    );
    lines(
      Path()
        ..moveTo(33, 32)
        ..cubicTo(19, 34, 16, 14, 27, 13)
        ..cubicTo(39, 12, 37, 27, 29, 26)
        ..quadraticBezierTo(24, 25, 27, 20)
        ..moveTo(54, 27)
        ..quadraticBezierTo(57, 30, 61, 26),
    );
    dot(51, 24, 1.7);
    sparkle(9, 12, 3.6);
  }

  void owl() {
    lines(
      Path()
        ..moveTo(6, 38)
        ..quadraticBezierTo(31, 35, 64, 38)
        ..moveTo(10, 37)
        ..quadraticBezierTo(5, 31, 7, 26)
        ..quadraticBezierTo(14, 27, 15, 36)
        ..moveTo(57, 37)
        ..quadraticBezierTo(61, 28, 68, 29)
        ..quadraticBezierTo(66, 36, 57, 37),
    );
    outline(
      Path()
        ..moveTo(18, 17)
        ..lineTo(16, 5)
        ..lineTo(27, 10)
        ..quadraticBezierTo(34, 8, 42, 10)
        ..lineTo(53, 4)
        ..lineTo(51, 17)
        ..cubicTo(61, 40, 11, 45, 18, 17)
        ..close(),
    );
    ring(27, 19, 6.6);
    ring(42, 18, 6.6);
    dot(28, 19, 2.6);
    dot(41, 18, 2.6);
    solid(
      Path()
        ..moveTo(31, 23)
        ..lineTo(38, 22)
        ..lineTo(35, 28)
        ..close(),
    );
    lines(
      Path()
        ..moveTo(25, 28)
        ..lineTo(27, 30)
        ..lineTo(29, 28)
        ..moveTo(40, 28)
        ..lineTo(42, 30)
        ..lineTo(44, 28)
        ..moveTo(28, 35)
        ..lineTo(28, 39)
        ..moveTo(40, 35)
        ..lineTo(40, 39),
    );
    sparkle(61, 12, 3.5);
  }
}
