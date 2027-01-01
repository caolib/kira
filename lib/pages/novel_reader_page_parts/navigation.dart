part of '../novel_reader_page.dart';

extension _NovelReaderNavigationPart on _NovelReaderPageState {
  Future<List<NovelVolume>> _ensureVolumes(int session, String path) {
    if (_volumesReady) return Future.value(_volumes);
    if (_volumesLoad case final pending?) return pending;
    final source = _source;
    final loading = source
        .loadVolumes(path)
        .then(
          (volumes) {
            if (_active(session)) {
              _refresh(() {
                _volumes = volumes;
                _volumesReady = true;
              });
              // 正文先打开时读者可能已滑到卷界；目录补齐后允许继续滑动触发拼接。
              _viewportKey.currentState?.rearmSeams();
            }
            return volumes;
          },
          onError: (Object error, StackTrace stack) {
            if (_active(session)) _volumesLoad = null;
            Error.throwWithStackTrace(error, stack);
          },
        );
    _volumesLoad = loading;
    return loading;
  }

  Future<void> _loadVolumes(int session, String path) async {
    try {
      await _ensureVolumes(session, path);
    } catch (error, stack) {
      if (_active(session)) _volumesLoad = null;
      // A missing remote directory must not prevent cached text from opening.
      _warn(error, stack, 'volumes.load');
    }
  }

  void _stepOriginal(int direction) {
    final entry = _epubLayout?.adjacent(_target.entryIndex, direction);
    if (entry == null) return;
    _stepEpub(entry, direction);
  }

  void _onSliderValueChanged(double value) {
    _refresh(() => _sliderValue = value);
  }

  /// 滑杆落点：滑杆坐标是当前卷内的 item 下标，换算成卷栈里的绝对下标。
  void _jumpToLocalItem(int local) {
    final document = _document;
    if (document == null || document.itemCount == 0) return;
    final item = _currentItem(document);
    final absolute = item - document.localItemFor(item) + local;
    _jumpTo(document.anchorFor(absolute.clamp(0, document.itemCount - 1)));
  }

  void _jumpTo(NovelReaderAnchor anchor, {bool flushBeforeJump = true}) {
    final document = _document;
    if (document == null || document.itemCount == 0) return;
    final wasPaged = _paged;
    if (flushBeforeJump) unawaited(_flush());
    _clearHighlight();
    _refresh(() {
      _preserveLayoutLanding = false;
      final wasOriginal = _usesOriginalLayout;
      final window = _epubWindow;
      final entry = anchor.entryIndex;
      final layout = _epubLayout;
      final landing =
          _isOriginalEntry(entry, layout, _settings) && layout!.isFixed(entry)
          ? NovelReaderAnchor(entryIndex: entry, volumeId: anchor.volumeId)
          : anchor;
      _target = document._resolveAnchor(landing);
      _updateEpubWindow();
      if (wasOriginal ||
          _usesOriginalLayout ||
          !identical(window, _epubWindow)) {
        _location = null;
      }
      ++_jumpRevision;
      _sliderValue = null;
    });
    if (wasPaged != _paged) _updateVolumeIntercept();
  }

  NovelReaderAnchor _linkAnchor(NovelReaderTarget target, String volumeId) =>
      NovelReaderAnchor(
        entryIndex: target.entryIndex,
        paragraphIndex: target.paragraphIndex,
        volumeId: volumeId,
      );

  void _followLocalLink(NovelReaderTarget target) {
    if (_document == null) return;
    final origin = _currentAnchor;
    final destination = _linkAnchor(target, _currentVolumeId);
    if (_isSameAnchor(origin, destination)) return;
    if (_isSameAnchor(_linkOrigin, destination)) {
      _returnToLinkOrigin();
      return;
    }
    _linkOrigin ??= origin;
    _setToolbarVisible(false);
    _jumpTo(destination);
  }

  void _returnToLinkOrigin() {
    final origin = _linkOrigin;
    if (origin == null) return;
    _linkOrigin = null;
    _jumpTo(origin);
  }

  /// 与 [_adjacentVolume] 同一套判定，但以任意卷为起点：
  /// 在线入口的下载快照可能带有过期链接，目录就绪后按合并后的卷序导航。
  String? _adjacentVolumeOf(String volumeId, int direction) {
    final index = _volumes.indexWhere((item) => item.id == volumeId);
    final next = index + direction;
    final adjacent = index >= 0 && next >= 0 && next < _volumes.length
        ? _volumes[next].id
        : null;
    if (_source case DownloadFirstNovelReaderSource(
      preferLocalDirectory: false,
    ) when index >= 0) {
      return adjacent;
    }
    final volume = _volumeDetails[volumeId]?.volume;
    final linked = direction < 0 ? volume?.prev : volume?.next;
    if (linked != null && linked.isNotEmpty && linked != volumeId) {
      return linked;
    }
    return adjacent;
  }

  String? _adjacentVolume(int direction) =>
      _adjacentVolumeOf(_currentVolumeId, direction);

  bool _canStepVolume(int direction) =>
      !_loading && !_disposed && _adjacentVolume(direction) != null;

  /// 工具栏与翻页卷界都直接切换相邻卷，不做卷内章跳。
  /// 下一卷从首页开始，回翻上一卷落在末尾；卷内章节通过目录选择。
  void _stepVolume(int direction) {
    if (_loading || _disposed) return;
    final volume = _adjacentVolume(direction);
    if (volume == null) return;
    unawaited(
      _loadVolume(
        volume,
        anchor: NovelReaderAnchor(entryIndex: 0, volumeId: volume),
        lastEntry: direction < 0,
      ),
    );
  }

  bool get _hasCurrentVolumeIllustrations =>
      _currentVolumeDetail?.volume.contents.any((entry) => entry.isImage) ??
      false;

  /// 工具栏「插图」入口：直接打开当前卷插图，不关闭阅读页、不改进度。
  Future<void> _openIllustrations() async {
    final detail = _currentVolumeDetail;
    if (detail == null) return;
    final illustrations = detail.volume.contents
        .where((entry) => entry.isImage)
        .toList(growable: false);
    if (illustrations.isEmpty) return;
    await showDialog<void>(
      context: ReaderTheme.panelContextOf(context),
      useSafeArea: false,
      builder: (_) => ReaderTheme(
        child: NovelReaderIllustrations(
          volumeName: detail.volume.name,
          illustrations: illustrations,
          loadBytes: (url) =>
              _source.loadImageBytes(_pathWord, detail.volume.id, url),
          onClosed: _syncSystemUi,
        ),
      ),
    );
  }

  Future<void> _showContents() async {
    final session = _session;
    final current = _currentVolumeId;
    final toc = _currentVolumeDetail?.toc;
    final document = _document;
    if (toc != null && document != null) {
      final target = await showAppSheet<NovelReaderTarget>(
        context,
        title: AppLocalizations.of(context)!.novelReaderContents,
        child: NovelReaderEpubContents(
          items: toc,
          document: document,
          position: _currentAnchor,
        ),
      );
      if (!_active(session)) return;
      _syncSystemUi();
      if (target != null) {
        _linkOrigin = null;
        _setToolbarVisible(false);
        _jumpTo(_linkAnchor(target, current));
      }
      return;
    }
    if (_source is EpubNovelReaderSource) return;
    final selection = await showAppSheet<Object?>(
      context,
      title: AppLocalizations.of(context)!.novelReaderContents,
      closeButtonKey: const ValueKey('novel-toc-close'),
      child: NovelReaderContentsSheet(
        repository: _repository,
        source: _source,
        pathWord: _pathWord,
        volumeId: current,
        entryIndex: _location?.anchor.entryIndex ?? _target.entryIndex,
        detail: _accessDetail,
        volumes: _volumesReady ? _volumes : null,
        loadVolumes: () => _ensureVolumes(session, _pathWord),
        volumeDetails: _volumeDetails,
        onDetailLoaded: (detail) {
          if (_active(session)) _volumeDetails[detail.volume.id] = detail;
        },
      ),
    );
    if (!_active(session)) return;
    _syncSystemUi();
    if (selection == null) return;
    if (selection is NovelReaderCatalogExit) {
      await _exitToDetail();
      return;
    }
    if (selection case (final String volume, final int entry)) {
      final anchor = NovelReaderAnchor(entryIndex: entry, volumeId: volume);
      if (volume == current && _document != null) {
        _jumpTo(anchor);
      } else {
        await _loadVolume(volume, anchor: anchor);
      }
    }
  }

  /// 「总目录」出口：目录抽屉的悬浮按钮统一收口到这里。
  /// 正常入口下详情页在栈底，pop 即可；无详情页直入时 pop 只会落回来源
  /// 列表页，不符「总目录」语义，改为原地替换成详情页（与漫画阅读器的
  /// _exitToCatalog 同一套规则）。
  Future<void> _exitToDetail() async {
    await _flush();
    if (!mounted) return;
    if (!widget.noDetailBelow) {
      await Navigator.of(context).maybePop();
      return;
    }
    // 替换路由不会触发 PopScope，必须在目标页面开始布局前恢复。
    _systemUi.restore();
    // pushReplacementNamed 返回 void：路由替换同步生效，无需 await。
    context.pushReplacementNamed(
      AppRoutes.novelDetail,
      pathParameters: {'pathWord': _pathWord},
    );
  }
}
