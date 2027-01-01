import 'package:flutter_test/flutter_test.dart';
import 'package:kira/utils/comic_download_queue.dart';

class _Entry implements ComicQueueEntry {
  const _Entry(this.key, [this.notBefore]);

  @override
  final String key;
  @override
  final DateTime? notBefore;
}

void main() {
  final now = DateTime.utc(2026);
  final soon = now.add(const Duration(microseconds: 1));
  final later = now.add(const Duration(seconds: 5));

  ({_Entry? next, DateTime? retryAt}) select(Iterable<_Entry> queue) =>
      selectComicChapter(
        queue,
        activeKeys: const {'active'},
        pausedKeys: const {'paused'},
        now: now,
      );

  test('到期当刻即可领取原任务，不再扫描后面的章节或安排退避', () {
    final ready = _Entry('ready', now);
    Iterable<_Entry> queue() sync* {
      yield const _Entry('active');
      yield const _Entry('paused');
      yield _Entry('early', soon);
      yield ready;
      fail('选中就绪任务后不应继续遍历');
    }

    final (:next, :retryAt) = select(queue());
    expect(next, same(ready));
    expect(retryAt, isNull);
  });

  test('只从可领取的任务中取最早重试时间', () {
    final result = select([
      _Entry('late', later),
      _Entry('paused', soon),
      _Entry('active', soon),
      _Entry('first', now.add(const Duration(seconds: 2))),
      _Entry('last', now.add(const Duration(seconds: 3))),
    ]);
    expect(result.next, isNull);
    expect(result.retryAt, now.add(const Duration(seconds: 2)));
  });

  test('队列为空或只剩暂停和在飞章节时等待显式唤醒', () {
    expect(select(const []), (next: null, retryAt: null));
    expect(select([_Entry('active', soon), _Entry('paused', later)]), (
      next: null,
      retryAt: null,
    ));
  });
}
