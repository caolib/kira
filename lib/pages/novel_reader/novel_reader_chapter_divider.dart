import 'package:flutter/widgets.dart';

/// 在章间留白中央绘制花饰，不依赖正文字体或字号。
class NovelReaderChapterDivider extends StatelessWidget {
  const NovelReaderChapterDivider({
    super.key,
    required this.color,
    this.height = gapHeight,
  });

  /// 滚动视图的默认留白，与分页测量共用。
  static const double gapHeight = 32;

  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: CustomPaint(
          size: const Size(88, 10),
          painter: _ChapterOrnament(color),
        ),
      ),
    ),
  );
}

class _ChapterOrnament extends CustomPainter {
  const _ChapterOrnament(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final paint = Paint()..color = color;
    final diamond = Path()
      ..moveTo(center.dx, center.dy - 5)
      ..lineTo(center.dx + 5, center.dy)
      ..lineTo(center.dx, center.dy + 5)
      ..lineTo(center.dx - 5, center.dy)
      ..close();
    canvas.drawPath(diamond, paint);
    for (final distance in const [13.0, 26.0, 39.0]) {
      final offset = Offset(distance, 0);
      canvas.drawCircle(center - offset, 2.5, paint);
      canvas.drawCircle(center + offset, 2.5, paint);
    }
  }

  @override
  bool shouldRepaint(_ChapterOrnament oldDelegate) =>
      color != oldDelegate.color;
}
