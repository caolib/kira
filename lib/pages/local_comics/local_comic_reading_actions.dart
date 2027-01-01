part of '../local_comics_page.dart';

extension _LocalComicReadingActions on _LocalComicDetailPageState {
  bool get _isLastBrowseComplete {
    if (_lastBrowseTotalPage <= 0) return false;
    final unreadThreshold = _lastBrowseTotalPage <= 1
        ? 1
        : _lastBrowseTotalPage - 1;
    return _lastBrowsePage >= unreadThreshold;
  }

  /// 在已下载章节中查找当前章节的下一章，未找到返回 null
  DownloadedChapterSummary? _findNextDownloadedChapter(
    List<DownloadedChapterSummary> chapters,
  ) {
    if (_lastBrowseId == null) return null;
    final index = chapters.indexWhere(
      (item) => item.chapterUuid == _lastBrowseId,
    );
    if (index < 0 || index + 1 >= chapters.length) return null;
    return chapters[index + 1];
  }

  Widget _buildReadingActions(
    Comic comic,
    String selectedGroup,
    DownloadedChapterSummary? nextChapter,
  ) {
    return Positioned(
      right: 16,
      bottom: 16,
      child: Wrap(
        spacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.end,
        children: [
          if (nextChapter != null && _isLastBrowseComplete)
            FabFrame(
              child: FloatingActionButton.extended(
                heroTag: 'local_next_chapter',
                onPressed: () => context
                    .pushNamed(
                      AppRoutes.reader,
                      pathParameters: {
                        'pathWord': widget.pathWord,
                        'chapterUuid': nextChapter.chapterUuid,
                      },
                      extra: ReaderExtra(
                        comicName: comic.name,
                        group: selectedGroup,
                        chapterName: nextChapter.chapterName,
                      ),
                    )
                    .then((_) => _reloadHistoryAfterReading()),
                icon: const Icon(AppGlyph.next, size: 20),
                label: Text(
                  comicChapterLabel(nextChapter.chapterName),
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ),
          FabFrame(
            child: FloatingActionButton.extended(
              heroTag: 'local_continue_reading',
              onPressed: () => context
                  .pushNamed(
                    AppRoutes.reader,
                    pathParameters: {
                      'pathWord': widget.pathWord,
                      'chapterUuid': _lastBrowseId!,
                    },
                    extra: ReaderExtra(
                      comicName: comic.name,
                      group: selectedGroup,
                      chapterName: _lastBrowseName ?? '',
                      initialPage: _lastBrowsePage,
                    ),
                  )
                  .then((_) => _reloadHistoryAfterReading()),
              icon: const Icon(AppGlyph.play, size: 20),
              label: Text(
                comicContinueReadingLabel(
                  _lastBrowseName,
                  page: _lastBrowsePage,
                  totalPages: _lastBrowseTotalPage,
                ),
                style: const TextStyle(fontSize: 13),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
