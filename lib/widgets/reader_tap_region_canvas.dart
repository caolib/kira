import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';

import '../models/reader_tap_layout.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';

/// 全阅读视口的归一化分区预览；控制栏在宿主中叠加，不改变分区坐标。
class ReaderTapRegionCanvas extends StatefulWidget {
  const ReaderTapRegionCanvas({
    super.key,
    required this.layout,
    required this.selectedPath,
    required this.actionLabel,
    required this.regionLabel,
    required this.onRegionTap,
    required this.onActionTap,
    required this.onResizeStart,
    required this.onResize,
    required this.onResizeEnd,
    required this.onResizeCancel,
    this.enabled = true,
  });

  final ReaderTapNode layout;
  final String? selectedPath;
  final String Function(ReaderTapAction) actionLabel;
  final String Function(int) regionLabel;
  final ValueChanged<String> onRegionTap;
  final ValueChanged<String> onActionTap;
  final VoidCallback onResizeStart;
  final void Function(String path, double ratio) onResize;
  final VoidCallback onResizeEnd;
  final VoidCallback onResizeCancel;
  final bool enabled;

  @override
  State<ReaderTapRegionCanvas> createState() => _ReaderTapRegionCanvasState();
}

class _ReaderTapRegionCanvasState extends State<ReaderTapRegionCanvas> {
  static const _handleHitRadius = 24.0;
  String? _dragPath;
  MouseCursor _cursor = SystemMouseCursors.basic;

  ReaderTapDivider? _dividerAt(Offset point, Size size) {
    // 交点处优先命中更内层的分割线，避免外层吞掉短分割线。
    final dividers = widget.layout.dividers.toList()
      ..sort((a, b) => b.path.length.compareTo(a.path.length));
    for (final divider in dividers) {
      final rect = _pixels(divider.bounds, size);
      final vertical = divider.axis == ReaderTapAxis.vertical;
      final coordinate = vertical
          ? rect.left + rect.width * divider.ratio
          : rect.top + rect.height * divider.ratio;
      final distance = ((vertical ? point.dx : point.dy) - coordinate).abs();
      final along = vertical ? point.dy : point.dx;
      if (distance <= _handleHitRadius &&
          along >= (vertical ? rect.top : rect.left) &&
          along <= (vertical ? rect.bottom : rect.right)) {
        return divider;
      }
    }
    return null;
  }

  void _tap(Offset point, Size size) {
    if (!widget.enabled || size.isEmpty) return;
    // 分割线只负责拖动；单击不替换当前选中区域。
    if (_dividerAt(point, size) != null) return;
    final normalized = Offset(point.dx / size.width, point.dy / size.height);
    for (final region in widget.layout.regions) {
      if (region.bounds.contains(normalized)) {
        widget.onRegionTap(region.path);
        return;
      }
    }
  }

  void _resize(Offset point, Size size) {
    final path = _dragPath;
    if (path == null) return;
    final divider = widget.layout.dividers.firstWhere((d) => d.path == path);
    final rect = _pixels(divider.bounds, size);
    final ratio = divider.axis == ReaderTapAxis.vertical
        ? (point.dx - rect.left) / rect.width
        : (point.dy - rect.top) / rect.height;
    widget.onResize(path, ratio);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final regions = widget.layout.regions;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        return MouseRegion(
          cursor: widget.enabled ? _cursor : SystemMouseCursors.basic,
          onHover: (event) {
            final divider = _dividerAt(event.localPosition, size);
            final next = divider == null
                ? SystemMouseCursors.click
                : divider.axis == ReaderTapAxis.vertical
                ? SystemMouseCursors.resizeColumn
                : SystemMouseCursors.resizeRow;
            if (_cursor != next) setState(() => _cursor = next);
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            dragStartBehavior: DragStartBehavior.down,
            onTapUp: widget.enabled ? (d) => _tap(d.localPosition, size) : null,
            onPanStart: widget.enabled
                ? (d) {
                    _dragPath = _dividerAt(d.localPosition, size)?.path;
                    if (_dragPath == null) return;
                    widget.onResizeStart();
                  }
                : null,
            onPanUpdate: widget.enabled
                ? (d) => _resize(d.localPosition, size)
                : null,
            onPanEnd: (_) {
              if (_dragPath != null) widget.onResizeEnd();
              _dragPath = null;
            },
            onPanCancel: () {
              if (_dragPath != null) widget.onResizeCancel();
              _dragPath = null;
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                CustomPaint(
                  painter: _RegionPainter(
                    layout: widget.layout,
                    selectedPath: widget.selectedPath,
                    colors: cs,
                  ),
                ),
                for (var i = 0; i < regions.length; i++)
                  Positioned.fromRect(
                    rect: _pixels(regions[i].bounds, size),
                    key: ValueKey(regions[i].path),
                    child: Semantics(
                      button: true,
                      label: widget.regionLabel(i + 1),
                      onTap: widget.enabled
                          ? () => widget.onRegionTap(regions[i].path)
                          : null,
                      child: ClipRect(
                        child: Center(
                          child: Material(
                            color: Colors.transparent,
                            borderRadius: AppRadius.smR,
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: widget.enabled
                                  ? () => widget.onActionTap(regions[i].path)
                                  : null,
                              child: ConstrainedBox(
                                // 可见卡片收紧，透明点击范围仍保留 48。
                                constraints: const BoxConstraints(
                                  minHeight: 48,
                                  minWidth: 48,
                                ),
                                child: Center(
                                  widthFactor: 1,
                                  heightFactor: 1,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: cs.surface.withValues(alpha: 0.94),
                                      borderRadius: AppRadius.smR,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: AppSpacing.sm,
                                      vertical: AppSpacing.xs,
                                    ),
                                    child: Text(
                                      widget.actionLabel(regions[i].action),
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelMedium
                                          ?.copyWith(color: cs.onSurface),
                                      textAlign: TextAlign.center,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

Rect _pixels(Rect normalized, Size size) => Rect.fromLTRB(
  normalized.left * size.width,
  normalized.top * size.height,
  normalized.right * size.width,
  normalized.bottom * size.height,
);

class _RegionPainter extends CustomPainter {
  const _RegionPainter({
    required this.layout,
    required this.selectedPath,
    required this.colors,
  });

  final ReaderTapNode layout;
  final String? selectedPath;
  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    // 深色主线配薄亮描边，在深色漫画上也能辨认边界。
    final backdrop = colors.brightness == Brightness.dark
        ? colors.inverseSurface
        : colors.surface;
    for (final region in layout.regions) {
      final rect = _pixels(region.bounds, size);
      final selected = region.path == selectedPath;
      final width = selected ? 3.0 : 1.5;
      canvas.drawRect(
        rect,
        Paint()
          ..color = selected
              ? colors.primaryContainer.withValues(alpha: 0.4)
              : colors.surface.withValues(alpha: 0.24),
      );
      canvas.drawRect(
        rect,
        Paint()
          ..color = backdrop
          ..style = PaintingStyle.stroke
          ..strokeWidth = width + 2,
      );
      canvas.drawRect(
        rect,
        Paint()
          ..color = colors.shadow
          ..style = PaintingStyle.stroke
          ..strokeWidth = width,
      );
    }
    for (final divider in layout.dividers) {
      final rect = _pixels(divider.bounds, size);
      final vertical = divider.axis == ReaderTapAxis.vertical;
      final position = vertical
          ? rect.left + rect.width * divider.ratio
          : rect.top + rect.height * divider.ratio;
      final start = vertical
          ? Offset(position, rect.top)
          : Offset(rect.left, position);
      final end = vertical
          ? Offset(position, rect.bottom)
          : Offset(rect.right, position);
      canvas.drawLine(
        start,
        end,
        Paint()
          ..color = backdrop
          ..strokeWidth = 3.5,
      );
      canvas.drawLine(
        start,
        end,
        Paint()
          ..color = colors.shadow
          ..strokeWidth = 1.5,
      );
      final center = vertical
          ? Offset(position, rect.center.dy)
          : Offset(rect.center.dx, position);
      canvas.drawCircle(center, 9, Paint()..color = backdrop);
      canvas.drawCircle(
        center,
        9,
        Paint()
          ..color = colors.shadow
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      canvas.drawLine(
        center - (vertical ? const Offset(3, 0) : const Offset(0, 3)),
        center + (vertical ? const Offset(3, 0) : const Offset(0, 3)),
        Paint()
          ..color = colors.shadow
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(_RegionPainter oldDelegate) =>
      layout != oldDelegate.layout ||
      selectedPath != oldDelegate.selectedPath ||
      colors != oldDelegate.colors;
}
