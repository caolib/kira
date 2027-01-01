/// 选章只读取任务键和退避期限，不复制队列或持有下载运行态。
abstract interface class ComicQueueEntry {
  String get key;
  DateTime? get notBefore;
}

/// 有空位时按队序领取首个就绪任务；均未就绪时才需等待最早的退避期限。
/// 已在飞或单独暂停的任务既不可领取，也不参与计算唤醒时间。
({T? next, DateTime? retryAt}) selectComicChapter<T extends ComicQueueEntry>(
  Iterable<T> queue, {
  required Set<String> activeKeys,
  required Set<String> pausedKeys,
  required DateTime now,
}) {
  DateTime? retryAt;
  for (final task in queue) {
    final key = task.key;
    if (activeKeys.contains(key) || pausedKeys.contains(key)) continue;
    final deadline = task.notBefore;
    if (deadline == null || !deadline.isAfter(now)) {
      return (next: task, retryAt: null);
    }
    if (retryAt == null || deadline.isBefore(retryAt)) {
      retryAt = deadline;
    }
  }
  return (next: null, retryAt: retryAt);
}
