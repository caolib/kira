part of '../novel_reader_page.dart';

extension _NovelReaderTtsPart on _NovelReaderPageState {
  static const double _ttsScrollAlignment = 0.35;

  bool get _ttsActive => _ttsController?.isActive ?? false;

  NovelReaderAnchor? get _ttsHighlightAnchor =>
      _ttsActive ? _ttsController?.currentAnchor : null;

  Future<NovelTtsController> _ensureTtsController() async {
    final existing = _ttsController;
    if (existing != null) return existing;
    final settings = await NovelTtsSettings.load();
    final controller = NovelTtsController(
      settings: settings,
      dialogueQuotes: _settings.dialogueQuotes,
      onParagraphChanged: _onTtsParagraphChanged,
      onCursorChanged: _onTtsCursorChanged,
      onVolumeFinished: _onTtsVolumeFinished,
      chapterTitleResolver: _resolveTtsChapterTitle,
    )..addListener(_onTtsStateChanged);
    _ttsController = controller;
    return controller;
  }

  String _resolveTtsChapterTitle(int itemIndex) {
    final document = _document;
    if (document == null ||
        document.itemCount == 0 ||
        itemIndex < 0 ||
        itemIndex >= document.itemCount) {
      return _accessDetail?.volume.name ?? '';
    }
    final paragraph = document.paragraphAt(itemIndex);
    final detail = _currentVolumeDetail;
    if (detail?.toc != null) {
      final chapter = epubChapterName(
        detail!,
        entryIndex: paragraph.entry.entryIndex,
        paragraphIndex: paragraph.paragraphIndex,
      );
      if (chapter.isNotEmpty) return chapter;
    }
    return paragraph.entry.name.isNotEmpty
        ? paragraph.entry.name
        : (_accessDetail?.volume.name ?? '');
  }

  void _onTtsStateChanged() {
    if (!mounted) return;
    _refresh(() {});
  }

  void _onTtsParagraphChanged(NovelReaderAnchor anchor, int itemIndex) {
    if (!mounted || !_ttsFollowing || _paged) return;
    _followTtsInScrollMode(anchor, itemIndex);
  }

  void _followTtsInScrollMode(NovelReaderAnchor anchor, int itemIndex) {
    final target = NovelReaderAnchor(
      entryIndex: anchor.entryIndex,
      paragraphIndex: anchor.paragraphIndex,
      alignment: _ttsScrollAlignment,
      volumeId: anchor.volumeId,
    );
    final window = _epubWindow;
    final outsideWindow =
        window != null && (itemIndex < window.start || itemIndex >= window.end);
    final viewport = _viewportKey.currentState;
    if (!outsideWindow && viewport != null && viewport.scrollToAnchor(target)) {
      return;
    }
    _jumpTo(target, flushBeforeJump: false);
  }

  void _onTtsCursorChanged(
    NovelReaderAnchor anchor,
    int itemIndex,
    int textOffset,
  ) {
    if (!mounted || !_ttsFollowing || !_paged) return;
    _followTtsInPagedMode(anchor, itemIndex, textOffset);
  }

  void _followTtsInPagedMode(
    NovelReaderAnchor anchor,
    int itemIndex,
    int textOffset,
  ) {
    final window = _epubWindow;
    final outsideWindow =
        window != null && (itemIndex < window.start || itemIndex >= window.end);
    final pageView = _pageViewKey.currentState;
    if (!outsideWindow && pageView != null) {
      pageView.followAnchor(anchor, charOffset: textOffset);
      return;
    }
    _jumpTo(
      NovelReaderAnchor(
        entryIndex: anchor.entryIndex,
        paragraphIndex: anchor.paragraphIndex,
        alignment: _ttsScrollAlignment,
        volumeId: anchor.volumeId,
      ),
      flushBeforeJump: false,
    );
  }

  Future<bool> _onTtsVolumeFinished() async {
    if (!mounted || !_canStepVolume(1)) return false;
    _ttsResumeAfterVolumeLoad = true;
    _stepVolume(1);
    return true;
  }

  void _onUserManualBrowseDuringTts() {
    if (_ttsActive && _ttsFollowing) {
      _refresh(() => _ttsFollowing = false);
    }
  }

  Future<void> _toggleTts() async {
    final l10n = AppLocalizations.of(context)!;
    if (_usesOriginalLayout) {
      showToast(context, l10n.novelTtsOriginalLayoutUnsupported);
      return;
    }
    if (_ttsActive) {
      await _stopTts();
      return;
    }
    final document = _document;
    if (document == null || document.itemCount == 0) return;
    final startItem = (_location?.itemIndex ?? document.itemFor(_target)).clamp(
      0,
      document.itemCount - 1,
    );
    await _startTtsAtItem(startItem);
  }

  Future<void> _startTtsFromAnchor(NovelReaderAnchor anchor) async {
    final l10n = AppLocalizations.of(context)!;
    if (_usesOriginalLayout) {
      showToast(context, l10n.novelTtsOriginalLayoutUnsupported);
      return;
    }
    final document = _document;
    if (document == null || document.itemCount == 0) return;
    final item = document.itemFor(anchor).clamp(0, document.itemCount - 1);
    await _startTtsAtItem(item);
  }

  Future<void> _startTtsAtItem(int startItem) async {
    final document = _document;
    if (document == null || document.itemCount == 0) return;
    final controller = await _ensureTtsController();
    if (!mounted) return;
    _ttsFollowing = true;
    _ttsBarHidden = false;
    _setToolbarVisible(false);
    final bookName = _content?.detail.book.name ?? _fallbackName;
    await controller.start(
      document: document,
      startItemIndex: startItem,
      bookTitle: bookName,
    );
  }

  Future<void> _stopTts() async {
    _ttsResumeAfterVolumeLoad = false;
    _ttsFollowing = true;
    _ttsBarHidden = false;
    await _ttsController?.stop();
  }

  void _toggleTtsBarHidden() {
    _refresh(() => _ttsBarHidden = !_ttsBarHidden);
  }

  void _returnToTtsPosition() {
    final controller = _ttsController;
    final anchor = controller?.currentAnchor;
    if (controller == null || anchor == null) return;
    _refresh(() => _ttsFollowing = true);
    final itemIndex =
        controller.currentItemIndex ?? _document?.itemFor(anchor) ?? 0;
    if (_paged) {
      _followTtsInPagedMode(anchor, itemIndex, controller.currentTextOffset);
      return;
    }
    _followTtsInScrollMode(anchor, itemIndex);
  }

  Future<void> _showTtsSettings() async {
    final controller = await _ensureTtsController();
    if (!mounted) return;
    await showAppSheet<void>(
      context,
      title: AppLocalizations.of(context)!.novelTtsSettings,
      child: NovelTtsSettingsSheet(controller: controller),
    );
  }

  void _handleVolumeLoadedForTts(NovelTextDocument document) {
    final controller = _ttsController;
    if (controller == null) return;
    if (_ttsResumeAfterVolumeLoad && controller.isActive) {
      _ttsResumeAfterVolumeLoad = false;
      final bookName = _content?.detail.book.name ?? _fallbackName;
      unawaited(
        controller.continueWithDocument(
          document: document,
          bookTitle: bookName,
        ),
      );
      return;
    }
    if (controller.isActive) {
      // 用户手动切换了卷册：停止旧卷朗读，避免高亮与声音错位。
      unawaited(_stopTts());
    }
  }

  void _syncContinuousDocumentToTts(NovelTextDocument document) {
    final controller = _ttsController;
    if (controller == null || !controller.isActive) return;
    controller.syncDocument(
      document,
      bookTitle: _content?.detail.book.name ?? _fallbackName,
    );
  }

  Widget _buildTtsBar({bool useBottomSafeArea = true}) {
    final controller = _ttsController;
    if (controller == null || !controller.isActive) {
      return const SizedBox.shrink();
    }
    return NovelTtsBar(
      controller: controller,
      following: _ttsFollowing,
      hidden: _ttsBarHidden,
      useBottomSafeArea: useBottomSafeArea,
      onReturnToReading: _returnToTtsPosition,
      onToggleHidden: _toggleTtsBarHidden,
      onOpenSettings: () => unawaited(_showTtsSettings()),
      onClose: () => unawaited(_stopTts()),
    );
  }
}
