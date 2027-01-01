part of '../novel_reader_page.dart';

extension _NovelReaderBookmarksPart on _NovelReaderPageState {
  /// 短暂高亮的书签段落；定时自动清除，滚动或跳转提前清除。
  static const _highlightDuration = Duration(milliseconds: 2500);

  Future<void> _loadBookmarks() async {
    try {
      await _bookmarks.ensureLoaded();
      _refresh(() => _bookmarksLoaded = true);
    } catch (error, stack) {
      _warn(error, stack, 'bookmarks.load');
    }
  }

  /// 当前生效视图垂直中点处的段落（工具栏书签以此为准）。
  NovelReaderLocation? get _viewerCenter => _usesOriginalLayout
      ? _location
      : _fullLocation(
          _paged
              ? _pageViewKey.currentState?.anchorAtViewportCenter()
              : _viewportKey.currentState?.anchorAtViewportCenter(),
        );

  /// 工具栏书签按钮的参照段落：视口垂直中点覆盖的段落（阅读习惯以
  /// 屏幕中间为基准），顶部首段仅在视口状态不可用时兜底。
  bool get _isBookmarked =>
      _hasBookmark(_viewerCenter?.anchor ?? _location?.anchor);

  bool _hasBookmark(NovelReaderAnchor? anchor) =>
      anchor != null &&
      _bookmarks.isBookmarked(
        pathWord: _pathWord,
        volumeId: anchor.volumeId.isEmpty ? _volumeId : anchor.volumeId,
        entryIndex: anchor.entryIndex,
        paragraphIndex: anchor.paragraphIndex,
      );

  /// 长按菜单指定段落，工具栏默认取视口中点；两者共用当前阅读会话的操作锁。
  Future<void> _toggleBookmark({NovelReaderLocation? target}) async {
    if (_loading || _bookmarking) return;
    final location = target ?? _viewerCenter ?? _viewerLocation;
    if (location == null || _content == null || _document == null) return;
    final session = _session;
    _refresh(() => _bookmarking = true);
    try {
      final added = await _bookmarks.toggle(
        progress: _progressAt(location, DateTime.now()),
      );
      if (!_active(session)) return;
      _refresh(() => _bookmarksLoaded = true);
      // 添加/取消书签都不弹提示：添加有段落闪光确认，取消时书签
      // 标记消失本身已可见。
      if (added) {
        _showHighlight(location.anchor);
      } else if (_isSameAnchor(_highlight, location.anchor)) {
        _clearHighlight();
      }
    } catch (error, stack) {
      _warn(error, stack, 'bookmarks.toggle');
      if (mounted && _active(session)) {
        showToast(
          context,
          AppLocalizations.of(
            context,
          )!.bookmarksUpdateFailedDetail(novelErrorMessage(error)),
          isError: true,
        );
      }
    } finally {
      if (_active(session)) _refresh(() => _bookmarking = false);
    }
  }

  /// 书签进入的高亮：只在实际落点与书签段落一致时生效，避免
  /// resume 等情况改写落点后高亮到别的段落。命中时把落点改为
  /// 视口中部（阅读习惯），不再贴顶显示。
  void _applyEntryHighlight(NovelTextDocument document) {
    final pending = _pendingEntryHighlight;
    _pendingEntryHighlight = null;
    if (pending == null ||
        document.itemCount == 0 ||
        !_isSameAnchor(pending, _target)) {
      return;
    }
    _target = document.anchorFor(document.itemFor(pending), alignment: 0.5);
    // 这里已处于 setState 内，直接改字段即可；动画启动交给
    // 帧回调，避免在同一次 build 里触发 vsync 断言。
    _highlight = pending;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_disposed && _highlight == pending) {
        _startHighlightFade();
      }
    });
  }

  /// 闪光高亮一个段落（书签指向处）：淡入后保持，到期/滚动/跳转淡出。
  /// 长按菜单的选中态用相同卡片，但不自动过期，随菜单关闭淡出。
  void _showHighlight(NovelReaderAnchor anchor, {bool expire = true}) {
    _highlightTimer?.cancel();
    _refresh(() => _highlight = anchor);
    _startHighlightFade(expire: expire);
  }

  /// 启动一次高亮生命周期：淡入 → 保持 [_highlightDuration]。
  /// [expire] 为 false 时不安排自动清除（长按选中态由调用方控制）。
  void _startHighlightFade({bool expire = true}) {
    ++_highlightGen;
    final fade =
        _highlightFade ??
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 180),
          reverseDuration: const Duration(milliseconds: 400),
        );
    if (prefersReducedMotion(context)) {
      fade.stop();
      fade.value = 1;
    } else {
      fade.forward(from: 0);
    }
    if (expire) {
      _highlightTimer = Timer(_highlightDuration, _clearHighlight);
    }
  }

  void _clearHighlight() {
    _highlightTimer?.cancel();
    if (_highlight == null) return;
    final fade = _highlightFade;
    final gen = ++_highlightGen;
    if (fade == null || prefersReducedMotion(context)) {
      fade?.stop();
      fade?.value = 0;
      _refresh(() => _highlight = null);
      return;
    }
    fade.reverse().whenCompleteOrCancel(() {
      // 淡出期间又打了新书签：旧淡出作废，新高亮不受影响。
      if (gen != _highlightGen) return;
      if (mounted && !_disposed && _highlight != null) {
        _refresh(() => _highlight = null);
      }
    });
  }

  /// 长按段落弹出的轻量上下文菜单：复制、书签。两种阅读模式同一手势
  /// （点按在翻页模式要翻页，双击识别会给单击引入延迟或先翻两页）。
  /// 菜单贴着落点弹出；书签 id 与按钮书签一致（同段落仅一个）。
  Future<void> _showParagraphMenu(
    NovelReaderParagraph paragraph,
    Offset position,
  ) async {
    final document = _document;
    if (document == null || _loading) return;
    final session = _session;
    final request = _request;
    final anchor = NovelReaderAnchor(
      entryIndex: paragraph.entry.entryIndex,
      paragraphIndex: paragraph.paragraphIndex,
      volumeId: paragraph.volumeId,
    );
    final bookmarked = _hasBookmark(anchor);
    final overlay =
        Overlay.of(context, rootOverlay: true).context.findRenderObject()!
            as RenderBox;
    // 菜单打开期间给目标段落挂选中态（同书签高亮卡片，但由菜单生命
    // 周期控制）：长按到「操作哪个段落」一目了然。
    _showHighlight(anchor, expire: false);
    final panelContext = ReaderTheme.panelContextOf(context);
    final action = await showMenu<_ParagraphAction>(
      context: panelContext,
      position: RelativeRect.fromRect(
        Rect.fromPoints(position, position.translate(0.01, 0.01)),
        Offset.zero & overlay.size,
      ),
      items: _paragraphMenuItems(panelContext, paragraph, bookmarked),
    );
    final stillHere = _active(session) && request == _request;
    if (stillHere) _clearHighlight();
    if (!stillHere || action == null) return;
    switch (action) {
      case _ParagraphAction.copy:
        await Clipboard.setData(ClipboardData(text: paragraph.text));
        if (mounted && _active(session)) {
          showToast(
            context,
            AppLocalizations.of(context)!.chapterCommentsCopied,
          );
        }
      case _ParagraphAction.toggleBookmark:
        await _toggleParagraphBookmark(anchor);
      case _ParagraphAction.readFromHere:
        await _startTtsFromAnchor(anchor);
    }
  }

  List<PopupMenuEntry<_ParagraphAction>> _paragraphMenuItems(
    BuildContext panelContext,
    NovelReaderParagraph paragraph,
    bool bookmarked,
  ) {
    final l10n = AppLocalizations.of(context)!;
    // 空行/空章节占位没有正文：复制无内容，也不允许打书签。
    final hasText = paragraph.text.trim().isNotEmpty;
    PopupMenuItem<_ParagraphAction> item(
      _ParagraphAction action,
      Icon icon,
      String label,
    ) => PopupMenuItem(
      value: action,
      enabled: hasText,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          icon,
          const SizedBox(width: AppSpacing.md),
          Text(label),
        ],
      ),
    );

    return [
      item(
        _ParagraphAction.copy,
        const Icon(AppGlyph.copyText),
        l10n.copyButton,
      ),
      item(
        _ParagraphAction.toggleBookmark,
        // 墨线菜单用实心/空心区分书签状态，工具栏仍保留原高亮色。
        Icon(
          bookmarked ? AppGlyph.bookmarkFilled : AppGlyph.bookmarks,
          color: bookmarked
              ? InkTheme.maybeOf(panelContext)?.ink ?? Colors.amberAccent
              : null,
        ),
        l10n.novelReaderBookmark,
      ),
      item(
        _ParagraphAction.readFromHere,
        const Icon(AppGlyph.headphones),
        l10n.novelTtsReadFromHere,
      ),
    ];
  }

  /// 对任意段落打/取消书签：进度取该段落在卷内的位置，对齐值用段首。
  /// 空行/空章节占位不接受书签（菜单项已禁用，这里再兜底）。
  Future<void> _toggleParagraphBookmark(NovelReaderAnchor anchor) async {
    final document = _document;
    if (document == null || document.itemCount == 0) return;
    final item = document.itemFor(anchor);
    if (document.paragraphAt(item).text.trim().isEmpty) return;
    await _toggleBookmark(
      target: NovelReaderLocation(
        anchor: anchor,
        itemIndex: item,
        // 段落书签落在段首：进度按该段落在所属卷内的位置计算。
        progress: document.progressAt(item, 0),
      ),
    );
  }
}

/// 长按段落菜单的动作。
enum _ParagraphAction { copy, toggleBookmark, readFromHere }
