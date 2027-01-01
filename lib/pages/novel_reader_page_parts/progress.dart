part of '../novel_reader_page.dart';

extension on NovelTextDocument {
  /// 重排、拼卷或跳转后按源段落重新定位，保留段落相对视口的偏移。
  NovelReaderAnchor _resolveAnchor(NovelReaderAnchor anchor) =>
      anchorFor(itemFor(anchor), alignment: anchor.alignment);
}

extension _NovelReaderProgressPart on _NovelReaderPageState {
  /// 当前生效视图的位置快照；恢复中返回 null（由调用方回退到上次快照）。
  NovelReaderLocation? get _viewerLocation => _usesOriginalLayout
      ? _location
      : _fullLocation(
          _paged
              ? _pageViewKey.currentState?.currentLocation
              : _viewportKey.currentState?.currentLocation,
        );

  NovelReaderAnchor get _currentAnchor =>
      (_viewerLocation ?? _location)?.anchor ?? _target;

  /// 工具栏和听书使用已记录的位置，首次定位前才按目标锚点查找。
  int _currentItem(NovelTextDocument document) =>
      (_location?.itemIndex ?? document.itemFor(_target)).clamp(
        0,
        math.max(0, document.itemCount - 1),
      );

  /// 当前正在读的卷。连续阅读跨过接缝后正文属于下一卷，工具栏、
  /// 书签、目录与上/下一卷都要跟着它走。锚点自带卷 id 时直接采信，
  /// 避免回收旧卷后 item 下标短暂错位。
  String get _currentVolumeId {
    final located = (_viewerLocation ?? _location)?.anchor.volumeId ?? '';
    if (located.isNotEmpty) return located;
    final document = _document;
    if (document == null || document.itemCount == 0) return _volumeId;
    final volumeId = document.volumeIdForItem(_currentItem(document));
    return volumeId.isEmpty ? _volumeId : volumeId;
  }

  /// Current volume metadata, including volumes stitched in by continuous
  /// reading. Falls back to the entry detail before the first load completes.
  NovelVolumeDetail? get _currentVolumeDetail {
    final volumeId = _currentVolumeId;
    return _volumeDetails[volumeId] ??
        (_accessDetail?.volume.id == volumeId ? _accessDetail : null);
  }

  /// 高亮锚点与某段落是否同一位置（连续阅读下卷 id 也参与判定）。
  bool _isSameAnchor(NovelReaderAnchor? a, NovelReaderAnchor b) =>
      a != null &&
      a.entryIndex == b.entryIndex &&
      a.paragraphIndex == b.paragraphIndex &&
      (a.volumeId.isEmpty || b.volumeId.isEmpty || a.volumeId == b.volumeId);

  /// 进度按「当前正在读的卷」记录。连续阅读跨过接缝后，卷元数据跟着
  /// 段落所属卷走，进度条与恢复定位始终对应同一卷。
  NovelReadingProgress _progressAt(
    NovelReaderLocation location,
    DateTime updatedAt,
  ) {
    final document = _document!;
    final volumeId = document.volumeIdForItem(location.itemIndex);
    final content = _stackContents[volumeId] ?? _content!;
    final detail = content.detail;
    final book = detail.book;
    final volume = detail.volume;
    return NovelReadingProgress(
      pathWord: _pathWord,
      name: book.name.isEmpty ? _fallbackName : book.name,
      cover: book.cover.isEmpty ? _fallbackCover : book.cover,
      volumeId: volume.id.isEmpty ? _volumeId : volume.id,
      volumeName: volume.name,
      chapterName: detail.toc == null
          ? document.paragraphAt(location.itemIndex).entry.name
          : epubChapterName(
              detail,
              entryIndex: location.anchor.entryIndex,
              paragraphIndex: location.anchor.paragraphIndex,
            ),
      entryIndex: location.anchor.entryIndex,
      paragraphIndex: location.anchor.paragraphIndex,
      paragraphAlignment: location.anchor.alignment,
      progress: location.progress,
      txtAddr: volume.txtAddr,
      updatedAt: updatedAt,
    );
  }

  void _recordLocation(
    NovelReaderLocation location, {
    bool rebuild = true,
    bool debounce = true,
    bool releaseLanding = false,
  }) {
    final content = _content;
    final document = _document;
    if (_disposed || content == null || document == null || _loading) return;
    final previous = _location;
    final released = releaseLanding && _preserveLayoutLanding;
    if (released) _preserveLayoutLanding = false;
    _location = location;
    // 连续阅读时 entryIndex 会跨卷重复，卷 id 必须一起比较。
    final changed =
        previous == null ||
        previous.anchor.entryIndex != location.anchor.entryIndex ||
        previous.anchor.paragraphIndex != location.anchor.paragraphIndex ||
        previous.anchor.volumeId != location.anchor.volumeId ||
        (previous.anchor.alignment - location.anchor.alignment).abs() >
            0.0001 ||
        (_usesOriginalLayout && previous.progress != location.progress);
    if (!changed && !released) return;
    if (!_preserveLayoutLanding) {
      final now = DateTime.now();
      _lastTimestamp = now.isAfter(_lastTimestamp)
          ? now
          : _lastTimestamp.add(const Duration(microseconds: 1));
      _pendingProgress = _progressAt(location, _lastTimestamp);
      if (debounce) {
        _saveTimer?.cancel();
        _saveTimer = Timer(
          const Duration(milliseconds: 350),
          () => unawaited(_flush(flushStats: false)),
        );
      }
    }
    if (rebuild &&
        mounted &&
        (previous == null ||
            previous.itemIndex != location.itemIndex ||
            (previous.progress * 100).round() !=
                (location.progress * 100).round())) {
      ++_locationRevision.value;
    }
  }

  void _releaseLayoutLanding() {
    if (!_preserveLayoutLanding) return;
    final current = _viewerLocation ?? _location;
    if (current != null) {
      _recordLocation(current, releaseLanding: true);
    } else {
      _preserveLayoutLanding = false;
    }
  }
}
