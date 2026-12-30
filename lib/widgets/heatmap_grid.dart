import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_spacing.dart';
import '../theme/ink_theme.dart';

/// GitHub 风格的阅读活跃度热力图。
///
/// 显示最近 [weeks] 周（默认 53）× 7 天的网格，每格颜色深浅对应当日阅读
/// 页数。颜色用 [ColorScheme.primary] 的不同透明度分 5 级，跟随主题色。
/// 左侧星期标签（一/三/五），顶部月份标签。单击单元格在上方弹出小气泡
/// 显示当日详情（手机无鼠标，tap 模式比悬浮/长按更直观）。
///
/// 全部格子由单个 [CustomPaint] 批量绘制，整个网格共用 1 个手势识别器与
/// 1 个 [OverlayPortal] 气泡，避免为数百个格子分别创建 [Tooltip] 导致
/// 页面滚动卡顿。
///
/// 打开时默认滚动到最右（最近的日期），让用户立刻看到今天而非一年前。
///
/// 纯 Flutter 手写，零新依赖。
class HeatmapGrid extends StatefulWidget {
  /// 按 yyyy-MM-dd 索引的每日阅读量。
  final Map<String, int> dailyCounts;

  /// 阅读量格式化，默认使用漫画页数。
  final String Function(int)? countLabel;

  /// 四级深浅颜色的三个上界，默认对应漫画页数。
  final List<int> thresholds;

  /// 显示的周数。默认 53（约一年）。
  final int weeks;

  /// 终止日期（含）。默认今天。
  final DateTime? end;

  /// 格子圆角。
  final double cellRadius;

  /// 格子大小。
  final double cellSize;

  /// 格子间距。
  final double cellGap;

  /// 空格子的底色。
  final Color? emptyColor;

  const HeatmapGrid({
    super.key,
    required this.dailyCounts,
    this.countLabel,
    this.thresholds = const [50, 150, 300],
    this.weeks = 53,
    this.end,
    this.cellRadius = 2,
    this.cellSize = 12,
    this.cellGap = 3,
    this.emptyColor,
  }) : assert(thresholds.length == 3);

  @override
  State<HeatmapGrid> createState() => _HeatmapGridState();
}

/// 单个热力图格子的绘制与提示数据。
@visibleForTesting
class HeatmapCellData {
  final int week;
  final int row;
  final String dateKey;
  final int count;
  final Color color;
  final bool isFuture;
  final String? message;
  final Rect rect;

  const HeatmapCellData({
    required this.week,
    required this.row,
    required this.dateKey,
    required this.count,
    required this.color,
    required this.isFuture,
    required this.message,
    required this.rect,
  });
}

/// 热力图网格批量绘制器。
@visibleForTesting
class HeatmapGridPainter extends CustomPainter {
  final List<HeatmapCellData> cells;
  final double cellRadius;

  const HeatmapGridPainter({required this.cells, required this.cellRadius});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.fill;
    final radius = Radius.circular(cellRadius);
    for (final cell in cells) {
      paint.color = cell.color;
      canvas.drawRRect(RRect.fromRectAndRadius(cell.rect, radius), paint);
    }
  }

  @override
  bool shouldRepaint(HeatmapGridPainter oldDelegate) {
    if (cellRadius != oldDelegate.cellRadius ||
        cells.length != oldDelegate.cells.length) {
      return true;
    }
    for (var i = 0; i < cells.length; i++) {
      final a = cells[i];
      final b = oldDelegate.cells[i];
      if (a.color != b.color || a.rect != b.rect) {
        return true;
      }
    }
    return false;
  }
}

class _ActiveTooltip {
  final String message;
  final Offset cellCenter;
  final double cellSize;

  const _ActiveTooltip({
    required this.message,
    required this.cellCenter,
    required this.cellSize,
  });
}

class _HeatmapGridState extends State<HeatmapGrid> {
  static const _tooltipShowDuration = Duration(milliseconds: 1500);

  final _scrollController = ScrollController();
  final _overlayController = OverlayPortalController();
  final _activeTooltip = ValueNotifier<_ActiveTooltip?>(null);

  Timer? _hideTimer;
  bool _globalRouteAttached = false;
  int _scrollRetries = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_handleHorizontalScroll);
    // 默认滚动到最右（最近日期），打开即看到今天而非一年前。
    // 水平 SingleChildScrollView 在 sliver 内，attach 可能在首帧后才完成，
    // 因此轮询等待 hasClients 再跳转（最多重试几帧，防无限循环）。
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToEnd());
  }

  void _scrollToEnd() {
    if (!mounted) return;
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      return;
    }
    if (_scrollRetries++ < 10) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToEnd());
    }
  }

  void _handleHorizontalScroll() {
    if (_activeTooltip.value != null) {
      _hideTooltip();
    }
  }

  void _handleGlobalPointerEvent(PointerEvent event) {
    // 仅在下一次按下或滚轮滚动时收起，避免被触发本次气泡的 PointerUpEvent 立即关闭。
    if (event is PointerDownEvent || event is PointerScrollEvent) {
      _hideTooltip();
    }
  }

  void _showTooltip(HeatmapCellData cell, double cellSize) {
    final message = cell.message;
    if (message == null || message.isEmpty) {
      _hideTooltip();
      return;
    }
    _hideTimer?.cancel();
    _activeTooltip.value = _ActiveTooltip(
      message: message,
      cellCenter: cell.rect.center,
      cellSize: cellSize,
    );
    if (!_overlayController.isShowing) {
      _overlayController.show();
    }
    if (!_globalRouteAttached) {
      GestureBinding.instance.pointerRouter.addGlobalRoute(
        _handleGlobalPointerEvent,
      );
      _globalRouteAttached = true;
    }
    _hideTimer = Timer(_tooltipShowDuration, _hideTooltip);
  }

  void _detachTooltipListeners() {
    _hideTimer?.cancel();
    _hideTimer = null;
    if (_globalRouteAttached) {
      GestureBinding.instance.pointerRouter.removeGlobalRoute(
        _handleGlobalPointerEvent,
      );
      _globalRouteAttached = false;
    }
  }

  void _hideTooltip() {
    _detachTooltipListeners();
    if (mounted && _overlayController.isShowing) {
      _overlayController.hide();
    }
    if (_activeTooltip.value != null) {
      _activeTooltip.value = null;
    }
  }

  @override
  void deactivate() {
    _detachTooltipListeners();
    if (_overlayController.isShowing || _activeTooltip.value != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _hideTooltip();
      });
    }
    super.deactivate();
  }

  @override
  void dispose() {
    _detachTooltipListeners();
    _scrollController.removeListener(_handleHorizontalScroll);
    _scrollController.dispose();
    _activeTooltip.dispose();
    super.dispose();
  }

  void _handleTapUp(
    TapUpDetails details,
    List<HeatmapCellData> cells,
    int weeks,
    double cellSize,
    double cellGap,
  ) {
    final pos = details.localPosition;
    if (pos.dx < 0 || pos.dy < 0) {
      _hideTooltip();
      return;
    }
    final stride = cellSize + cellGap;
    final week = (pos.dx / stride).floor();
    final row = (pos.dy / stride).floor();
    if (week < 0 || week >= weeks || row < 0 || row >= 7) {
      _hideTooltip();
      return;
    }
    // 落在格子间隙时不触发。
    if (pos.dx - week * stride > cellSize || pos.dy - row * stride > cellSize) {
      _hideTooltip();
      return;
    }
    final cell = cells[week * 7 + row];
    if (cell.isFuture) {
      _hideTooltip();
      return;
    }
    _showTooltip(cell, cellSize);
  }

  Widget _buildTooltipOverlay(
    BuildContext context,
    OverlayChildLayoutInfo layoutInfo,
  ) {
    if (layoutInfo.childPaintTransform.determinant() == 0.0) {
      return const SizedBox.shrink();
    }
    return ValueListenableBuilder<_ActiveTooltip?>(
      valueListenable: _activeTooltip,
      builder: (context, active, _) {
        if (active == null) return const SizedBox.shrink();
        final target = MatrixUtils.transformPoint(
          layoutInfo.childPaintTransform,
          active.cellCenter,
        );
        final theme = Theme.of(context);
        final tooltipTheme = theme.tooltipTheme;
        final ink = InkTheme.maybeOf(context);
        final isDark = theme.brightness == Brightness.dark;
        final defaultTextStyle = theme.textTheme.bodyMedium!.copyWith(
          color: ink?.onSolid ?? (isDark ? Colors.black : Colors.white),
          fontSize: 12,
        );
        final defaultDecoration = BoxDecoration(
          color:
              ink?.solid ??
              (isDark ? Colors.white : Colors.grey[700]!).withValues(
                alpha: 0.9,
              ),
          borderRadius: const BorderRadius.all(Radius.circular(4)),
        );
        return Positioned.fill(
          bottom: MediaQuery.maybeViewInsetsOf(context)?.bottom ?? 0.0,
          child: CustomSingleChildLayout(
            delegate: _HeatmapTooltipPositionDelegate(
              target: target,
              verticalOffset: active.cellSize / 2 + 8,
            ),
            child: IgnorePointer(
              child: Container(
                padding:
                    tooltipTheme.padding ??
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: tooltipTheme.decoration ?? defaultDecoration,
                child: Text(
                  active.message,
                  style: tooltipTheme.textStyle ?? defaultTextStyle,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final l10n = AppLocalizations.of(context)!;
    assert(widget.thresholds[0] > 0);
    assert(widget.thresholds[0] < widget.thresholds[1]);
    assert(widget.thresholds[1] < widget.thresholds[2]);
    final weeks = widget.weeks;
    final labelSize = MediaQuery.textScalerOf(
      context,
    ).scale(tt.labelSmall?.fontSize ?? 11);
    final cellSize = widget.cellSize.clamp(labelSize, double.infinity);
    final cellGap = widget.cellGap;
    final cellRadius = widget.cellRadius;
    final stride = cellSize + cellGap;

    // 计算网格起止：end 当周的周日为最后一列。
    final today = widget.end ?? DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    final endSunday = _floorToSunday(todayDate);
    final startSunday = endSunday.subtract(Duration(days: 7 * (weeks - 1)));

    // 月份标签：每周检查列首日期是否跨月，跨月则标月号。
    final monthLabels = <_MonthLabel>[];
    for (var w = 0; w < weeks; w++) {
      final colDate = startSunday.add(Duration(days: 7 * w));
      if (colDate.month != (colDate.subtract(const Duration(days: 7)).month)) {
        monthLabels.add(_MonthLabel(weekIndex: w, month: colDate.month));
      }
    }

    // 星期标签行（一/三/五 对应 row 1/3/5，row 0=周日）。
    final weekdayLabels = <String>[
      l10n.statsHeatmapWeekdayMon,
      l10n.statsHeatmapWeekdayWed,
      l10n.statsHeatmapWeekdayFri,
    ];

    final cellEmpty = widget.emptyColor ?? cs.surfaceContainerHighest;
    final cellFuture = cs.surfaceContainerLow;
    final countFormatter = widget.countLabel ?? l10n.statsPagesOnDate;

    // 预计算全部格子，供 CustomPaint 批量绘制与点击坐标反算复用。
    final cells = <HeatmapCellData>[];
    for (var w = 0; w < weeks; w++) {
      for (var r = 0; r < 7; r++) {
        final date = startSunday.add(Duration(days: w * 7 + r));
        final rect = Rect.fromLTWH(w * stride, r * stride, cellSize, cellSize);
        final isFuture = date.isAfter(todayDate);
        if (isFuture) {
          cells.add(
            HeatmapCellData(
              week: w,
              row: r,
              dateKey: _dayKey(date),
              count: 0,
              color: cellFuture,
              isFuture: true,
              message: null,
              rect: rect,
            ),
          );
          continue;
        }
        final key = _dayKey(date);
        final count = widget.dailyCounts[key] ?? 0;
        final color = count == 0 ? cellEmpty : _levelColor(cs.primary, count);
        final message = '$key · ${countFormatter(count)}';
        cells.add(
          HeatmapCellData(
            week: w,
            row: r,
            dateKey: key,
            count: count,
            color: color,
            isFuture: false,
            message: message,
            rect: rect,
          ),
        );
      }
    }

    // 固定格子尺寸，清晰可读；窄屏横向滚动（与 GitHub 移动端一致）。
    final labelWidth = (labelSize + AppSpacing.xs).clamp(20.0, double.infinity);
    final gridWidth = stride * weeks - cellGap;
    final gridHeight = stride * 7 - cellGap;
    return SingleChildScrollView(
      controller: _scrollController,
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        width: gridWidth + labelWidth,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 月份标签行
            SizedBox(
              height: (labelSize * 1.5).clamp(16.0, double.infinity),
              child: Padding(
                padding: EdgeInsets.only(left: labelWidth),
                child: Stack(
                  children: [
                    for (final m in monthLabels)
                      Positioned(
                        left: m.weekIndex * stride,
                        child: Text(
                          '${m.month}',
                          style: tt.labelSmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 星期标签列
                SizedBox(
                  width: labelWidth,
                  height: gridHeight,
                  child: Stack(
                    children: [
                      for (var i = 0; i < weekdayLabels.length; i++)
                        Positioned(
                          top: (i * 2 + 1) * stride - 2,
                          left: 0,
                          child: Text(
                            weekdayLabels[i],
                            style: tt.labelSmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                // 网格：weeks 列 × 7 行（单个 CustomPaint + 单个点击手势 + 单个气泡）
                OverlayPortal.overlayChildLayoutBuilder(
                  controller: _overlayController,
                  overlayChildBuilder: _buildTooltipOverlay,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (details) =>
                        _handleTapUp(details, cells, weeks, cellSize, cellGap),
                    child: RepaintBoundary(
                      child: CustomPaint(
                        size: Size(gridWidth, gridHeight),
                        painter: HeatmapGridPainter(
                          cells: cells,
                          cellRadius: cellRadius,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// 按当天阅读量与当前领域阈值选 4 级透明度（GitHub 风格）。
  Color _levelColor(Color base, int count) {
    double alpha;
    if (count <= 0) {
      // 由调用方处理空格底色，此处不预期为 0
      alpha = 0.0;
    } else if (count <= widget.thresholds[0]) {
      alpha = 0.35;
    } else if (count <= widget.thresholds[1]) {
      alpha = 0.55;
    } else if (count <= widget.thresholds[2]) {
      alpha = 0.75;
    } else {
      alpha = 1.0;
    }
    return base.withValues(alpha: alpha);
  }

  static DateTime _floorToSunday(DateTime t) {
    final d = DateTime(t.year, t.month, t.day);
    return d.subtract(Duration(days: d.weekday % 7));
  }

  static String _dayKey(DateTime t) =>
      '${t.year.toString().padLeft(4, '0')}'
      '-${t.month.toString().padLeft(2, '0')}'
      '-${t.day.toString().padLeft(2, '0')}';
}

class _HeatmapTooltipPositionDelegate extends SingleChildLayoutDelegate {
  final Offset target;
  final double verticalOffset;

  const _HeatmapTooltipPositionDelegate({
    required this.target,
    required this.verticalOffset,
  });

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    return positionDependentBox(
      size: size,
      childSize: childSize,
      target: target,
      verticalOffset: verticalOffset,
      preferBelow: false,
    );
  }

  @override
  bool shouldRelayout(_HeatmapTooltipPositionDelegate oldDelegate) {
    return target != oldDelegate.target ||
        verticalOffset != oldDelegate.verticalOffset;
  }
}

class _MonthLabel {
  final int weekIndex;
  final int month;
  const _MonthLabel({required this.weekIndex, required this.month});
}

/// 热力图图例（少 → 多），与 [HeatmapGrid] 配套使用。
class HeatmapLegend extends StatelessWidget {
  final Color? emptyColor;
  final Color? baseColor;
  const HeatmapLegend({super.key, this.emptyColor, this.baseColor});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final l10n = AppLocalizations.of(context)!;
    final empty = emptyColor ?? cs.surfaceContainerHighest;
    final base = baseColor ?? cs.primary;
    final levels = [
      empty,
      base.withValues(alpha: 0.35),
      base.withValues(alpha: 0.55),
      base.withValues(alpha: 0.75),
      base.withValues(alpha: 1.0),
    ];
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          l10n.statsHeatmapLess,
          style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
        ),
        const SizedBox(width: AppSpacing.xs),
        for (final c in levels)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 1),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: c,
                borderRadius: BorderRadius.circular(2),
              ),
              child: const SizedBox(width: 12, height: 12),
            ),
          ),
        const SizedBox(width: AppSpacing.xs),
        Text(
          l10n.statsHeatmapMore,
          style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
        ),
      ],
    );
  }
}
