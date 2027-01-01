part of '../reader_page.dart';

extension _ReaderPageMode on _ReaderPageState {
  String? _prevUuidForPageTurn(String? prevUuid) {
    final l10n = AppLocalizations.of(context)!;
    if (prevUuid == null) {
      showToast(context, l10n.readerNoPreviousChapter);
      return null;
    }
    if (_loadingPrevChainChapter) {
      showToast(context, l10n.readerLoadingPrevChapter);
      return null;
    }
    return prevUuid;
  }

  bool _notifyIfLoadingNextChapter() {
    if (!_loadingNextChainChapter) return false;
    showToast(context, AppLocalizations.of(context)!.readerLoadingNextChapter);
    return true;
  }

  Future<void> _prevPage() async {
    final detail = _detail;
    if (detail == null) return;
    // 双页模式按整屏跨页翻动：一次退一组两页。
    if (_isDoublePageMode) return _prevSpread();
    if (_currentPage > 1) {
      return _jumpPageControllerTo(
        _chainChapterStart(_chainIndex) + _currentPage - 2,
      );
    }
    if (_chainIndex > 0) {
      final prevChapter = _chain[_chainIndex - 1];
      final target = _chainChapterStart(_chainIndex) - 1;
      _syncActiveChapterFromGlobal(_chainIndex - 1);
      _setState(() => _currentPage = prevChapter.contents.length);
      final turn = _jumpPageControllerTo(target);
      _saveReadingHistory();
      return turn;
    }
    final prevUuid = _prevUuidForPageTurn(detail.prev);
    if (prevUuid == null) return;
    final generation = _chainGeneration;
    final prepended = await _prependPrevChapterToChain();
    if (!mounted ||
        generation != _chainGeneration ||
        _loading ||
        !_isPageMode ||
        _isDoublePageMode ||
        _detail != detail) {
      return;
    }
    if (!prepended) {
      // 拼接失败：降级为整章跳转。
      _goChapter(prevUuid);
      return;
    }
    final prevChapter = _chain.first;
    _syncActiveChapterFromGlobal(0);
    _setState(() => _currentPage = prevChapter.contents.length);
    _saveReadingHistory();
    return _jumpPageControllerAfterLayout();
  }

  /// 等待新章节进入 PageView，再按当前章节锚点换算控制器索引。
  Future<void> _jumpPageControllerAfterLayout() async {
    final detail = _detail;
    final page = _currentPage;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted ||
        _loading ||
        !_isPageMode ||
        _detail != detail ||
        _currentPage != page) {
      return;
    }
    return _jumpPageControllerTo(
      _pageControllerIndexFor(_chainIndex, page - 1),
    );
  }

  Future<void> _jumpPageControllerTo(int globalIndex) async {
    if (!_isPageMode || !_pageController.hasClients) return;
    if (_user.readerInstantPageTurn ||
        (AppPlatform.supportsDesktopReaderInput &&
            prefersReducedMotion(context))) {
      _pageController.jumpToPage(globalIndex);
      return;
    }
    await _pageController.animateToPage(
      globalIndex,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  Future<void> _nextPage() async {
    final detail = _detail;
    if (detail == null) return;
    if (_isDoublePageMode) return _nextSpread();
    final imageCount = detail.contents.length;
    if (_currentPage < imageCount) {
      return _jumpPageControllerTo(
        _chainChapterStart(_chainIndex) + _currentPage,
      );
    }
    if (_chainIndex < _chain.length - 1) {
      final target = _chainChapterStart(_chainIndex + 1);
      _syncActiveChapterFromGlobal(_chainIndex + 1);
      _setState(() => _currentPage = 1);
      final turn = _jumpPageControllerTo(target);
      _saveReadingHistory();
      return turn;
    }
    final nextUuid = _chain.last.next;
    if (nextUuid == null) {
      // 最后一话：末尾空白页统一触发返回目录。
      return _jumpPageControllerTo(_chainImageCount);
    }
    if (_notifyIfLoadingNextChapter()) return;
    final appended = await _appendNextChapterToChain();
    if (!mounted ||
        !appended ||
        _loading ||
        !_isPageMode ||
        _isDoublePageMode ||
        _detail != detail) {
      return;
    }
    final nextIndex = _chain.indexWhere((chapter) => chapter.uuid == nextUuid);
    if (nextIndex < 0) return;
    _syncActiveChapterFromGlobal(nextIndex);
    _setState(() => _currentPage = 1);
    _saveReadingHistory();
    return _jumpPageControllerAfterLayout();
  }

  // ── 翻页模式 ──

  void _handlePageModeTapAt(Offset globalPosition) {
    _dispatchReaderTap(globalPosition);
  }

  /// 拖动位移是否代表"向下一页前进"。
  /// 左到右: 向左拖前进; 右到左: 向右拖前进; 垂直: 向上拖前进（与 PageView 一致）。
  bool _instantTurnForward(double delta) {
    if (_isVerticalPageMode) return delta < 0;
    final rtl = _user.readerScrollDirection == 1;
    return rtl ? delta > 0 : delta < 0;
  }

  void _onInstantTurnDragStart(DragStartDetails details) {
    _instantTurnDragDelta = 0;
    _instantTurnCommitted = false;
  }

  void _onInstantTurnDragUpdate(DragUpdateDetails details) {
    if (_instantTurnCommitted || _detail == null) return;
    _instantTurnDragDelta += _isVerticalPageMode
        ? details.delta.dy
        : details.delta.dx;
    final viewport = _isVerticalPageMode
        ? MediaQuery.sizeOf(context).height
        : MediaQuery.sizeOf(context).width;
    // 越过视口约五分之一即翻页；一次拖动只翻一页，抬手后才能再翻。
    if (_instantTurnDragDelta.abs() >= viewport * 0.2) {
      _instantTurnCommitted = true;
      if (_instantTurnForward(_instantTurnDragDelta)) {
        unawaited(_nextPage());
      } else {
        unawaited(_prevPage());
      }
    }
  }

  void _onInstantTurnDragEnd(DragEndDetails details) {
    _instantTurnDragDelta = 0;
    _instantTurnCommitted = false;
  }

  void _onInstantTurnDragCancel() {
    _instantTurnDragDelta = 0;
    _instantTurnCommitted = false;
  }

  Widget _wrapPageModeGestures(Widget pageView) {
    final instantDrag = _user.readerInstantPageTurn && !_pageImageZoomed;
    final horizontal = instantDrag && !_isVerticalPageMode;
    final vertical = instantDrag && _isVerticalPageMode;
    return Listener(
      onPointerDown: (_) => _flingBrakeGuard.onPointerDown(DateTime.now()),
      child: GestureDetector(
        onTapUp: (details) => _handlePageModeTapAt(details.globalPosition),
        onHorizontalDragStart: horizontal ? _onInstantTurnDragStart : null,
        onHorizontalDragUpdate: horizontal ? _onInstantTurnDragUpdate : null,
        onHorizontalDragEnd: horizontal ? _onInstantTurnDragEnd : null,
        onHorizontalDragCancel: horizontal ? _onInstantTurnDragCancel : null,
        onVerticalDragStart: vertical ? _onInstantTurnDragStart : null,
        onVerticalDragUpdate: vertical ? _onInstantTurnDragUpdate : null,
        onVerticalDragEnd: vertical ? _onInstantTurnDragEnd : null,
        onVerticalDragCancel: vertical ? _onInstantTurnDragCancel : null,
        child: pageView,
      ),
    );
  }

  /// 使用当前 PageView 构建时的分组和末尾空白页索引，不重新按最新设置推算。
  void _onPageViewChanged(
    int index, {
    required int? endBlankIndex,
    DoublePageLayout? spreadLayout,
  }) {
    // 末尾空白页：返回目录
    if (index == endBlankIndex) {
      if (!_autoAdvancingChapter) {
        _autoAdvancingChapter = true;
        _exitToCatalog();
      }
      return;
    }
    final pages = spreadLayout?.pagesInSpread(index);
    final DoublePageAnchor anchor;
    if (pages == null) {
      final (ci, li) = _resolveChainImage(index);
      anchor = (chapterIndex: ci, imageIndex: li);
    } else {
      if (pages.isEmpty) return;
      anchor = pages.first;
    }
    final chapterChanged = _syncActiveChapterFromGlobal(anchor.chapterIndex);
    _setState(() {
      // 页码沿用「跨页首页」，书签、历史、底部进度条口径保持一致。
      _currentPage = anchor.imageIndex + 1;
      // 跳页（滑块等）后当前页未放大，恢复翻页手势。
      _pageImageZoomed = false;
      if (!_isDraggingSlider) {
        _showToolbar = false;
        _systemUi.setToolbarVisible(false);
      }
    });
    _saveReadingHistory();
    // 双页模式即使只有一张图，也按跨页首页前后各三张预加载。
    _preloadChainImages(
      anchor.chapterIndex,
      anchor.imageIndex,
      range: spreadLayout == null ? 2 : 3,
    );
    // 接近链尾且有下一话：预加载下一话到链中，翻页时即可无缝衔接。
    final tail = pages?.last ?? anchor;
    if (tail.chapterIndex == _chain.length - 1 &&
        tail.imageIndex >= _chain.last.contents.length - 2 &&
        _chain.last.next != null &&
        !_loadingNextChainChapter) {
      _appendNextChapterToChain();
    }
    if (chapterChanged) {
      _preloadComments();
    }
    // 停在链首话第一页且还有上一话：预拼接上一话，让索引 0 之前有
    // 真实页面，拖动即可回翻（否则 PageView 无前页，拖动无响应）。
    _maybePrependPrevForPageMode();
  }

  Widget _buildPageMode() {
    // 双页阅读是另一套「按跨页分页」的构建逻辑，与单页路径互不影响。
    if (_isDoublePageMode) return _buildDoublePageSpreadMode();
    final instantTurn = _user.readerInstantPageTurn;
    final totalChapters = _chainImageCount;
    // 最后一话无下一话时，末尾追加一个空白页用于返回目录
    final hasEndBlank = _chain.last.next == null;
    final itemCount = totalChapters + (hasEndBlank ? 1 : 0);
    final pageView = NotificationListener<ScrollNotification>(
      onNotification: (n) {
        _recordFlingBrakeScroll(n);
        // 回翻意图才拼接上一话（竖向上拖 / 横向反向拖，均产生 overscroll < 0，
        // 符号只取决于滚动轴方向与 reverse 无关）。进入一话不预取，章节数据
        // 请求数与不预取时一致：翻回第一页由 onPageChanged 触发，在第一页
        // 立即回翻由这里触发。无动画翻页模式拖动走 _prevPage，无此通知。
        if (n is OverscrollNotification && n.overscroll < 0) {
          _maybePrependPrevForPageMode();
        }
        return false;
      },
      child: PageView.builder(
        // 连续阅读：章切换不重建 PageView，避免丢位置；用稳定 key。
        key: ValueKey('page-continuous-$_scrollWidgetVersion'),
        controller: _pageController,
        scrollDirection: _isVerticalPageMode ? Axis.vertical : Axis.horizontal,
        reverse: !_isVerticalPageMode && _user.readerScrollDirection == 1,
        allowImplicitScrolling: true,
        physics: instantTurn || _pageImageZoomed
            ? const NeverScrollableScrollPhysics()
            : null,
        itemCount: itemCount,
        onPageChanged: (index) => _onPageViewChanged(
          index,
          endBlankIndex: hasEndBlank ? totalChapters : null,
        ),
        itemBuilder: (_, i) {
          // 末尾空白页
          if (hasEndBlank && i == totalChapters) {
            return const SizedBox.expand();
          }
          final (ci, li) = _resolveChainImage(i);
          final chapter = _chain[ci];
          // 每章末页均显示底部操作（目录/评论/下一章），便于随时切换。
          final isChapterLastPage = li == chapter.contents.length - 1;
          // 只有当前页允许保持放大状态；切走的页自动复位缩放，
          // 避免滑回时页面仍处于放大却无法平移的不一致状态。
          final zoomActive =
              i == _chainChapterStart(_chainIndex) + (_currentPage - 1);
          final child = Center(
            child: _buildReaderImageGesture(
              chapter,
              li,
              retryKey: i,
              zoomActive: zoomActive,
            ),
          );
          if (isChapterLastPage) {
            return Column(
              children: [
                Expanded(child: child),
                _PageModeEndActions(
                  hasNext: chapter.next != null,
                  commentCount: _commentCountFor(chapter),
                  onCatalog: _exitToCatalog,
                  onComments: () => _showChapterComments(chapter: chapter),
                  onNextChapter: chapter.next != null
                      ? () => _goChapter(chapter.next)
                      : null,
                ),
              ],
            );
          }
          return child;
        },
      ),
    );
    return _wrapPageModeGestures(pageView);
  }
}
