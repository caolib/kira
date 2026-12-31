import 'package:flutter/material.dart';

import '../theme/ink_theme.dart';

/// 漫画、小说封面共用的裁剪与外框。硬影留在卡片尺寸内，避免被滚动容器截断。
class ComicCardSurface extends StatelessWidget {
  final Widget child;

  const ComicCardSurface({super.key, required this.child});

  static const _depth = 3.0;
  static const _border = 2.0;

  /// 墨线封面实际画面与外框底边之间的描边和硬影。
  static const inkBottomInset = _border + _depth;

  static TextStyle? titleStyleOf(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    return InkTheme.maybeOf(context) == null
        ? style
        : style?.copyWith(fontWeight: FontWeight.w600);
  }

  /// 热度或更新时间在默认布局中按内容取宽。墨线卡片还要给另一列留空间。
  static Widget fitMeta(BuildContext context, Text text) =>
      InkTheme.maybeOf(context) == null ? text : Flexible(flex: 2, child: text);

  @override
  Widget build(BuildContext context) {
    final ink = InkTheme.maybeOf(context);
    if (ink != null) {
      return Container(
        // 包含实影的整块封面都应响应外层 GestureDetector。
        color: Colors.transparent,
        padding: const EdgeInsets.only(right: _depth, bottom: _depth),
        child: DecoratedBox(
          // 让描边和硬影直接相接。封面宽度落在分数像素时，外沿不能再
          // 叠加一层纸色 Material，否则会从抗锯齿边缘透出灰线。
          decoration: BoxDecoration(
            color: ink.border,
            boxShadow: [
              BoxShadow(
                color: ink.shadow,
                offset: const Offset(_depth, _depth),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(_border),
            child: Material(
              color: ink.paper,
              clipBehavior: Clip.hardEdge,
              child: child,
            ),
          ),
        ),
      );
    }
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: child,
    );
  }
}
