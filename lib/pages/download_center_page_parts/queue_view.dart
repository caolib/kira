part of '../download_center_page.dart';

class _UnifiedDownloadQueueView extends StatefulWidget {
  const _UnifiedDownloadQueueView({
    required this.comicDownloads,
    required this.novelDownloads,
  });

  final DownloadManager comicDownloads;
  final NovelDownloadManager novelDownloads;

  @override
  State<_UnifiedDownloadQueueView> createState() =>
      _UnifiedDownloadQueueViewState();
}

class _UnifiedDownloadQueueViewState extends State<_UnifiedDownloadQueueView>
    with AutomaticKeepAliveClientMixin {
  _QueueFilter _filter = _QueueFilter.all;
  final _selected = <Object>{};
  bool _deleting = false;

  @override
  bool get wantKeepAlive => _deleting;

  @override
  void initState() {
    super.initState();
    widget.comicDownloads.addListener(_changed);
    widget.novelDownloads.addListener(_changed);
  }

  @override
  void dispose() {
    widget.comicDownloads.removeListener(_changed);
    widget.novelDownloads.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {
      if (_selected.isNotEmpty) _selected.retainAll(_visibleKeys);
    });
  }

  // 小说任务原地更新，漫画进度则每次生成新快照；只跟踪同一次入队。
  Set<Object> get _visibleKeys => {
    ..._novelTasks,
    for (final task in _comicTasks) task.queueIdentity,
  };

  bool get _isSelecting => _selected.isNotEmpty;

  List<NovelDownloadTask> get _selectedNovelTasks =>
      List.unmodifiable(_novelTasks.where(_selected.contains));

  List<ComicDownloadTaskInfo> get _selectedComicTasks => List.unmodifiable(
    _comicTasks.where((task) => _selected.contains(task.queueIdentity)),
  );

  List<NovelDownloadTask> get _novelTasks => switch (_filter) {
    _QueueFilter.all => widget.novelDownloads.tasks,
    _QueueFilter.downloading =>
      widget.novelDownloads.tasks
          .where((task) => task.status == NovelDownloadStatus.downloading)
          .toList(),
    _QueueFilter.paused =>
      widget.novelDownloads.tasks
          .where((task) => task.status == NovelDownloadStatus.paused)
          .toList(),
  };

  List<ComicDownloadTaskInfo> get _comicTasks => switch (_filter) {
    _QueueFilter.all => widget.comicDownloads.tasks,
    _QueueFilter.downloading =>
      widget.comicDownloads.tasks
          .where((task) => task.status == ComicDownloadTaskStatus.downloading)
          .toList(),
    _QueueFilter.paused =>
      widget.comicDownloads.tasks
          .where((task) => task.status == ComicDownloadTaskStatus.paused)
          .toList(),
  };

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final l10n = AppLocalizations.of(context)!;
    final comicTasks = _comicTasks;
    final novelTasks = _novelTasks;
    final allTotal =
        widget.comicDownloads.tasks.length + widget.novelDownloads.tasks.length;
    final total = comicTasks.length + novelTasks.length;
    return Column(
      children: [
        _filterBar(context, l10n),
        if (_isSelecting) _selectionBar(context, l10n),
        Expanded(
          child: allTotal == 0
              ? _empty(context, l10n)
              : total == 0
              ? Center(child: Text(l10n.noContent))
              : ListView.separated(
                  padding: EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.xs,
                    AppSpacing.lg,
                    88 + MediaQuery.paddingOf(context).bottom,
                  ),
                  itemCount: total,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.sm),
                  itemBuilder: (context, index) {
                    if (index < comicTasks.length) {
                      final task = comicTasks[index];
                      return _ComicQueueTaskCard(
                        task: task,
                        selected: _selected.contains(task.queueIdentity),
                        selecting: _isSelecting,
                        onToggleSelect: () =>
                            _toggleSelection(task.queueIdentity),
                        onTogglePause: _deleting || widget.comicDownloads.paused
                            ? null
                            : () => _toggleComicPause(task),
                        onDelete: () => unawaited(_delete(comics: [task])),
                      );
                    }
                    final task = novelTasks[index - comicTasks.length];
                    return _NovelQueueTaskCard(
                      task: task,
                      selected: _selected.contains(task),
                      selecting: _isSelecting,
                      onToggleSelect: () => _toggleSelection(task),
                      onTogglePause: _deleting || widget.novelDownloads.paused
                          ? null
                          : () => _toggleNovelPause(task),
                      onRetry: () {
                        if (!_deleting) {
                          unawaited(
                            widget.novelDownloads.retry(
                              task.pathWord,
                              task.volumeId,
                            ),
                          );
                        }
                      },
                      onDelete: () => unawaited(_delete(novels: [task])),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _empty(BuildContext context, AppLocalizations l10n) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(AppGlyph.downloadDone, size: 56, color: cs.onSurfaceVariant),
          const SizedBox(height: AppSpacing.md),
          Text(
            l10n.downloadQueueEmpty,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(l10n.downloadQueueEmptyComicHint),
        ],
      ),
    );
  }

  Widget _filterBar(BuildContext context, AppLocalizations l10n) {
    final all =
        widget.comicDownloads.tasks.length + widget.novelDownloads.tasks.length;
    final downloading =
        widget.comicDownloads.tasks
            .where((task) => task.status == ComicDownloadTaskStatus.downloading)
            .length +
        widget.novelDownloads.tasks
            .where((task) => task.status == NovelDownloadStatus.downloading)
            .length;
    final paused =
        widget.comicDownloads.tasks
            .where((task) => task.status == ComicDownloadTaskStatus.paused)
            .length +
        widget.novelDownloads.tasks
            .where((task) => task.status == NovelDownloadStatus.paused)
            .length;

    final allPaused = _allDownloadsPaused;
    final hasVisibleTasks = _comicTasks.isNotEmpty || _novelTasks.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: SelectTile<_QueueFilter>(
                arrowIcon: AppGlyph.expand,
                checkIcon: AppGlyph.check,
                key: const ValueKey('download_queue_filter'),
                value: _filter,
                items: [
                  SelectItem(
                    _QueueFilter.all,
                    '${l10n.downloadQueueFilterAll} $all',
                  ),
                  SelectItem(
                    _QueueFilter.downloading,
                    '${l10n.downloadQueueFilterDownloading} $downloading',
                  ),
                  SelectItem(
                    _QueueFilter.paused,
                    '${l10n.downloadQueueFilterPaused} $paused',
                  ),
                ],
                onChanged: (filter) {
                  if (_deleting || _filter == filter) return;
                  setState(() {
                    _filter = filter;
                    _selected.clear();
                  });
                },
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          TextButton(
            key: const ValueKey('download_queue_pause'),
            onPressed: _deleting || all == 0 ? null : _toggleDownloads,
            child: Text(
              all > 0 && allPaused
                  ? l10n.downloadQueueResume
                  : l10n.downloadQueuePause,
            ),
          ),
          TextButton(
            key: const ValueKey('download_queue_select_all'),
            onPressed: !_deleting && hasVisibleTasks ? _toggleSelectAll : null,
            child: Text(
              _allVisibleSelected
                  ? l10n.downloadQueueDeselectAll
                  : l10n.downloadQueueSelectAll,
            ),
          ),
        ],
      ),
    );
  }

  // 空队列不参与判断，避免另一类没有任务时遮蔽当前队列的暂停状态。
  bool get _allDownloadsPaused =>
      (widget.comicDownloads.tasks.isEmpty || widget.comicDownloads.paused) &&
      (widget.novelDownloads.tasks.isEmpty || widget.novelDownloads.paused);

  void _toggleDownloads() {
    if (_allDownloadsPaused) {
      widget.comicDownloads.resumeDownloads();
      unawaited(widget.novelDownloads.resumeDownloads());
    } else {
      widget.comicDownloads.pauseDownloads();
      unawaited(widget.novelDownloads.pauseDownloads());
    }
  }

  bool get _allVisibleSelected =>
      _selected.isNotEmpty && _selected.containsAll(_visibleKeys);

  void _toggleSelectAll() {
    final visible = _visibleKeys;
    setState(() {
      if (_selected.containsAll(visible)) {
        _selected.clear();
      } else {
        _selected.addAll(visible);
      }
    });
  }

  Widget _selectionBar(BuildContext context, AppLocalizations l10n) {
    final count = _selected.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.lg,
        AppSpacing.xs,
      ),
      child: Row(
        children: [
          Expanded(child: Text('${l10n.downloadQueueSelect}: $count')),
          IconButton(
            tooltip: l10n.downloadPauseButton,
            onPressed: _deleting ? null : _pauseSelected,
            icon: const Icon(AppGlyph.pauseRounded),
          ),
          IconButton(
            tooltip: l10n.downloadResumeButton,
            onPressed: _deleting ? null : _resumeSelected,
            icon: const Icon(AppGlyph.play),
          ),
          IconButton(
            tooltip: l10n.downloadQueueDeleteSelected,
            color: InkTheme.maybeOf(context)?.danger,
            onPressed: _deleting
                ? null
                : () => _delete(
                    novels: _selectedNovelTasks,
                    comics: _selectedComicTasks,
                    batch: true,
                  ),
            icon: const Icon(AppGlyph.delete),
          ),
          IconButton(
            tooltip: l10n.cancelButton,
            onPressed: _deleting ? null : () => setState(_selected.clear),
            icon: const Icon(AppGlyph.close),
          ),
        ],
      ),
    );
  }

  void _toggleComicPause(ComicDownloadTaskInfo task) {
    if (widget.comicDownloads.isChapterPaused(
      task.pathWord,
      task.chapterUuid,
    )) {
      widget.comicDownloads.resumeChapter(task.pathWord, task.chapterUuid);
    } else {
      widget.comicDownloads.pauseChapter(task.pathWord, task.chapterUuid);
    }
  }

  void _toggleSelection(Object key) {
    if (_deleting) return;
    setState(() {
      if (!_selected.remove(key)) _selected.add(key);
    });
  }

  void _toggleNovelPause(NovelDownloadTask task) {
    if (task.status == NovelDownloadStatus.paused) {
      unawaited(
        widget.novelDownloads.resumeVolume(task.pathWord, task.volumeId),
      );
    } else {
      unawaited(
        widget.novelDownloads.pauseVolume(task.pathWord, task.volumeId),
      );
    }
  }

  Future<void> _pauseSelected() async {
    for (final task in _selectedNovelTasks) {
      await widget.novelDownloads.pauseVolume(task.pathWord, task.volumeId);
    }
    if (widget.comicDownloads.paused) return;
    widget.comicDownloads.pauseChapters([
      for (final task in _selectedComicTasks)
        (pathWord: task.pathWord, chapterUuid: task.chapterUuid),
    ]);
  }

  Future<void> _resumeSelected() async {
    for (final task in _selectedNovelTasks) {
      await widget.novelDownloads.resumeVolume(task.pathWord, task.volumeId);
    }
    if (widget.comicDownloads.paused) return;
    widget.comicDownloads.resumeChapters([
      for (final task in _selectedComicTasks)
        (pathWord: task.pathWord, chapterUuid: task.chapterUuid),
    ]);
  }

  Future<void> _delete({
    List<NovelDownloadTask> novels = const [],
    List<ComicDownloadTaskInfo> comics = const [],
    bool batch = false,
  }) async {
    final total = novels.length + comics.length;
    if (_deleting || total == 0) return;
    final l10n = AppLocalizations.of(context)!;
    final novelDownloads = widget.novelDownloads;
    final comicDownloads = widget.comicDownloads;
    setState(() => _deleting = true);
    updateKeepAlive();
    try {
      final String title;
      final String content;
      if (batch) {
        title = l10n.downloadQueueDeleteBatchTitle(total);
        content = l10n.downloadQueueDeleteSelectedConfirm;
      } else if (novels.isNotEmpty) {
        title = l10n.deleteButton;
        content = l10n.novelDownloadDeleteConfirm(novels.single.volumeName);
      } else {
        final task = comics.single;
        final count = await comicDownloads.downloadedFileCountOf(
          task.pathWord,
          task.chapterUuid,
        );
        if (!mounted) return;
        title = l10n.downloadQueueDeleteTitle;
        content = l10n.downloadQueueDeleteContent(task.chapterName, count);
      }
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(title),
          content: Text(content),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(l10n.cancelButton),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: InkTheme.maybeOf(dialogContext)?.dangerButtonStyle,
              child: Text(l10n.deleteButton),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;

      var removed = 0;
      final failed = <Object>{};
      final reasons = <String>{};
      Future<void> remove(Object key, Future<bool> Function() delete) async {
        try {
          // 删除期间只有管理器通知能缩小选择范围，不能扩大确认范围。
          if ((!batch || _selected.contains(key)) && await delete()) {
            removed++;
          } else {
            reasons.add(l10n.downloadQueueTaskChanged);
          }
        } catch (error, stack) {
          failed.add(key);
          reasons.add(
            novelErrorMessage(error, fallback: l10n.downloadDeleteFailed),
          );
          unawaited(
            AppLogger.instance.recordWarning(
              error,
              stackTrace: stack,
              source: 'download_queue.delete',
            ),
          );
        }
      }

      for (final task in novels) {
        await remove(task, () => novelDownloads.deleteQueueTask(task));
      }
      for (final task in comics) {
        await remove(
          task.queueIdentity,
          () => comicDownloads.deleteQueueTask(task),
        );
      }
      if (!mounted) return;
      if (batch) {
        _selected.clear();
        if (failed.isNotEmpty) {
          // 删除失败时管理器会暂停任务，不能让「下载中」筛选挡住重试入口。
          if (_filter != _QueueFilter.all &&
              !_visibleKeys.containsAll(failed)) {
            _filter = _QueueFilter.all;
          }
          _selected.addAll(failed.intersection(_visibleKeys));
        }
      }
      if (removed < total) {
        showToast(
          context,
          l10n.downloadQueueDeleteResult(
            removed,
            total - removed,
            reasons.join('；'),
          ),
          isError: true,
        );
      }
    } catch (error, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'download_queue.confirm_delete',
        ),
      );
      if (mounted) {
        showToast(
          context,
          novelErrorMessage(error, fallback: l10n.downloadDeleteFailed),
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _deleting = false);
        updateKeepAlive();
      }
    }
  }
}
