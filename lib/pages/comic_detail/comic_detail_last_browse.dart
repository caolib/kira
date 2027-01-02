part of '../comic_detail_page.dart';

extension _ComicDetailLastBrowse on _ComicDetailPageState {
  bool get _isLastBrowseComplete {
    if (_lastBrowseTotalPage <= 0) return false;
    return _lastBrowsePage / _lastBrowseTotalPage >= 0.8;
  }

  bool get _canShowLastBrowseAction {
    if (_lastBrowseId == null || !_hasCurrentChapterList) return false;
    return _usingLocalHistory || _selectedGroup == ReadingHistory.defaultGroup;
  }

  int? get _lastBrowseReaderChapterListPage {
    final recordedPage = _lastBrowseChapterListPage;
    if (recordedPage != null) return recordedPage;
    return _chapterByUuid(_lastBrowseId) != null ? _chapterPage : null;
  }

  String _nextChapterLabel(String name) => name.isEmpty
      ? AppLocalizations.of(context)!.readerTapActionNextChapter
      : comicChapterLabel(name);

  Future<void> _syncNextBrowseChapter({required bool cacheOnly}) async {
    if (!mounted || !_hasCurrentChapterList) return;

    // 切组再切回时分组和 UUID 都可能相同，预取只能更新它所属的那次目录。
    final request = ++_nextBrowseRequest;
    final nextUuid = _isLastBrowseComplete
        ? _chapterByUuid(_lastBrowseId)?.next
        : null;
    var nextChapter = _chapterByUuid(nextUuid);
    var nextPage = _chapterPage;
    if (nextUuid != null &&
        nextUuid.isNotEmpty &&
        nextChapter == null &&
        nextPage + 1 < _totalPages) {
      nextPage++;
      try {
        final result = await _repo
            .chapters(_selectedGroup)
            .load(
              nextPage,
              isCurrent: () => mounted && request == _nextBrowseRequest,
              cacheOnly: cacheOnly,
            );
        if (!mounted || request != _nextBrowseRequest) return;
        if (result == null) {
          // 有明确的下一话 ID 时无需为按钮标题额外拉取末页。
          nextChapter = Chapter(
            uuid: nextUuid,
            index: nextPage * ComicChapterPages.pageSize,
            name: '',
          );
        } else {
          for (final chapter in result.list) {
            if (chapter.uuid == nextUuid) {
              nextChapter = chapter;
              break;
            }
          }
        }
      } catch (e, stack) {
        unawaited(
          AppLogger.instance.recordWarning(
            e,
            stackTrace: stack,
            source: 'comic_detail.next_browse_chapter',
          ),
        );
        if (!mounted || request != _nextBrowseRequest) return;
      }
    }
    if (nextChapter == null && _nextBrowseChapter == null) return;
    _setState(() {
      _nextBrowseChapter = nextChapter;
      _nextBrowseChapterListPage = nextChapter == null ? null : nextPage;
    });
  }
}
