part of '../reader_page.dart';

class _DesktopSizeEdit {
  _DesktopSizeEdit(this.value);

  final int? value;
  bool saving = false;
}

extension _ReaderDesktopInput on _ReaderPageState {
  bool get _desktopInputReady =>
      !_loading &&
      _detail != null &&
      !_editingTapRegions &&
      ModalRoute.isCurrentOf(context) != false;

  Widget _buildDesktopReadingSurface(Widget child) {
    if (!AppPlatform.supportsDesktopReaderInput) return child;
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        // A translucent, childless sibling gets first refusal on wheel signals
        // without hiding the Scrollable from hit testing. An ancestor Listener
        // would lose to the built-in handler, e.g. on a vertical PageView.
        Positioned.fill(
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerSignal: _handleDesktopWheel,
            onPointerDown: (event) {
              if (_isPageMode &&
                  event.kind == PointerDeviceKind.mouse &&
                  _desktopInputReady &&
                  !_desktopReaderFocus.hasPrimaryFocus) {
                _desktopReaderFocus.requestFocus();
              }
            },
          ),
        ),
      ],
    );
  }

  void _handleDesktopWheel(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || !_desktopInputReady) return;
    final delta = event.scrollDelta.dy;
    if (delta == 0 || !delta.isFinite) return;
    final keyboard = HardwareKeyboard.instance;
    final VoidCallback handle;
    if (keyboard.isControlPressed && !_isHorizontalScrollMode) {
      handle = () => _zoomWithDesktopWheel(event.localPosition, delta < 0);
    } else if (_isPageMode) {
      handle = () =>
          unawaited(_turnDesktopPage(forward: delta > 0, wheel: true));
    } else if (_isHorizontalScrollMode &&
        event.scrollDelta.dx == 0 &&
        !keyboard.isControlPressed &&
        !keyboard.isShiftPressed) {
      final scrollable = _desktopListScrollable;
      if (scrollable == null || !scrollable.mounted) return;
      final position = scrollable.position;
      if (!position.hasContentDimensions) return;
      // ScrollPosition uses logical offsets: positive is forward even in RTL.
      handle = () => position.pointerScroll(delta);
    } else {
      return;
    }
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      event.respond(allowPlatformDefault: false);
      handle();
    });
  }

  KeyEventResult _handleDesktopPageKey(FocusNode node, KeyEvent event) {
    if (!node.hasPrimaryFocus || !_isPageMode || !_desktopInputReady) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed ||
        keyboard.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    final rtl = _user.readerScrollDirection == 1;
    final forward = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowDown || LogicalKeyboardKey.pageDown => true,
      LogicalKeyboardKey.arrowUp || LogicalKeyboardKey.pageUp => false,
      LogicalKeyboardKey.arrowLeft when !_isVerticalPageMode => rtl,
      LogicalKeyboardKey.arrowRight when !_isVerticalPageMode => !rtl,
      _ => null,
    };
    if (forward == null) return KeyEventResult.ignored;
    if (event is KeyDownEvent && !event.synthesized) {
      unawaited(_turnDesktopPage(forward: forward));
    }
    // Consume repeats as well so the framework's default PageUp/Down doesn't
    // accidentally scroll the underlying PageView while the key is held.
    return KeyEventResult.handled;
  }

  Future<void> _turnDesktopPage({
    required bool forward,
    bool wheel = false,
  }) async {
    if (_desktopTurnInFlight ||
        (wheel && _desktopWheelCooldown?.isActive == true) ||
        _isDraggingSlider ||
        _autoAdvancingChapter ||
        !_pageController.hasClients ||
        _pageController.position.isScrollingNotifier.value) {
      return;
    }
    _desktopTurnInFlight = true;
    if (wheel) {
      _desktopWheelCooldown = Timer(const Duration(milliseconds: 120), () {
        _desktopWheelCooldown = null;
      });
    }
    try {
      if (forward) {
        await _nextPage();
      } else {
        await _prevPage();
      }
    } finally {
      _desktopTurnInFlight = false;
      if (mounted) _flushPendingChainPrune();
    }
  }

  int? get _desktopScrollWidth =>
      _desktopImageSize(ReaderDesktopImageSize.scrollWidth);

  int get _desktopPageScale =>
      _desktopImageSize(ReaderDesktopImageSize.pageScale)!;

  int? _desktopImageSize(ReaderDesktopImageSize kind) {
    final edit = _desktopSizeEdits[kind];
    return switch (kind) {
      ReaderDesktopImageSize.scrollWidth =>
        edit == null ? _user.reader.desktopScrollImageWidth : edit.value,
      // 热重载可能保留范围变更前的倍率或滑杆草稿。
      ReaderDesktopImageSize.pageScale =>
        (edit?.value ?? _user.reader.desktopPageImageScale).clamp(
          kind.min,
          kind.max,
        ),
    };
  }

  double _desktopScrollWidthFor(double viewportWidth) =>
      math.min(viewportWidth, _desktopScrollWidth?.toDouble() ?? viewportWidth);

  void _zoomWithDesktopWheel(Offset focal, bool increase) {
    final kind = _isPageMode
        ? ReaderDesktopImageSize.pageScale
        : ReaderDesktopImageSize.scrollWidth;
    final double current;
    if (_isPageMode) {
      current = _desktopPageScale.toDouble();
    } else {
      final viewportWidth = MediaQuery.sizeOf(context).width;
      current = _desktopScrollWidthFor(viewportWidth);
      if (increase ? current >= viewportWidth : current <= kind.min) return;
      _onAutoScrollWheel();
    }
    final next = kind.stepFrom(current, increase: increase);
    if (next == current) return;
    _previewDesktopSize(kind, next, focal: focal);
    _desktopSizeSaveTimers[kind] = Timer(
      const Duration(milliseconds: 200),
      () => unawaited(_saveDesktopSize(kind)),
    );
  }

  void _previewDesktopSize(
    ReaderDesktopImageSize kind,
    int? value, {
    Offset? focal,
  }) {
    final current = switch (kind) {
      ReaderDesktopImageSize.scrollWidth => _desktopScrollWidth,
      ReaderDesktopImageSize.pageScale => _desktopPageScale,
    };
    if (value == current) return;
    _desktopSizeSaveTimers.remove(kind)?.cancel();
    _updateDesktopSize(kind, _DesktopSizeEdit(value), focal: focal);
  }

  void _updateDesktopSize(
    ReaderDesktopImageSize kind,
    _DesktopSizeEdit? edit, {
    Offset? focal,
  }) {
    if (kind == ReaderDesktopImageSize.pageScale) {
      _desktopPageScaleFocal = focal;
    } else if (!_isPageMode && !_isHorizontalScrollMode) {
      _scheduleDesktopScrollAnchor(focal);
    }
    _setState(() {
      if (edit == null) {
        _desktopSizeEdits.remove(kind);
      } else {
        _desktopSizeEdits[kind] = edit;
      }
    });
    _desktopSizeRevision.value++;
  }

  Future<void> _saveDesktopSize(ReaderDesktopImageSize kind) async {
    _desktopSizeSaveTimers.remove(kind)?.cancel();
    final edit = _desktopSizeEdits[kind];
    if (edit == null || edit.saving) return;
    edit.saving = true;
    try {
      await switch (kind) {
        ReaderDesktopImageSize.scrollWidth =>
          _user.reader.setDesktopScrollImageWidth(edit.value),
        ReaderDesktopImageSize.pageScale =>
          _user.reader.setDesktopPageImageScale(edit.value!),
      };
      if (identical(_desktopSizeEdits[kind], edit)) {
        _desktopSizeEdits.remove(kind);
      }
    } catch (error, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'reader.desktop_image_size',
        ),
      );
      if (!mounted || !identical(_desktopSizeEdits[kind], edit)) return;
      _updateDesktopSize(kind, null);
      showToast(
        context,
        AppLocalizations.of(
          context,
        )!.readerImageSizeSaveFailed(error.toString()),
        isError: true,
      );
    }
  }

  void _flushDesktopSizeEdits() {
    for (final kind in ReaderDesktopImageSize.values) {
      unawaited(_saveDesktopSize(kind));
    }
  }

  void _scheduleDesktopScrollAnchor(Offset? focal) {
    final viewport = _readingViewportKey.currentContext?.findRenderObject();
    if (viewport is! RenderBox || !viewport.hasSize || viewport.size.isEmpty) {
      return;
    }
    final previous = _desktopScrollResize;
    final version = _scrollWidgetVersion;
    _desktopScrollResize = (
      width: previous?.version == version
          ? previous!.width
          : _desktopScrollWidthFor(viewport.size.width),
      focal: focal,
      version: version,
    );
    if (previous != null) return;
    // Coalesce wheel ticks before layout so all deltas use the positions from
    // the last displayed frame, rather than rescaling the same snapshot twice.
    WidgetsBinding.instance.scheduleFrameCallback((_) {
      final resize = _desktopScrollResize;
      _desktopScrollResize = null;
      if (!mounted ||
          resize == null ||
          resize.version != _scrollWidgetVersion ||
          _isPageMode ||
          _isHorizontalScrollMode ||
          !_itemScrollController.isAttached) {
        return;
      }
      final size = viewport.size;
      final nextWidth = _desktopScrollWidthFor(size.width);
      if (resize.width <= 0 || nextWidth == resize.width) return;
      final focalY = (resize.focal ?? size.center(Offset.zero)).dy;
      final sceneY =
          (focalY - _scrollZoomController.offset.dy) /
          _scrollZoomController.scale;
      final point = (sceneY / size.height).clamp(0.0, 1.0);
      for (final position in _itemPositionsListener.itemPositions.value) {
        if (position.itemLeadingEdge > point ||
            position.itemTrailingEdge < point ||
            position.index >= _scrollItems.length) {
          continue;
        }
        final item = _scrollItems[position.index];
        final leading = position.itemLeadingEdge;
        final inset =
            item.kind == ChainScrollItemKind.image && item.globalIndex == 0
            ? _statusOverlayTopInset / size.height
            : 0.0;
        final imageOffset = item.kind == ChainScrollItemKind.image
            ? math.max(0.0, point - leading - inset)
            : 0.0;
        _restoringDesktopScrollAnchor = true;
        try {
          _itemScrollController.jumpTo(
            index: position.index,
            alignment: leading + imageOffset * (1 - nextWidth / resize.width),
          );
        } finally {
          _restoringDesktopScrollAnchor = false;
        }
        return;
      }
    });
  }
}
