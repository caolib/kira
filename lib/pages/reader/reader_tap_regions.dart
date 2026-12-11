part of '../reader_page.dart';

extension _ReaderTapRegions on _ReaderPageState {
  void _dispatchReaderTap(Offset globalPosition) {
    if (_editingTapRegions || _loading || _flingBrakeGuard.consumeTap()) return;
    final viewport = _readingViewportKey.currentContext?.findRenderObject();
    if (viewport is! RenderBox || !viewport.hasSize || viewport.size.isEmpty) {
      return;
    }
    final point = viewport.globalToLocal(globalPosition);
    final layout = _user.reader.tapLayouts.layoutFor(
      isPageMode: _isPageMode,
      direction: _user.readerScrollDirection,
    );
    final action = layout.actionAt(
      Offset(point.dx / viewport.size.width, point.dy / viewport.size.height),
    );
    switch (action) {
      case ReaderTapAction.none:
        // 明确消费空动作，不能回落到旧的翻页/工具栏行为。
        return;
      case ReaderTapAction.toggleToolbar:
        _toggleToolbar();
      case ReaderTapAction.backward:
        if (_isPageMode) {
          unawaited(_prevPage());
        } else {
          unawaited(_scrollByTap(forward: false));
        }
      case ReaderTapAction.forward:
        if (_isPageMode) {
          unawaited(_nextPage());
        } else {
          unawaited(_scrollByTap(forward: true));
        }
      case ReaderTapAction.previousChapter:
        final previous = _detail?.prev;
        if (previous == null) {
          showToast(
            context,
            AppLocalizations.of(context)!.readerNoPreviousChapter,
          );
        } else {
          _goChapter(previous);
        }
      case ReaderTapAction.nextChapter:
        final next = _detail?.next;
        if (next == null) {
          showToast(
            context,
            AppLocalizations.of(context)!.readerAlreadyLastChapter,
          );
        } else {
          _goChapter(next);
        }
    }
  }

  Future<void> _scrollByTap({required bool forward}) async {
    if (!_itemScrollController.isAttached || _detail == null) return;
    final viewport = _readingViewportKey.currentContext?.findRenderObject();
    if (viewport is! RenderBox || !viewport.hasSize) return;
    final extent = _isHorizontalScrollMode
        ? viewport.size.width
        : viewport.size.height;
    // 列表在缩放层内，除以缩放倍率后才对应用户实际可见视口的 80%。
    final distance = extent * 0.8 / _scrollZoomController.scale;
    try {
      await _scrollOffsetController.animateScroll(
        // 当前依赖的 offset 正值沿逻辑阅读顺序前进，reverse 列表不另取反。
        offset: forward ? distance : -distance,
        // scrollable_positioned_list 不接受零时长，1ms 在下一帧直接到位。
        duration: _user.readerInstantPageTurn || prefersReducedMotion(context)
            ? const Duration(milliseconds: 1)
            : const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
      );
    } catch (error, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'reader.tap_regions.scroll',
        ),
      );
      if (mounted) {
        showToast(
          context,
          AppLocalizations.of(context)!.readerTapActionFailed(error.toString()),
        );
      }
    }
  }

  void _openTapRegionEditor() {
    if (_editingTapRegions || _loading || _detail == null) return;
    _pauseAutoScrollForOverlay();
    final position = _scrollingPosition;
    position?.jumpTo(position.pixels);
    _scrollZoomController.stopFling();
    _flingBrakeGuard.consumeTap();
    _setState(() => _editingTapRegions = true);
  }

  void _closeTapRegionEditor() {
    if (!mounted) return;
    _setState(() => _editingTapRegions = false);
    _systemUi.setToolbarVisible(_showToolbar);
    _resumeAutoScrollAfterOverlay();
  }
}
