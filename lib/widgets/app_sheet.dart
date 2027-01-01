import 'dart:math' show min;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_glyph.dart';
import '../theme/app_icon_sizes.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/ink_theme.dart';
import '../utils/adaptive_motion.dart';
import 'ink_heading.dart';

/// Unified bottom-sheet chrome: shape, background color, drag handle and
/// two-stage adaptive height (70% / 90%) in one place.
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
    this.illustrationSlot,
    this.showCloseButton = true,
    this.closeButtonKey,
    this.closeIcon = AppGlyph.close,
    this.heightFactor,
    this.maxHeightFactor,
    this.initialMaxHeightFactor,
    this.expandedMaxHeightFactor,
    this.showHandle = true,
    this.avoidKeyboard = false,
    this.padding = EdgeInsets.zero,
    required this.child,
  });

  /// Optional title pinned at the top of the sheet (stays visible
  /// while content scrolls).
  final String? title;

  /// Stable location for an illustration in an ink heading, when space permits.
  final String? illustrationSlot;

  /// Whether to render a close (`×`) button at the top-right of the sheet.
  final bool showCloseButton;

  /// Optional key for the built-in close button.
  final Key? closeButtonKey;
  final IconData closeIcon;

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

  /// Initial maximum height factor for two-stage adaptive height.
  final double? initialMaxHeightFactor;

  /// Expanded maximum height factor for two-stage adaptive height.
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

enum _SheetTransitionMode { none, revealExpand, resizeCollapse }

class _AppSheetState extends State<AppSheet>
    with SingleTickerProviderStateMixin {
  static const _handleHeight = 16.0;
  static const _directDragThreshold = 24.0;
  static const _transitionDuration = Duration(milliseconds: 220);

  final _sheetKey = GlobalKey();
  late final AnimationController _controller;
  late final CurvedAnimation _curved;

  bool _expanded = false;
  _SheetTransitionMode _transitionMode = _SheetTransitionMode.none;

  /// Pixel height uncovered by the top chrome during a reveal-expand animation.
  double _revealDeltaPx = 0;

  double _directDragDelta = 0;
  bool _adjustingPosition = false;

  /// Latest vertical scroll metrics reported by any descendant scrollable.
  ScrollMetrics? _lastVerticalMetrics;

  /// Estimated velocity (px/s) of an ongoing ballistic scroll so reveal-expand
  /// can compensate scrollOffset without breaking fling momentum.
  Duration? _lastBallisticTimestamp;
  double _lastBallisticVelocity = 0;

  /// Cached screen/keyboard geometry.
  double _screenHeight = 0;
  double _keyboardInset = 0;

  @override
  void initState() {
    super.initState();
    _controller =
        AnimationController(vsync: this, duration: _transitionDuration)
          ..addStatusListener((status) {
            if (status == AnimationStatus.completed ||
                status == AnimationStatus.dismissed) {
              if (_transitionMode != _SheetTransitionMode.none) {
                setState(() {
                  _transitionMode = _SheetTransitionMode.none;
                  _revealDeltaPx = 0;
                });
              }
            }
          });
    _curved = CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
  }

  @override
  void dispose() {
    _curved.dispose();
    _controller.dispose();
    super.dispose();
  }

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

  bool get _canExpand {
    if (_expanded) return false;
    final metrics = _lastVerticalMetrics;
    if (metrics != null) return metrics.maxScrollExtent > 0.5;
    final rendered = _sheetKey.currentContext?.size?.height;
    return rendered != null && rendered >= _initialCapPx - 1.0;
  }

  bool get _canCollapse => _expanded;

  ScrollPosition? _positionOf(ScrollNotification notification) {
    final ctx = notification.context;
    if (ctx == null) return null;
    if (ctx is StatefulElement && ctx.state is ScrollableState) {
      return (ctx.state as ScrollableState).position;
    }
    return Scrollable.maybeOf(ctx)?.position;
  }

  /// Expands from 70% to 90% by switching layout height immediately and
  /// compensating [position]'s scroll offset by the exact height delta, while
  /// animating the top chrome & clip edge upward (curtain reveal). Inner
  /// content stays completely stationary on screen.
  void _expandWithReveal({
    ScrollPosition? position,
    required double deltaPx,
    required bool isBallistic,
  }) {
    if (_expanded) return;

    double compensated = 0;
    if (position != null && position.hasPixels && deltaPx > 0) {
      final current = position.pixels;
      final target = (current - deltaPx).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      compensated = (current - target).clamp(0.0, deltaPx);
      if (compensated > 0.01) {
        _adjustingPosition = true;
        try {
          if (isBallistic && position is ScrollPositionWithSingleContext) {
            final v = _lastBallisticVelocity;
            position.jumpTo(target);
            if (v > kMinFlingVelocity) {
              position.goBallistic(v);
            }
          } else {
            position.correctPixels(target);
          }
        } finally {
          _adjustingPosition = false;
        }
      }
    }

    final reducedMotion = prefersReducedMotion(context);
    setState(() {
      _expanded = true;
      if (reducedMotion || compensated <= 0.5) {
        _transitionMode = _SheetTransitionMode.none;
        _revealDeltaPx = 0;
      } else {
        _transitionMode = _SheetTransitionMode.revealExpand;
        _revealDeltaPx = compensated;
      }
    });

    if (reducedMotion || compensated <= 0.5) {
      _controller.value = 1.0;
    } else {
      _controller.forward(from: 0.0);
    }
  }

  /// Expands without a scroll position (e.g. dragging the top handle).
  void _expandDirect() {
    if (_expanded) return;
    final reducedMotion = prefersReducedMotion(context);
    setState(() {
      _expanded = true;
      _transitionMode = reducedMotion
          ? _SheetTransitionMode.none
          : _SheetTransitionMode.resizeCollapse;
      _revealDeltaPx = 0;
    });
    if (reducedMotion) {
      _controller.value = 1.0;
    } else {
      _controller.forward(from: 0.0);
    }
  }

  void _collapse() {
    if (!_expanded) return;
    final reducedMotion = prefersReducedMotion(context);
    setState(() {
      _expanded = false;
      _transitionMode = reducedMotion
          ? _SheetTransitionMode.none
          : _SheetTransitionMode.resizeCollapse;
      _revealDeltaPx = 0;
    });
    if (reducedMotion) {
      _controller.value = 0.0;
    } else {
      _controller.reverse(from: 1.0);
    }
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (!_isDynamic ||
        _adjustingPosition ||
        notification.metrics.axis != Axis.vertical) {
      return false;
    }

    _lastVerticalMetrics = notification.metrics;

    if (notification is ScrollStartNotification ||
        notification is ScrollEndNotification) {
      _lastBallisticTimestamp = null;
      _lastBallisticVelocity = 0;
      return false;
    }

    if (_expanded || _controller.isAnimating) return false;

    if (notification is ScrollUpdateNotification) {
      final delta = notification.scrollDelta ?? 0;
      if (delta <= 0) return false;

      final isBallistic = notification.dragDetails == null;
      if (isBallistic) {
        final now = SchedulerBinding.instance.currentSystemFrameTimeStamp;
        final prev = _lastBallisticTimestamp;
        if (prev != null && now > prev) {
          final dtSeconds = (now - prev).inMicroseconds / 1000000.0;
          if (dtSeconds > 0) {
            _lastBallisticVelocity = delta / dtSeconds;
          }
        } else {
          // First ballistic frame after ScrollStartNotification: estimate
          // instantaneous velocity assuming a 60 Hz frame step so momentum
          // handoff works even when crossing the threshold on frame 1.
          _lastBallisticVelocity = delta * 60.0;
        }
        _lastBallisticTimestamp = now;
      }

      final span = _heightSpanPx;
      if (span > 0 && notification.metrics.maxScrollExtent > 0.5) {
        final target = min(span, notification.metrics.maxScrollExtent);
        final threshold = (target - 1.0).clamp(0.5, span);
        if (notification.metrics.pixels >= threshold) {
          _expandWithReveal(
            position: _positionOf(notification),
            deltaPx: target,
            isBallistic: isBallistic,
          );
        }
      }
      return false;
    }

    return false;
  }

  void _onDirectDragStart() {
    _directDragDelta = 0;
  }

  void _onDirectDragUpdate(double dy) {
    _directDragDelta += dy;
    if (!_expanded && _directDragDelta <= -_directDragThreshold && _canExpand) {
      _expandDirect();
      _directDragDelta = 0;
    } else if (_expanded && _directDragDelta >= _directDragThreshold) {
      _collapse();
      _directDragDelta = 0;
    }
  }

  void _onDirectDragEnd(double velocityY) {
    if (!_expanded && velocityY < -kMinFlingVelocity && _canExpand) {
      _expandDirect();
    } else if (_expanded && velocityY > kMinFlingVelocity) {
      _collapse();
    }
    _directDragDelta = 0;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ink = InkTheme.maybeOf(context);
    final screenHeight = MediaQuery.sizeOf(context).height;
    final keyboard = widget.avoidKeyboard
        ? MediaQuery.viewInsetsOf(context).bottom
        : 0.0;
    _screenHeight = screenHeight;
    _keyboardInset = keyboard;
    final fixedHeight = widget.heightFactor != null;
    final header = widget.title != null || widget.showCloseButton
        ? AppSheetHeader(
            title: widget.title,
            illustrationSlot: widget.illustrationSlot,
            followsHandle: widget.showHandle,
            showCloseButton: widget.showCloseButton,
            closeButtonKey: widget.closeButtonKey,
            closeIcon: widget.closeIcon,
          )
        : null;
    final chromeHeight =
        (widget.showHandle ? _handleHeight : 0.0) +
        (header?._height(context) ?? 0.0);

    final bgColor = ink?.paper ?? AppSheet.backgroundColor(cs);
    final radius = ink == null ? AppSheet.borderRadius : BorderRadius.zero;
    Widget topChrome = Column(
      mainAxisSize: MainAxisSize.min,
      children: [if (widget.showHandle) const AppSheetHandle(), ?header],
    );
    if (_isDynamic) {
      topChrome = RawGestureDetector(
        behavior: HitTestBehavior.opaque,
        gestures: {
          _DirectionalVerticalDragRecognizer:
              GestureRecognizerFactoryWithHandlers<
                _DirectionalVerticalDragRecognizer
              >(() => _DirectionalVerticalDragRecognizer(), (instance) {
                instance.allowUp = () => _canExpand;
                instance.allowDown = () => _canCollapse;
                instance.onStart = _onDirectDragStart;
                instance.onUpdate = _onDirectDragUpdate;
                instance.onEnd = _onDirectDragEnd;
              }),
        },
        child: topChrome,
      );
    }

    // Keep child in a stable tree slot (SizedBox placeholder + body inside
    // Column) while topChrome overlays at top = revealOffset. During reveal
    // expansion, only the clip rect and topChrome translate upward while body
    // stays completely stationary on screen.
    final Widget bodyLayout = SafeArea(
      top: false,
      bottom: keyboard == 0,
      child: Column(
        mainAxisSize: fixedHeight ? MainAxisSize.max : MainAxisSize.min,
        children: [
          SizedBox(width: double.infinity, height: chromeHeight),
          if (fixedHeight)
            Expanded(
              child: Padding(padding: widget.padding, child: widget.child),
            )
          else
            Flexible(
              child: Padding(padding: widget.padding, child: widget.child),
            ),
        ],
      ),
    );

    Widget content = AnimatedBuilder(
      animation: _curved,
      builder: (context, body) {
        final revealOffset =
            _transitionMode == _SheetTransitionMode.revealExpand
            ? (1.0 - _curved.value) * _revealDeltaPx
            : 0.0;

        return ClipRect(
          clipper: _TopRevealClipper(revealOffset),
          child: Stack(
            children: [
              Positioned.fill(
                top: revealOffset,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: radius,
                  ),
                ),
              ),
              Material(
                key: _sheetKey,
                type: MaterialType.transparency,
                borderRadius: radius,
                clipBehavior: Clip.antiAlias,
                child: body,
              ),
              Positioned(
                left: 0,
                right: 0,
                top: revealOffset,
                child: ClipRRect(
                  borderRadius: radius,
                  child: ColoredBox(color: bgColor, child: topChrome),
                ),
              ),
              if (ink != null)
                Positioned(
                  top: revealOffset,
                  left: 0,
                  right: 0,
                  height: 2,
                  child: IgnorePointer(child: ColoredBox(color: ink.border)),
                ),
            ],
          ),
        );
      },
      child: bodyLayout,
    );

    if (_isDynamic) {
      content = NotificationListener<ScrollMetricsNotification>(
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
      frame = AnimatedBuilder(
        animation: _curved,
        builder: (context, child) {
          final double maxHeight;
          if (_transitionMode == _SheetTransitionMode.resizeCollapse) {
            final currentFactor = lerpDouble(initial, expanded, _curved.value)!;
            maxHeight = (screenHeight * currentFactor - keyboard)
                .clamp(0.0, screenHeight)
                .toDouble();
          } else {
            final factor = _expanded ? expanded : initial;
            maxHeight = (screenHeight * factor - keyboard)
                .clamp(0.0, screenHeight)
                .toDouble();
          }
          return ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: child,
          );
        },
        child: content,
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

class _TopRevealClipper extends CustomClipper<Rect> {
  const _TopRevealClipper(this.topOffset);

  final double topOffset;

  @override
  Rect getClip(Size size) {
    final top = topOffset.clamp(0.0, size.height);
    return Rect.fromLTRB(0, top, size.width, size.height);
  }

  @override
  bool shouldReclip(_TopRevealClipper oldClipper) =>
      oldClipper.topOffset != topOffset;
}

/// Vertical drag recognizer that conditionally accepts upward and/or downward
/// drags, rejecting disallowed directions so an enclosing [BottomSheet] can
/// handle pull-to-dismiss seamlessly.
class _DirectionalVerticalDragRecognizer extends OneSequenceGestureRecognizer {
  bool Function() allowUp = () => false;
  bool Function() allowDown = () => false;
  VoidCallback? onStart;
  ValueChanged<double>? onUpdate;
  ValueChanged<double>? onEnd;

  int? _pointer;
  Offset? _startPosition;
  VelocityTracker? _velocityTracker;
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
    _velocityTracker = VelocityTracker.withKind(event.kind)
      ..addPosition(event.timeStamp, event.position);
    _accepted = false;
    _resolved = false;
    startTrackingPointer(event.pointer, event.transform);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event.pointer != _pointer) return;
    if (event is PointerMoveEvent) {
      _velocityTracker?.addPosition(event.timeStamp, event.position);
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
      if (_accepted) {
        final vy = _velocityTracker?.getVelocity().pixelsPerSecond.dy ?? 0.0;
        onEnd?.call(vy);
      } else if (!_resolved) {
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
    _velocityTracker = null;
    _accepted = false;
    _resolved = false;
  }

  @override
  String get debugDescription => 'directional vertical drag';
}

/// Pinned top header bar for bottom sheets: compact title and
/// top-right close (`×`) button, staying visible while sheet content scrolls.
class AppSheetHeader extends StatelessWidget {
  const AppSheetHeader({
    super.key,
    this.title,
    this.illustrationSlot,
    this.followsHandle = true,
    this.showCloseButton = true,
    this.closeButtonKey,
    this.closeIcon = AppGlyph.close,
    this.leading,
    this.trailingActions = const [],
  });

  final String? title;
  final String? illustrationSlot;

  /// 自绘弹层也在把手下方使用此标题栏，由标题栏统一留出漫绘斜框的间距。
  final bool followsHandle;
  final bool showCloseButton;
  final Key? closeButtonKey;
  final IconData closeIcon;
  final Widget? leading;
  final List<Widget> trailingActions;

  double get _inkTopGap => followsHandle ? AppSpacing.sm : 0;

  // 与正文的顶部占位共用，避免大字号下标题盖住第一行。
  double _height(BuildContext context) {
    if (title == null || InkTheme.maybeOf(context) == null) return 44;
    final fontSize = Theme.of(context).textTheme.titleMedium?.fontSize ?? 16;
    final scaled = MediaQuery.textScalerOf(context).scale(fontSize);
    return _inkTopGap + (scaled * 1.5 + AppSpacing.lg).clamp(52.0, 80.0);
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final l10n = AppLocalizations.of(context);
    final trailingCount = trailingActions.length + (showCloseButton ? 1 : 0);
    final sidePadding = trailingCount > 1 ? 96.0 : 52.0;
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ...trailingActions,
        if (showCloseButton)
          IconButton(
            key: closeButtonKey ?? const ValueKey('app-sheet-close'),
            tooltip: l10n?.closeButton,
            onPressed: () => Navigator.of(context).maybePop(),
            icon: Icon(closeIcon, size: AppIconSize.lg),
            visualDensity: VisualDensity.compact,
          ),
      ],
    );

    if (title != null && InkTheme.maybeOf(context) != null) {
      return SizedBox(
        height: _height(context),
        child: Padding(
          padding: EdgeInsetsDirectional.only(
            top: _inkTopGap,
            start: leading == null ? AppSpacing.lg : AppSpacing.xs,
            end: trailingCount == 0 ? AppSpacing.lg : AppSpacing.xs,
          ),
          child: Row(
            children: [
              ?leading,
              Expanded(
                child: InkHeading(
                  title: title!,
                  slot: illustrationSlot ?? 'app-sheet.header',
                  lowerRightTip: followsHandle,
                  illustrate: illustrationSlot != null,
                  trailing: trailingCount == 0 ? null : actions,
                ),
              ),
            ],
          ),
        ),
      );
    }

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
            PositionedDirectional(end: AppSpacing.xs, child: actions),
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
            color:
                InkTheme.maybeOf(context)?.border ??
                Theme.of(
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
/// height) without intercepting inner scrolling. Once scrolled by the 70%→90%
/// height span (or to the bottom for 70%–90% tall content), the top chrome
/// smoothly reveals upward to [expandedMaxHeightFactor] (90%) while compensating
/// the scroll offset so visible content stays stationary on screen.
///
/// Pass [heightFactor] for a fixed height (e.g. `1` for full-screen sheets), or
/// [maxHeightFactor] for a fixed single-stage cap.
Future<T?> showAppSheet<T>(
  BuildContext context, {
  String? title,
  String? illustrationSlot,
  bool showCloseButton = true,
  Key? closeButtonKey,
  IconData closeIcon = AppGlyph.close,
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
    // 阅读器只隔离正文和沉浸工具栏。弹层统一捕获外侧的应用主题。
    context: ReaderTheme.panelContextOf(context),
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
        illustrationSlot: illustrationSlot,
        showCloseButton: showCloseButton,
        closeButtonKey: closeButtonKey,
        closeIcon: closeIcon,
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
