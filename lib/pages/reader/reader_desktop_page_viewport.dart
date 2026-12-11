part of '../reader_page.dart';

extension _ReaderDesktopPageSizing on _ReaderPageState {
  Widget _buildPageZoomSurface({
    required Object identity,
    required bool active,
    required Rect Function(Size) contentBounds,
    required Widget child,
  }) {
    return PinchZoomable(
      active: active,
      onZoomChanged: _handlePageZoomChanged,
      child: AppPlatform.supportsDesktopReaderInput
          ? _DesktopPageViewport(
              key: ValueKey(identity),
              active: active,
              scale:
                  _desktopPageScale / ReaderDesktopImageSize.defaultPageScale,
              focal: _desktopPageScaleFocal,
              contentBounds: contentBounds,
              child: child,
            )
          : child,
    );
  }

  Rect _desktopSinglePageBounds(Size viewport, String source) {
    final naturalSize = _imageNaturalSizes[source];
    if (naturalSize == null || naturalSize.isEmpty) {
      return Offset.zero & viewport;
    }
    return _fitDesktopPageBounds(viewport, naturalSize);
  }

  void _scheduleDesktopPageBoundsRebuild() {
    if (_desktopPageBoundsRebuildPending) return;
    _desktopPageBoundsRebuildPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _desktopPageBoundsRebuildPending = false;
      if (mounted && _isPageMode) _setState(() {});
    });
  }
}

Rect _fitDesktopPageBounds(Size viewport, Size content) =>
    Alignment.center.inscribe(
      applyBoxFit(BoxFit.contain, content, viewport).destination,
      Offset.zero & viewport,
    );

/// 缩小画面而不是 PageView 或章末操作，保留完整翻页热区。
class _DesktopPageViewport extends StatefulWidget {
  const _DesktopPageViewport({
    super.key,
    required this.active,
    required this.scale,
    required this.focal,
    required this.contentBounds,
    required this.child,
  });

  final bool active;
  final double scale;
  final Offset? focal;
  final Rect Function(Size) contentBounds;
  final Widget child;

  @override
  State<_DesktopPageViewport> createState() => _DesktopPageViewportState();
}

class _DesktopPageViewportState extends State<_DesktopPageViewport> {
  _PageZoomGeometry? _geometry;
  Offset _offset = Offset.zero;
  bool _atDefaultOffset = true;

  @override
  void didUpdateWidget(covariant _DesktopPageViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) {
      _geometry = null;
      _atDefaultOffset = true;
    }
  }

  void _updateGeometry(_PageZoomGeometry next) {
    final previous = _geometry;
    _geometry = next;
    if (next.scale == 1) {
      _offset = Offset.zero;
      _atDefaultOffset = true;
    } else if (previous == null || !widget.active) {
      _offset = next.centeredOffset;
    } else if (previous.scale != next.scale) {
      final point = widget.focal ?? next.viewport.center(Offset.zero);
      final focal = Offset(
        point.dx.clamp(0.0, next.viewport.width),
        point.dy.clamp(0.0, next.viewport.height),
      );
      _offset = next.clamp(
        focal - (focal - _offset) * (next.scale / previous.scale),
      );
      _atDefaultOffset = false;
    } else if (previous.viewport != next.viewport ||
        previous.bounds != next.bounds) {
      _offset = _atDefaultOffset ? next.centeredOffset : next.clamp(_offset);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = constraints.biggest;
        _updateGeometry(
          _PageZoomGeometry(
            viewport,
            widget.scale == 1
                ? Offset.zero & viewport
                : widget.contentBounds(viewport),
            widget.scale,
          ),
        );
        return SizedBox.expand(
          child: ClipRect(
            child: Listener(
              behavior: HitTestBehavior.opaque,
              child: Transform(
                transform: Matrix4.identity()
                  ..translateByDouble(_offset.dx, _offset.dy, 0, 1)
                  ..scaleByDouble(widget.scale, widget.scale, 1, 1),
                child: widget.child,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _PageZoomGeometry {
  const _PageZoomGeometry(this.viewport, this.bounds, this.scale);

  final Size viewport;
  final Rect bounds;
  final double scale;

  Offset get centeredOffset => viewport.center(Offset.zero) * (1 - scale);

  // 锚定鼠标位置时仍要让整幅画面留在视口内。
  Offset clamp(Offset offset) => Offset(
    offset.dx.clamp(
      -bounds.left * scale,
      viewport.width - bounds.right * scale,
    ),
    offset.dy.clamp(
      -bounds.top * scale,
      viewport.height - bounds.bottom * scale,
    ),
  );
}
