part of '../app_sheet.dart';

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
