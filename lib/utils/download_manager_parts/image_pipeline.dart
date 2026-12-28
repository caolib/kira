part of '../download_manager.dart';

extension DownloadManagerImagePipelinePart on DownloadManager {
  /// 全局图片 worker：跨章节领取页任务；队列排空且调度器收尾后退出。
  /// 暂停（全局或所属章节）的任务留在队列中，恢复后继续。
  Future<void> _imageWorker() async {
    while (true) {
      final job = _nextImageJob();
      if (job != null) {
        try {
          await _processImageJob(job);
        } catch (e, st) {
          if (_isCancelledRun(job.run)) {
            _completeCancelledRun(job.run);
          } else {
            await _handleChapterFailure(job.run, e, st);
          }
        }
        continue;
      }
      if (_schedulerDone) return;
      // 队列无可领取任务（已排空、全局暂停或章节暂停）：等待唤醒。
      final wake = _jobWake ??= Completer<void>();
      await wake.future;
      continue;
    }
  }

  /// 取出下一个可领取的页任务；全局暂停或所属章节被暂停时返回 null。
  _ImageJob? _nextImageJob() {
    if (_paused) return null;
    for (final key in _activeKeys) {
      if (_pausedTaskKeys.contains(key)) continue;
      final jobs = _runs[key]!.pendingImages;
      if (jobs.isNotEmpty) return jobs.removeFirst();
    }
    return null;
  }

  void _wakeImageWorkers() {
    final wake = _jobWake;
    if (wake != null && !wake.isCompleted) wake.complete();
    _jobWake = null;
  }

  /// 处理单个页任务：下载并记录结果与进度；章节最后一页完成时触发收尾。
  /// 任务被删除（取消）时跳过收尾，由删除流程清理文件。
  Future<void> _processImageJob(_ImageJob job) async {
    final run = job.run;
    if (_isCancelledRun(run)) {
      run.cancelled = true;
      run.remaining--;
      if (run.remaining <= 0 && !run.finalizing) _completeCancelledRun(run);
      return;
    }
    // 首次领取图片时并行拉取评论；详情加载中暂停的章节不再发起新请求。
    run.commentsFuture ??= _prepareComments(run);
    String? path;
    try {
      final file = await _downloadImage(
        job.url,
        _chapterDirectory(run.task.pathWord, run.task.chapter.uuid),
        job.index + 1,
      );
      path = file.path;
      run.completed++;
    } catch (e, st) {
      // 单张失败不中断整章；记为 null，由收尾阶段收集为 failedIndices。
      run.failed++;
      unawaited(
        AppLogger.instance.recordWarning(
          'Image #${job.index} download failed: $e',
          stackTrace: st,
        ),
      );
    }
    if (_isCancelledRun(run)) {
      run.cancelled = true;
      run.remaining--;
      if (run.remaining <= 0 && !run.finalizing) _completeCancelledRun(run);
      return;
    }
    run.result[job.index] = path;
    run.remaining--;
    _reportProgress(run);
    if (run.remaining <= 0) {
      await _finalizeChapter(run);
    }
  }
}
