import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../utils/adaptive_motion.dart';

/// 仅用于本次定位；分组、排序和滚动完成后的有效性由详情页判断。
class ComicChapterGridViewport {
  const ComicChapterGridViewport._(this._grid, this.position);

  final RenderSliverGrid _grid;
  final ScrollPosition position;

  static ComicChapterGridViewport? maybeOf(BuildContext gridContext) {
    final grid = gridContext.findRenderObject();
    if (grid is! RenderSliverGrid || !grid.attached) return null;
    final position = Scrollable.maybeOf(
      gridContext,
      axis: Axis.vertical,
    )?.position;
    if (position == null || !position.hasContentDimensions) return null;
    return ComicChapterGridViewport._(grid, position);
  }

  /// 按实际网格布局计算离屏行；已完整可见时返回 null，不打断当前滚动。
  double? offsetToReveal(int index, {required double visibleExtent}) {
    final tile = _grid.gridDelegate
        .getLayout(_grid.constraints)
        .getGeometryForChildIndex(index);
    // getOffsetToReveal 已从起点扣除吸顶栏，页面只需在可用高度中排除遮挡。
    final gridStart = RenderAbstractViewport.of(
      _grid,
    ).getOffsetToReveal(_grid, 0).offset;
    final top = gridStart + tile.scrollOffset;
    final bottom = top + tile.mainAxisExtent;
    final current = position.pixels;
    if (top < current || bottom > current + visibleExtent) {
      final inset = ((visibleExtent - tile.mainAxisExtent) / 2).clamp(
        0.0,
        position.viewportDimension,
      );
      return (top - inset).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
    }
    return null;
  }

  /// 减少动画时同步跳转并返回 null，避免高亮校验多等一次异步调度。
  Future<void>? scrollTo(BuildContext context, double offset) {
    final duration = adaptiveDuration(
      context,
      const Duration(milliseconds: 240),
    );
    if (duration == Duration.zero) {
      position.jumpTo(offset);
      return null;
    }
    return position.animateTo(
      offset,
      duration: duration,
      curve: Curves.easeOutCubic,
    );
  }
}
