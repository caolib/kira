part of '../download_manager.dart';

extension DownloadManagerQueueRunnerPart on DownloadManager {
  /// 队列主循环：启动全局图片 worker 池与章节流水线调度，直到队列排空。
  Future<void> _processQueue() async {
    if (_processing) return;
    _processing = true;
    _batchSucceeded = 0;
    _batchRunFailures = [];

    try {
      _schedulerDone = false;
      final workers = List.generate(
        _imageDownloadConcurrency,
        (_) => _imageWorker(),
      );
      await _runChapterScheduler();
      _schedulerDone = true;
      _wakeImageWorkers();
      await Future.wait(workers);

      if (_batchRunFailures.isNotEmpty) {
        final failures = List<_BatchChapterFailure>.of(_batchRunFailures);
        _batchFailures = failures;
        _lastBatchSummary = DownloadBatchSummary(
          succeeded: _batchSucceeded,
          finishedAt: DateTime.now(),
          failures: [
            for (final failure in failures)
              DownloadBatchFailure(
                pathWord: failure.task.pathWord,
                chapterUuid: failure.task.chapter.uuid,
                chapterName: failure.task.chapter.name,
                comicName: failure.comicName,
                cover: failure.cover,
                isRetry: failure.task.isRetry,
              ),
          ],
        );
      }
      _batchRunFailures = [];
      await _persistQueueState();
    } finally {
      _processing = false;
      _notifyListeners();
      // 新任务可能在 scheduler/worker 收尾窗口内入队；启动一个新的处理器，
      // 避免入队调用恰好撞上旧处理器仍标记为 busy 而被吞掉。
      _ensureProcessing();
    }
  }

  /// 章节流水线调度：维持最多 [_maxChaptersInFlight] 个在飞章节。
  /// 任务在下载期间保留在队列中供 UI 展示；全局或单独暂停的章节不会被领取。
  Future<void> _runChapterScheduler() async {
    while (_queue.isNotEmpty || _runs.isNotEmpty) {
      _DownloadTask? next;
      DateTime? retryAt;
      // 领取与退避共用一次扫描。全局暂停或没有空位时只等显式唤醒。
      if (!_paused &&
          _activeKeys.length < DownloadManager._maxChaptersInFlight) {
        final now = DateTime.now();
        for (final task in _queue) {
          final key = _taskKey(task.pathWord, task.chapter.uuid);
          if (_activeKeys.contains(key) || _pausedTaskKeys.contains(key)) {
            continue;
          }
          final deadline = task.notBefore;
          if (deadline == null || !deadline.isAfter(now)) {
            next = task;
            break;
          }
          if (retryAt == null || deadline.isBefore(retryAt)) {
            retryAt = deadline;
          }
        }
      }

      if (next != null) {
        final key = _taskKey(next.pathWord, next.chapter.uuid);
        _activeKeys.add(key);
        if (_runs.containsKey(key)) {
          // 暂停期间已保留详情和剩余页，重新取得名额即可续传。
          _notifyListeners();
          _wakeImageWorkers();
        } else {
          _cancelledTaskKeys.remove(key);
          final run = _ChapterRun(task: next, key: key);
          _runs[key] = run;
          _notifyListeners();
          unawaited(_startChapter(run));
        }
        continue;
      }

      final wake = _schedulerWake = Completer<void>();
      final timer = retryAt == null
          ? null
          : Timer(retryAt.difference(DateTime.now()), _signalScheduler);
      await wake.future;
      timer?.cancel();
    }
  }

  void _signalScheduler() {
    _schedulerWake?.complete();
    _schedulerWake = null;
  }

  // 暂停可能发生在准备中、等待 worker 时或请求途中。只让出执行名额，
  // 不结束 run；恢复仍须经过调度器，不能绕过章节并发上限。
  bool _releasePausedSlot(_ChapterRun run) {
    if (!run.canYieldSlot || !_pausedTaskKeys.contains(run.key)) return false;
    if (!_activeKeys.remove(run.key)) return false;
    _signalScheduler();
    return true;
  }

  void _reportProgress(_ChapterRun run) {
    _activeProgress[run.key] = ChapterDownloadProgress(
      completed: run.completed,
      total: run.total,
      failed: run.failed,
    );
    _releasePausedSlot(run);
    _notifyListeners();
  }

  /// 启动单个在飞章节：拉取详情 → 准备目录/复用已下载页 →
  /// 准备待下载页。详情或准备阶段失败转入失败路径。
  Future<void> _startChapter(_ChapterRun run) async {
    final task = run.task;
    try {
      if (_isCancelledRun(run)) {
        run.cancelled = true;
        return;
      }
      final detail = _chapterDetailLoader == null
          ? await _api.manga.getChapterDetail(task.pathWord, task.chapter.uuid)
          : await _chapterDetailLoader(task.pathWord, task.chapter.uuid);
      if (_isCancelledRun(run)) return;
      if (detail.contents.isEmpty) {
        throw const HttpException('Chapter has no images');
      }
      run.detail = detail;
      run.total = detail.contents.length;
      run.result = List<String?>.filled(run.total, null);

      final chapterDir = _chapterDirectory(task.pathWord, task.chapter.uuid);
      // 重试时保留已下载的文件，仅补全失败页；全新下载则清空目录。
      if (!task.isRetry) {
        await _resetDirectory(chapterDir);
      }
      if (_isCancelledRun(run)) return;

      // 复用已下载页的本地路径，避免重复下载成功页（重试或崩溃恢复）。
      final existing = await _loadExistingPaths(
        task.pathWord,
        task.chapter.uuid,
        run.total,
      );
      if (_isCancelledRun(run)) return;

      for (var i = 0; i < run.total; i++) {
        final existingPath = existing[i];
        if (existingPath != null && existingPath.isNotEmpty) {
          run.result[i] = existingPath;
          run.completed++;
        } else {
          run.pendingImages.add(
            _ImageJob(run: run, index: i, url: detail.contents[i]),
          );
        }
      }
      run.remaining = run.pendingImages.length;
      run.imageJobsDispatched = true;
      _reportProgress(run);
      if (_isCancelledRun(run)) return;
      if (run.remaining == 0) {
        await _finalizeChapter(run);
      } else if (_activeKeys.contains(run.key)) {
        _wakeImageWorkers();
      }
    } catch (e, st) {
      if (_isCancelledRun(run)) {
        _completeCancelledRun(run);
      } else {
        await _handleChapterFailure(run, e, st);
      }
    } finally {
      // 详情/准备阶段可能在取消后才返回，确保没有 image job 时也能释放 run。
      if (_isCancelledRun(run) && !run.imageJobsDispatched && !run.finalizing) {
        _completeCancelledRun(run);
      }
    }
  }

  Future<({List<ChapterComment> list, int total})> _prepareComments(
    _ChapterRun run,
  ) async {
    final task = run.task;
    if (!task.isRetry && _downloadCommentsEnabled) {
      run.loadingComments = true;
      try {
        return await _downloadComments(task.chapter.uuid);
      } catch (e, st) {
        // 评论失败不影响图片，降级为已有评论或空评论。
        unawaited(
          AppLogger.instance.recordWarning(
            'Download chapter comments failed: ${task.chapter.uuid}: $e',
            stackTrace: st,
          ),
        );
      } finally {
        run.loadingComments = false;
        if (_releasePausedSlot(run)) _notifyListeners();
      }
    }
    return _loadExistingComments(task.pathWord, task.chapter.uuid);
  }

  /// 章节收尾：等评论结果（失败降级）、写 chapter.json 与 manifest。
  /// 全部页成功则记成功；写盘失败转入失败路径。任务被删除（取消）时
  /// 跳过保存，由删除流程清理文件。
  Future<void> _finalizeChapter(_ChapterRun run) async {
    final task = run.task;
    if (run.terminated || run.finalizing) return;
    run.finalizing = true;
    try {
      if (_isCancelledRun(run)) return;
      final comments = await (run.commentsFuture ??= _prepareComments(run));
      if (_isCancelledRun(run)) return;

      // 处理结果：失败页记为空串，收集失败索引。
      final failedIndices = <int>[];
      final completedPaths = List<String>.filled(run.total, '');
      for (var i = 0; i < run.total; i++) {
        final path = run.result[i];
        if (path == null) {
          failedIndices.add(i);
        } else {
          completedPaths[i] = path;
        }
      }

      final localDetail = run.detail!.copyWith(
        contents: completedPaths,
        isDownloaded: true,
        comments: comments.list,
        commentTotal: comments.total,
      );
      await _writeChapterMetadata(
        task.pathWord,
        task.chapter.uuid,
        localDetail,
      );
      if (_isCancelledRun(run)) return;

      _manifest.putIfAbsent(task.pathWord, () => {});
      _manifest[task.pathWord]![task.chapter.uuid] = DownloadedChapterSummary(
        chapterUuid: task.chapter.uuid,
        chapterName: task.chapter.name,
        chapterGroup: task.group,
        chapterIndex: task.chapter.index,
        chapterOrder: task.chapter.ordered,
        pageCount: completedPaths.length,
        savedAt: DateTime.now(),
        failedIndices: failedIndices,
      );
      await _persistManifest();
      if (_isCancelledRun(run)) return;
      await _touchLocalComic(task.pathWord);
      if (_isCancelledRun(run)) return;
      // 注意：部分图片失败不抛错，章节以 partial 状态持久化，用户可重试补全。

      _queue.remove(task);
      _queuedKeys.remove(run.key);
      _batchSucceeded++;
      await _persistQueueState();
    } catch (e, st) {
      if (_isCancelledRun(run)) {
        _completeCancelledRun(run);
      } else {
        await _handleChapterFailure(run, e, st);
      }
    } finally {
      run.finalizing = false;
      if (_isCancelledRun(run)) {
        _completeCancelledRun(run);
      } else {
        _completeRun(run);
      }
    }
  }

  /// 整章失败处理：尝试次数未耗尽则带退避重新入队（排到队尾，先放行
  /// 后续章节）；耗尽后全新下载清理目录、记入批次失败。任务被删除
  /// （取消）时直接退出，由删除流程清理文件。
  Future<void> _handleChapterFailure(
    _ChapterRun run,
    Object error,
    StackTrace st,
  ) async {
    if (_isCancelledRun(run)) {
      _completeCancelledRun(run);
      return;
    }

    unawaited(
      AppLogger.instance.recordWarning(
        'Download chapter failed (attempt ${run.task.attempt}): '
        '${run.task.pathWord}/${run.task.chapter.uuid}: $error',
        stackTrace: st,
      ),
    );

    _queue.remove(run.task);
    _notifyListeners();

    var requeued = false;
    try {
      if (run.task.attempt < DownloadManager._chapterMaxAttempts) {
        final retryAt = DateTime.now().add(
          DownloadManager.chapterRetryDelay(run.task.attempt),
        );
        if (_isCancelledRun(run)) return;
        _queue.add(run.task.copyWithRetry(retryAt));
        _queuedKeys.add(run.key);
        requeued = true;
        _notifyListeners();
      } else {
        // 手动补全(isRetry)失败保留 partial 记录，全新下载失败才清理。
        if (!run.task.isRetry) {
          await _removeDownloadedChapter(
            run.task.pathWord,
            run.task.chapter.uuid,
            deleteFiles: true,
          );
        }
        if (_isCancelledRun(run)) return;
        final info = getLocalComicInfo(run.task.pathWord);
        _batchRunFailures.add(
          _BatchChapterFailure(
            task: run.task,
            comicName: info?.comic.name ?? run.task.pathWord,
            cover: info?.comic.cover,
          ),
        );
      }
      await _persistQueueState();
    } finally {
      if (_isCancelledRun(run)) {
        _completeCancelledRun(run);
      } else {
        if (!requeued) _queuedKeys.remove(run.key);
        _completeRun(run);
      }
    }
  }
}
