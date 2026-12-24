import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_icon_sizes.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../utils/adaptive_motion.dart';

/// Unified bottom-sheet chrome: shape, background color, drag handle and
/// continuous adaptive height (70%–90%, stopping wherever the user leaves it)
/// in one place.
///
/// Previously five sheets (comments x3 panels, reader panels x2) each
/// hand-rolled this chrome with drifting radii (20/24) and two handle
/// variants; system `showModalBottomSheet` callers got a third look. Now:
/// - build chrome by hand → use [AppSheet] / [showAppSheet];
/// - existing widgets that draw their own frame for layout reasons → apply
///   [AppSheet.borderRadius] / [AppSheet.backgroundColor] / [AppSheetHandle]
///   so every sheet reads as the same component.
class AppSheet extends StatefulWidget {
  const AppSheet({
    super.key,
    this.title,
    this.showCloseButton = true,
    this.closeButtonKey,
    this.heightFactor,
    this.maxHeightFactor,
    this.initialMaxHeightFactor,
    this.expandedMaxHeightFactor,
    this.showHandle = true,
    this.avoidKeyboard = false,
    this.padding = EdgeInsets.zero,
    required this.child,
  });

  /// Optional centered title pinned at the top of the sheet (stays visible
  /// while content scrolls).
  final String? title;

  /// Whether to render a close (`×`) button at the top-right of the sheet.
  final bool showCloseButton;

  /// Optional key for the built-in close button.
  final Key? closeButtonKey;

  /// Default initial height cap as a fraction of screen height.
  static const double defaultInitialMaxHeightFactor = 0.7;

  /// Default expanded height cap as a fraction of screen height.
  static const double defaultExpandedMaxHeightFactor = 0.9;

  /// When set, the sheet is pinned to the bottom at this fraction of the
  /// screen height and [child] expands to fill it (for full-screen or fixed
  /// height sheets). Disables dynamic height.
  final double? heightFactor;

  /// Single-stage maximum height as a fraction of screen height. Disables
  /// dynamic height when set.
  final double? maxHeightFactor;

  /// Initial maximum height factor for continuous adaptive height.
  final double? initialMaxHeightFactor;

  /// Upper maximum height factor for continuous adaptive height.
  final double? expandedMaxHeightFactor;

  /// Whether to render the drag handle above the content.
  final bool showHandle;

  /// When true, lifts the sheet above the software keyboard while keeping its
  /// top edge anchored to the current height cap.
  final bool avoidKeyboard;

  /// Padding around [child] (below the handle).
  final EdgeInsets padding;

  final Widget child;

  /// Sheet corner radius — matches `bottomSheetTheme` in main.dart so themed
  /// and hand-built sheets look identical.
  static const BorderRadius borderRadius = BorderRadius.vertical(
    top: Radius.circular(20),
  );

  /// Material 3's width limit, also used when setting custom height bounds.
  static const double maxWidth = 640;

  /// Sheet background — M3 modal-sheet role.
  static Color backgroundColor(ColorScheme cs) => cs.surfaceContainerLow;

  @override
  State<AppSheet> createState() => _AppSheetState();
}

class _AppSheetState extends State<AppSheet> {
  final _sheetKey = GlobalKey();
  final _progress = ValueNotifier<double>(0.0);

  /// Active drag state for interactive 1:1 sheet resizing via descendant
  /// scrollables.
  bool _syncedHeightInCurrentDrag = false;
  bool _suppressNextBallistic = false;
  double _ballisticLockPixels = 0;

  /// Wheel scroll tracking (desktop).
  bool _wheelEventActive = false;

  /// Reentrancy guard when adjusting scroll position.
  bool _adjustingPosition = false;

  /// Latest vertical scroll metrics reported by any descendant scrollable.
  ScrollMetrics? _lastVerticalMetrics;

  /// Cached screen/keyboard geometry for scroll callbacks.
  double _screenHeight = 0;
  double _keyboardInset = 0;

  bool get _isDynamic =>
      widget.heightFactor == null &&
      widget.maxHeightFactor == null &&
      widget.initialMaxHeightFactor != null &&
      widget.expandedMaxHeightFactor != null &&
      widget.expandedMaxHeightFactor! > widget.initialMaxHeightFactor!;

  double get _initialCapPx =>
      (_screenHeight * widget.initialMaxHeightFactor! - _keyboardInset)
          .clamp(0.0, _screenHeight)
          .toDouble();

  double get _expandedCapPx =>
      (_screenHeight * widget.expandedMaxHeightFactor! - _keyboardInset)
          .clamp(0.0, _screenHeight)
          .toDouble();

  double get _heightSpanPx =>
      (_expandedCapPx - _initialCapPx).clamp(0.0, _screenHeight).toDouble();

  double get _currentCapPx => _initialCapPx + _heightSpanPx * _progress.value;

  bool get _canExpandFromCurrent {
    if (_progress.value >= 1.0) return false;
    final metrics = _lastVerticalMetrics;
    if (metrics != null) return metrics.maxScrollExtent > 0.5;
    final rendered = _sheetKey.currentContext?.size?.height;
    return rendered != null && rendered >= _currentCapPx - 1.0;
  }

  bool get _canCollapseFromCurrent => _progress.value > 0.0;

  bool get _isAtTop {
    final metrics = _lastVerticalMetrics;
    if (metrics == null) return true;
    return metrics.pixels <= metrics.minScrollExtent + 1.0;
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  /// Aligns [_progress] down to the actual rendered height (e.g. when content
  /// is 80% tall or folded smaller) so collapsing starts with zero dead zone.
  void _syncProgressToRenderedHeight() {
    final span = _heightSpanPx;
    if (span <= 0) return;
    final renderedHeight = _sheetKey.currentContext?.size?.height;
    if (renderedHeight == null) return;
    if (renderedHeight < _currentCapPx - 0.5) {
      _progress.value = ((renderedHeight - _initialCapPx) / span).clamp(
        0.0,
        1.0,
      );
    }
  }

  ScrollPosition? _positionOf(ScrollNotification notification) {
    final ctx = notification.context;
    if (ctx == null) return null;
    if (ctx is StatefulElement && ctx.state is ScrollableState) {
      return (ctx.state as ScrollableState).position;
    }
    return Scrollable.maybeOf(ctx)?.position;
  }

  void _correctPixels(ScrollPosition? position, double target) {
    if (position == null) return;
    final clamped = target.clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if ((position.pixels - clamped).abs() < 0.01) return;
    _adjustingPosition = true;
    try {
      position.correctPixels(clamped);
    } finally {
      _adjustingPosition = false;
    }
  }

  void _stopBallistic(ScrollPosition? position, double lockPixels) {
    if (position == null) return;
    final clamped = lockPixels.clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    _adjustingPosition = true;
    try {
      position.jumpTo(clamped);
    } finally {
      _adjustingPosition = false;
    }
  }

  /// Consumes upward expansion delta into sheet height and returns how many
  /// pixels were absorbed by growing the sheet.
  double _consumeExpandPx(double deltaPx, double maxScrollExtent) {
    final span = _heightSpanPx;
    if (span <= 0 || deltaPx <= 0 || _progress.value >= 1.0) return 0;
    if (maxScrollExtent <= 0.5) return 0;
    final remainingSpan = (1.0 - _progress.value) * span;
    final maxGrowable = remainingSpan < maxScrollExtent
        ? remainingSpan
        : maxScrollExtent;
    final consumed = deltaPx.clamp(0.0, maxGrowable);
    if (consumed <= 0) return 0;
    _progress.value = (_progress.value + consumed / span).clamp(0.0, 1.0);
    return consumed;
  }

  /// Consumes downward collapse delta into sheet height and returns how many
  /// pixels were absorbed by shrinking the sheet.
  double _consumeCollapsePx(double pullPx) {
    final span = _heightSpanPx;
    if (span <= 0 || pullPx <= 0 || _progress.value <= 0.0) return 0;
    final available = _progress.value * span;
    final consumed = pullPx.clamp(0.0, available);
    if (consumed <= 0) return 0;
    _progress.value = (_progress.value - consumed / span).clamp(0.0, 1.0);
    return consumed;
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (!_isDynamic || event is! PointerScrollEvent) return;
    final dy = event.scrollDelta.dy;
    if (dy == 0) return;

    _wheelEventActive = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _wheelEventActive = false;
    });

    // At top of list, scrolling wheel up lowers sheet height 1:1 back toward
    // 70% without snapping.
    if (dy < 0 && _progress.value > 0.0 && _isAtTop) {
      _syncProgressToRenderedHeight();
      _consumeCollapsePx(-dy);
    }
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (!_isDynamic ||
        _adjustingPosition ||
        notification.metrics.axis != Axis.vertical) {
      return false;
    }

    _lastVerticalMetrics = notification.metrics;
    if (_heightSpanPx <= 0) return false;

    if (notification is ScrollStartNotification) {
      if (notification.dragDetails != null) {
        _syncedHeightInCurrentDrag = false;
        _suppressNextBallistic = false;
      } else if (_suppressNextBallistic) {
        _suppressNextBallistic = false;
        _stopBallistic(_positionOf(notification), _ballisticLockPixels);
      }
      return false;
    }

    if (notification is ScrollEndNotification) {
      _syncedHeightInCurrentDrag = false;
      _suppressNextBallistic = false;
      return false;
    }

    if (notification is ScrollUpdateNotification) {
      final delta = notification.scrollDelta ?? 0;
      if (delta == 0) return false;

      // Desktop mouse wheel downward: smoothly grow sheet by exact wheel delta
      // before scrolling inner content, staying at the resulting height.
      if (_wheelEventActive && notification.dragDetails == null) {
        if (delta > 0 && _progress.value < 1.0) {
          final consumed = _consumeExpandPx(
            delta,
            notification.metrics.maxScrollExtent,
          );
          if (consumed > 0) {
            _correctPixels(
              _positionOf(notification),
              notification.metrics.pixels - consumed,
            );
          }
        }
        return false;
      }

      // Suppress ballistic momentum generated while resizing the sheet so
      // inner content stays stationary wherever the user releases.
      if (notification.dragDetails == null) {
        if (_suppressNextBallistic) {
          _suppressNextBallistic = false;
          _stopBallistic(_positionOf(notification), _ballisticLockPixels);
        }
        return false;
      }

      // Touch drag: 1:1 follow-finger resize before scrolling inner content.
      final position = _positionOf(notification);
      if (delta > 0 && _progress.value < 1.0) {
        final consumed = _consumeExpandPx(
          delta,
          notification.metrics.maxScrollExtent,
        );
        if (consumed > 0) {
          final locked = notification.metrics.pixels - consumed;
          _correctPixels(position, locked);
          // Once the sheet hits 90% and remaining delta scrolls the list,
          // allow natural ballistic momentum; otherwise stop ballistic on lift.
          final reachedTopAndOverflowed =
              _progress.value >= 1.0 && delta > consumed;
          if (reachedTopAndOverflowed) {
            _suppressNextBallistic = false;
          } else {
            _suppressNextBallistic = true;
            _ballisticLockPixels = locked;
          }
        }
      } else if (delta < 0 &&
          _progress.value > 0.0 &&
          notification.metrics.pixels < notification.metrics.minScrollExtent) {
        // Bouncing physics pull-down at top: shrink sheet 1:1 instead of
        // pulling the list into negative offset.
        if (!_syncedHeightInCurrentDrag) {
          _syncProgressToRenderedHeight();
          _syncedHeightInCurrentDrag = true;
        }
        final pull =
            (notification.metrics.minScrollExtent - notification.metrics.pixels)
                .clamp(0.0, -delta);
        final consumed = _consumeCollapsePx(pull);
        if (consumed > 0) {
          _correctPixels(position, notification.metrics.minScrollExtent);
          _suppressNextBallistic = true;
          _ballisticLockPixels = notification.metrics.minScrollExtent;
        }
      } else if (delta > 0 && _progress.value >= 1.0) {
        _suppressNextBallistic = false;
      }
      return false;
    }

    if (notification is OverscrollNotification) {
      if (notification.dragDetails == null) return false;

      final overscroll = notification.overscroll;
      if (overscroll < 0 &&
          _progress.value > 0.0 &&
          notification.metrics.pixels <=
              notification.metrics.minScrollExtent + 1.0) {
        // Clamping physics pull-down at top: shrink sheet 1:1.
        if (!_syncedHeightInCurrentDrag) {
          _syncProgressToRenderedHeight();
          _syncedHeightInCurrentDrag = true;
        }
        final consumed = _consumeCollapsePx(-overscroll);
        if (consumed > 0) {
          _suppressNextBallistic = true;
          _ballisticLockPixels = notification.metrics.minScrollExtent;
        }
      }
      return false;
    }

    return false;
  }

  /// Direct vertical drag handler for the drag handle, non-scrollable headers,
  /// and expanded content with no remaining scroll overflow (e.g. an 80% sheet
  /// fully revealed). Leaves the sheet at the exact dragged height with no
  /// snap; downward drags at 70% are rejected so the modal sheet can dismiss.
  void _onDirectDragStart() {
    if (_progress.value > 0.0) {
      _syncProgressToRenderedHeight();
    }
  }

  void _onDirectDragUpdate(double dy) {
    final span = _heightSpanPx;
    if (span <= 0 || dy == 0) return;
    if (dy < 0) {
      // Dragging upward: stop growing once content already fits.
      final rendered = _sheetKey.currentContext?.size?.height;
      if (rendered != null && rendered < _currentCapPx - 0.5) {
        _syncProgressToRenderedHeight();
        return;
      }
      final metrics = _lastVerticalMetrics;
      if (metrics != null && metrics.maxScrollExtent <= 0.5) return;
      _progress.value = (_progress.value - dy / span).clamp(0.0, 1.0);
    } else {
      // Dragging downward: shrink smoothly toward 70%.
      _consumeCollapsePx(dy);
    }
  }

  Widget _buildHeader(BuildContext context) {
    return AppSheetHeader(
      title: widget.title,
      showCloseButton: widget.showCloseButton,
      closeButtonKey: widget.closeButtonKey,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final keyboard = widget.avoidKeyboard
        ? MediaQuery.viewInsetsOf(context).bottom
        : 0.0;
    _screenHeight = screenHeight;
    _keyboardInset = keyboard;
    final fixedHeight = widget.heightFactor != null;
    final hasHeader = widget.title != null || widget.showCloseButton;

    Widget content = Material(
      key: _sheetKey,
      color: AppSheet.backgroundColor(cs),
      borderRadius: AppSheet.borderRadius,
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        bottom: keyboard == 0,
        child: Column(
          mainAxisSize: fixedHeight ? MainAxisSize.max : MainAxisSize.min,
          children: [
            if (widget.showHandle) const AppSheetHandle(),
            if (hasHeader) _buildHeader(context),
            if (fixedHeight)
              Expanded(
                child: Padding(padding: widget.padding, child: widget.child),
              )
            else
              // Hug-content sheet: child provides its own scrolling
              // (e.g. SingleChildScrollView) when it exceeds the height cap.
              Flexible(
                child: Padding(padding: widget.padding, child: widget.child),
              ),
          ],
        ),
      ),
    );

    if (_isDynamic) {
      content = Listener(
        onPointerSignal: _handlePointerSignal,
        child: NotificationListener<OverscrollIndicatorNotification>(
          onNotification: (notification) {
            if (notification.leading && _progress.value > 0.0) {
              notification.disallowIndicator();
            }
            return false;
          },
          child: NotificationListener<ScrollMetricsNotification>(
            onNotification: (notification) {
              if (notification.metrics.axis == Axis.vertical) {
                _lastVerticalMetrics = notification.metrics;
              }
              return false;
            },
            child: NotificationListener<ScrollNotification>(
              onNotification: _handleScrollNotification,
              child: content,
            ),
          ),
        ),
      );
    }

    Widget frame;
    if (widget.heightFactor case final factor?) {
      final height = (screenHeight * factor - keyboard)
          .clamp(0.0, screenHeight)
          .toDouble();
      frame = Align(
        alignment: Alignment.bottomCenter,
        child: SizedBox(width: double.infinity, height: height, child: content),
      );
    } else if (_isDynamic) {
      final initial = widget.initialMaxHeightFactor!;
      final expanded = widget.expandedMaxHeightFactor!;
      frame = RawGestureDetector(
        behavior: HitTestBehavior.translucent,
        gestures: {
          _DirectionalVerticalDragRecognizer:
              GestureRecognizerFactoryWithHandlers<
                _DirectionalVerticalDragRecognizer
              >(() => _DirectionalVerticalDragRecognizer(), (instance) {
                instance.allowUp = () => _canExpandFromCurrent;
                instance.allowDown = () => _canCollapseFromCurrent;
                instance.onStart = _onDirectDragStart;
                instance.onUpdate = _onDirectDragUpdate;
              }),
        },
        child: ValueListenableBuilder<double>(
          valueListenable: _progress,
          builder: (context, progress, child) {
            final currentFactor = lerpDouble(initial, expanded, progress)!;
            final maxHeight = (screenHeight * currentFactor - keyboard)
                .clamp(0.0, screenHeight)
                .toDouble();
            return ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeight),
              child: child,
            );
          },
          child: content,
        ),
      );
    } else if (widget.maxHeightFactor case final factor?) {
      final maxHeight = (screenHeight * factor - keyboard)
          .clamp(0.0, screenHeight)
          .toDouble();
      frame = ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: content,
      );
    } else {
      frame = content;
    }

    if (keyboard > 0) {
      frame = Padding(
        padding: EdgeInsets.only(bottom: keyboard),
        child: frame,
      );
    }

    return frame;
  }
}

/// Vertical drag recognizer that conditionally accepts upward and/or downward
/// drags, rejecting disallowed directions so an enclosing [BottomSheet] can
/// handle pull-to-dismiss seamlessly.
class _DirectionalVerticalDragRecognizer extends OneSequenceGestureRecognizer {
  bool Function() allowUp = () => false;
  bool Function() allowDown = () => false;
  VoidCallback? onStart;
  ValueChanged<double>? onUpdate;

  int? _pointer;
  Offset? _startPosition;
  bool _accepted = false;
  bool _resolved = false;

  @override
  bool isPointerAllowed(PointerDownEvent event) {
    if (!allowUp() && !allowDown()) return false;
    return super.isPointerAllowed(event);
  }

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (_pointer != null) return;
    _pointer = event.pointer;
    _startPosition = event.position;
    _accepted = false;
    _resolved = false;
    startTrackingPointer(event.pointer, event.transform);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event.pointer != _pointer) return;
    if (event is PointerMoveEvent) {
      if (_accepted) {
        onUpdate?.call(event.delta.dy);
        return;
      }
      if (_resolved) return;
      final start = _startPosition;
      if (start == null) return;
      final dx = event.position.dx - start.dx;
      final dy = event.position.dy - start.dy;
      final slop = computeHitSlop(event.kind, gestureSettings);
      if (dx.abs() > slop && dx.abs() > dy.abs()) {
        _resolved = true;
        resolve(GestureDisposition.rejected);
        stopTrackingPointer(event.pointer);
      } else if (dy.abs() > slop) {
        _resolved = true;
        final canAccept = (dy < 0 && allowUp()) || (dy > 0 && allowDown());
        if (canAccept) {
          resolve(GestureDisposition.accepted);
        } else {
          resolve(GestureDisposition.rejected);
          stopTrackingPointer(event.pointer);
        }
      }
    } else if (event is PointerUpEvent) {
      if (!_accepted && !_resolved) {
        resolve(GestureDisposition.rejected);
      }
      stopTrackingPointer(event.pointer);
    } else if (event is PointerCancelEvent) {
      stopTrackingPointer(event.pointer);
    }
  }

  @override
  void acceptGesture(int pointer) {
    if (pointer != _pointer) return;
    _accepted = true;
    onStart?.call();
  }

  @override
  void rejectGesture(int pointer) {
    if (pointer != _pointer) return;
    stopTrackingPointer(pointer);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    _pointer = null;
    _startPosition = null;
    _accepted = false;
    _resolved = false;
  }

  @override
  String get debugDescription => 'directional vertical drag';
}

/// Pinned top header bar for bottom sheets: centered compact title and
/// top-right close (`×`) button, staying visible while sheet content scrolls.
class AppSheetHeader extends StatelessWidget {
  const AppSheetHeader({
    super.key,
    this.title,
    this.showCloseButton = true,
    this.closeButtonKey,
    this.leading,
    this.trailingActions = const [],
  });

  final String? title;
  final bool showCloseButton;
  final Key? closeButtonKey;
  final Widget? leading;
  final List<Widget> trailingActions;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final l10n = AppLocalizations.of(context);
    final trailingCount = trailingActions.length + (showCloseButton ? 1 : 0);
    final sidePadding = trailingCount > 1 ? 96.0 : 52.0;

    return SizedBox(
      width: double.infinity,
      height: 44,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (leading != null)
            PositionedDirectional(start: AppSpacing.xs, child: leading!),
          if (title != null)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: sidePadding),
              child: Text(
                title!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          if (trailingCount > 0)
            PositionedDirectional(
              end: AppSpacing.xs,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ...trailingActions,
                  if (showCloseButton)
                    IconButton(
                      key: closeButtonKey ?? const ValueKey('app-sheet-close'),
                      tooltip: l10n?.closeButton,
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.close, size: AppIconSize.lg),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// M3-spec drag handle (32x4) with its own top spacing, used by every sheet.
class AppSheetHandle extends StatelessWidget {
  const AppSheetHandle({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Center(
        child: Container(
          width: 32,
          height: 4,
          decoration: BoxDecoration(
            color: Theme.of(
              context,
            ).colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
            borderRadius: AppRadius.fullR,
          ),
        ),
      ),
    );
  }
}

/// Show a modal bottom sheet in the unified [AppSheet] chrome.
///
/// Fills the available width up to [maxWidth]. Only full-screen sheets should
/// pass [double.infinity].
///
/// By default (when neither [heightFactor] nor [maxHeightFactor] is given), the
/// sheet adapts to its content up to [initialMaxHeightFactor] (70% of screen
/// height). Dragging or wheel-scrolling smoothly resizes the sheet anywhere
/// between 70% and `min(content, 90%)` without snapping or jumping, keeping
/// inner scroll locked while growing and resuming list scroll once capped.
///
/// Pass [heightFactor] for a fixed height (e.g. `1` for full-screen sheets), or
/// [maxHeightFactor] for a fixed single-stage cap.
Future<T?> showAppSheet<T>(
  BuildContext context, {
  String? title,
  bool showCloseButton = true,
  Key? closeButtonKey,
  double? heightFactor,
  double? maxHeightFactor,
  double? initialMaxHeightFactor,
  double? expandedMaxHeightFactor,
  double maxWidth = AppSheet.maxWidth,
  bool showHandle = true,
  bool avoidKeyboard = false,
  EdgeInsets padding = EdgeInsets.zero,

  /// 屏障颜色；传 [Colors.transparent] 时面板背后的页面保持原有明暗
  /// （如调整遮罩类设置时需要实时看到正文）。
  Color? barrierColor,

  /// 为 true 时整个面板（含底色与把手）淡出，便于拖动遮罩类滑块时
  /// 直接观察背后的实际效果；松手后恢复。淡出不改变布局与命中测试，
  /// 正在进行的拖动可以继续。
  ValueListenable<bool>? fadeOutWhen,
  required Widget child,
}) {
  assert(
    maxHeightFactor == null || (maxHeightFactor > 0 && maxHeightFactor <= 1),
  );
  assert(
    initialMaxHeightFactor == null ||
        (initialMaxHeightFactor > 0 && initialMaxHeightFactor <= 1),
  );
  assert(
    expandedMaxHeightFactor == null ||
        (expandedMaxHeightFactor > 0 && expandedMaxHeightFactor <= 1),
  );

  final useDynamic = heightFactor == null && maxHeightFactor == null;
  final resolvedInitial = useDynamic
      ? (initialMaxHeightFactor ?? AppSheet.defaultInitialMaxHeightFactor)
      : null;
  final resolvedExpanded = useDynamic
      ? (expandedMaxHeightFactor ?? AppSheet.defaultExpandedMaxHeightFactor)
      : null;

  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    sheetAnimationStyle: prefersReducedMotion(context)
        ? AnimationStyle.noAnimation
        : null,
    constraints: BoxConstraints(maxWidth: maxWidth),
    backgroundColor: Colors.transparent,
    barrierColor: barrierColor,
    builder: (_) {
      final sheet = AppSheet(
        title: title,
        showCloseButton: showCloseButton,
        closeButtonKey: closeButtonKey,
        heightFactor: heightFactor,
        maxHeightFactor: maxHeightFactor,
        initialMaxHeightFactor: resolvedInitial,
        expandedMaxHeightFactor: resolvedExpanded,
        showHandle: showHandle,
        avoidKeyboard: avoidKeyboard,
        padding: padding,
        child: child,
      );
      if (fadeOutWhen == null) return sheet;
      return AnimatedBuilder(
        animation: fadeOutWhen,
        builder: (context, child) => AnimatedOpacity(
          key: const ValueKey('app-sheet-fade'),
          opacity: fadeOutWhen.value ? 0 : 1,
          duration: adaptiveDuration(
            context,
            const Duration(milliseconds: 200),
          ),
          child: child,
        ),
        child: sheet,
      );
    },
  );
}
