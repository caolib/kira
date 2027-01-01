import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models/chapter.dart';
import 'package:kira/models/chapter_comment.dart';
import 'package:kira/models/comic.dart';
import 'package:kira/utils/download_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _waitUntil(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 3),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      throw TimeoutException('Condition was not met before the timeout');
    }
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
}

ChapterDetail _detail(String uuid, {int pages = 2}) => ChapterDetail(
  uuid: uuid,
  index: 1,
  name: uuid,
  contents: [for (var i = 0; i < pages; i++) 'https://image/$uuid/$i.jpg'],
);

Comic _comic() => Comic(name: 'Comic', pathWord: 'pw', cover: '');

List<Chapter> _chapters(int count) => [
  for (var i = 1; i <= count; i++) Chapter(uuid: 'ch$i', index: i, name: '$i'),
];

// 空转会饿死事件队列，普通 timeout 也无法执行。仅在暂停期间超过预算时
// 强制让出事件循环，确保回归时测试能报告失败而不是挂住整个进程。
Future<void> _checkResponsivePause(
  DownloadManager manager,
  Future<void> Function() exercise,
) async {
  var pausedMicrotasks = 0;
  const budget = 1000;
  runZoned(
    manager.resumeDownloads,
    zoneSpecification: ZoneSpecification(
      scheduleMicrotask: (self, parent, zone, task) {
        if (manager.paused && ++pausedMicrotasks > budget) {
          parent.createTimer(zone, Duration.zero, task);
        } else {
          parent.scheduleMicrotask(zone, task);
        }
      },
    ),
  );
  await exercise();
  manager.resumeDownloads();
  await _waitUntil(() => !manager.isBusy);
  expect(pausedMicrotasks, lessThanOrEqualTo(budget), reason: '全局暂停时调度器空转');
}

Future<File> _writeFakeImage(
  String imageUrl,
  Directory chapterDir,
  int index,
) async {
  await chapterDir.create(recursive: true);
  final file = File(
    '${chapterDir.path}${Platform.pathSeparator}${index.toString().padLeft(3, '0')}.jpg',
  );
  await file.writeAsString(imageUrl);
  return file;
}

void main() {
  final sep = Platform.pathSeparator;

  group('concurrency settings clamp', () {
    setUp(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
    });

    test('image concurrency clamps to 1-32, invalid falls back to 8', () async {
      final manager = DownloadManager();
      expect(await manager.setImageDownloadConcurrency(0), 8);
      expect(await manager.setImageDownloadConcurrency(99), 32);
      expect(await manager.setImageDownloadConcurrency(16), 16);
      expect(manager.imageDownloadConcurrency, 16);
    });
  });

  group('reloadFromPrefs', () {
    late Directory root;

    setUp(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
      root = await Directory.systemTemp.createTemp('kira_reload_test');
    });

    tearDown(() async {
      try {
        if (await root.exists()) await root.delete(recursive: true);
      } on FileSystemException {
        // 后台下载可能仍在写文件,清理失败不影响断言。
      }
    });

    test('applies settings changed in prefs after init', () async {
      final manager = DownloadManager.forTesting(rootDirectory: root);
      await manager.init();
      expect(manager.imageDownloadConcurrency, 8);
      expect(manager.downloadCommentsEnabled, isTrue);

      // 模拟导入备份:只改 prefs,不动内存。
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('download_image_concurrency', 20);
      await prefs.setBool('download_chapter_comments', false);

      await manager.reloadFromPrefs();

      expect(manager.imageDownloadConcurrency, 20);
      expect(manager.downloadCommentsEnabled, isFalse);
    });

    test('restores the queue persisted in prefs', () async {
      final manager = DownloadManager.forTesting(
        rootDirectory: root,
        chapterDetailLoader: (pathWord, chapterUuid) async =>
            _detail(chapterUuid),
        imageDownloader: _writeFakeImage,
      );
      await manager.init();
      expect(manager.tasks, isEmpty);

      // 模拟导入一份带下载队列的备份:payload 由公开编码器生成。
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'download_queue_state_v1',
        jsonEncode({
          'version': 1,
          'paused': true,
          'paused_tasks': <String>[],
          'tasks': [
            DownloadManager.encodeQueueTaskJson(
              pathWord: 'pw',
              group: 'default',
              chapter: Chapter(uuid: 'ch2', index: 2, name: '2'),
              isRetry: false,
              attempt: 1,
            ),
          ],
          'succeeded': 0,
          'batch_failures': <Object>[],
        }),
      );

      await manager.reloadFromPrefs();

      expect(manager.isQueued('pw', 'ch2'), isTrue);
      expect(manager.paused, isTrue);
      expect(manager.tasks.single.chapterUuid, 'ch2');
    });

    test('drops in-memory queue state that prefs no longer contains', () async {
      final manager = DownloadManager.forTesting(
        rootDirectory: root,
        chapterDetailLoader: (pathWord, chapterUuid) async =>
            _detail(chapterUuid),
        imageDownloader: _writeFakeImage,
      );
      await manager.init();
      manager.pauseDownloads();
      await manager.enqueueChapters(
        pathWord: 'pw',
        comic: _comic(),
        chapters: [Chapter(uuid: 'ch3', index: 3, name: '3')],
      );
      // 暂停后队列非空 → isBusy,reload 只刷新标量,队列保留。
      await manager.reloadFromPrefs();
      expect(manager.isQueued('pw', 'ch3'), isTrue);

      // 恢复并清空后再次 reload:prefs 中已无该任务,内存队列也应清空。
      await manager.deleteQueuedChapter('pw', 'ch3');
      manager.resumeDownloads();
      expect(manager.isBusy, isFalse);

      await manager.reloadFromPrefs();

      expect(manager.isQueued('pw', 'ch3'), isFalse);
      expect(manager.tasks, isEmpty);
    });
  });

  group('pause controls', () {
    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
    });

    test('global pause/resume toggles the paused flag idempotently', () {
      final manager = DownloadManager()..resumeDownloads();
      expect(manager.paused, isFalse);

      manager.pauseDownloads();
      manager.pauseDownloads();
      expect(manager.paused, isTrue);

      manager.resumeDownloads();
      manager.resumeDownloads();
      expect(manager.paused, isFalse);
    });

    test('per-chapter pause/resume tracks task keys', () {
      final manager = DownloadManager();
      manager.pauseChapter('pw', 'ch1');
      expect(manager.isChapterPaused('pw', 'ch1'), isTrue);
      expect(manager.isChapterPaused('pw', 'ch2'), isFalse);

      // 重复暂停幂等，恢复后可再次安全恢复（no-op）。
      manager.pauseChapter('pw', 'ch1');
      manager.resumeChapter('pw', 'ch1');
      manager.resumeChapter('pw', 'ch1');
      expect(manager.isChapterPaused('pw', 'ch1'), isFalse);
    });
  });

  group('batch pause/resume', () {
    setUp(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
    });

    test('pauseChapters marks multiple chapters paused idempotently', () {
      final manager = DownloadManager();
      manager.pauseChapters([
        (pathWord: 'pw', chapterUuid: 'ch1'),
        (pathWord: 'pw', chapterUuid: 'ch2'),
        (pathWord: 'pw', chapterUuid: 'ch1'),
      ]);
      expect(manager.isChapterPaused('pw', 'ch1'), isTrue);
      expect(manager.isChapterPaused('pw', 'ch2'), isTrue);
      expect(manager.isChapterPaused('pw', 'ch3'), isFalse);

      manager.resumeChapters([
        (pathWord: 'pw', chapterUuid: 'ch1'),
        (pathWord: 'pw', chapterUuid: 'ch3'),
      ]);
      expect(manager.isChapterPaused('pw', 'ch1'), isFalse);
      expect(manager.isChapterPaused('pw', 'ch2'), isTrue);
      expect(manager.isChapterPaused('pw', 'ch3'), isFalse);
    });

    test('empty/no-op batch does not break', () {
      final manager = DownloadManager();
      manager.pauseChapters(const []);
      manager.resumeChapters(const []);
      expect(manager.paused, isFalse);
    });
  });

  group('queue cancellation and recovery', () {
    late Directory root;

    setUp(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({
        'download_chapter_comments': false,
      });
      root = await Directory.systemTemp.createTemp('kira_download_queue_test');
    });

    tearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });

    test('global pause sleeps when the last active chapters finish', () async {
      final gate = Completer<void>();
      final details = <String>[];
      final images = <String>[];
      final manager = DownloadManager.forTesting(
        rootDirectory: root,
        chapterDetailLoader: (_, uuid) async {
          details.add(uuid);
          return _detail(uuid, pages: 1);
        },
        imageDownloader: (url, dir, index) async {
          images.add(url);
          await gate.future;
          return _writeFakeImage(url, dir, index);
        },
      );
      await manager.init();
      manager.pauseDownloads();
      await manager.enqueueChapters(
        pathWord: 'pw',
        comic: _comic(),
        chapters: _chapters(3),
      );

      await _checkResponsivePause(manager, () async {
        await _waitUntil(() => images.length == 2);
        manager.pauseDownloads();
        gate.complete();
        await _waitUntil(
          () =>
              !manager.isDownloading('pw', 'ch1') &&
              !manager.isDownloading('pw', 'ch2'),
        );
        await Future<void>.delayed(Duration.zero);
        expect(details, ['ch1', 'ch2']);
        expect(manager.tasks.single.status, ComicDownloadTaskStatus.paused);
      });
      expect(details, ['ch1', 'ch2', 'ch3']);
      expect(images, hasLength(3));
      expect(manager.downloadedChapters('pw'), hasLength(3));
    });

    DateTime seedPausedRetry() {
      final retryAt = DateTime.now().add(const Duration(milliseconds: 500));
      SharedPreferences.setMockInitialValues({
        'download_chapter_comments': false,
        'download_queue_state_v1': jsonEncode({
          'version': 1,
          'paused': true,
          'tasks': [
            DownloadManager.encodeQueueTaskJson(
              pathWord: 'pw',
              group: 'default',
              chapter: _chapters(1).single,
              isRetry: false,
              attempt: 2,
              notBefore: retryAt,
            ),
          ],
        }),
      });
      return retryAt;
    }

    test('global pause takes precedence over an expired retry', () async {
      final retryAt = seedPausedRetry();
      var calls = 0;
      final manager = DownloadManager.forTesting(
        rootDirectory: root,
        chapterDetailLoader: (_, uuid) async {
          calls++;
          return _detail(uuid);
        },
        imageDownloader: _writeFakeImage,
      );
      await manager.init();
      await _checkResponsivePause(manager, () async {
        manager.pauseDownloads();
        await _waitUntil(() => DateTime.now().isAfter(retryAt));
        // 退避到期后的单章恢复也不能绕过全局暂停。
        manager.pauseChapter('pw', 'ch1');
        manager.resumeChapter('pw', 'ch1');
        await Future<void>.delayed(Duration.zero);
        expect(calls, 0);
      });
      expect(calls, 1);
      expect(manager.isDownloaded('pw', 'ch1'), isTrue);
    });

    test('a retry wakes a free slot while another chapter is busy', () async {
      final retryAt = seedPausedRetry();
      final gate = Completer<void>();
      final details = <String>[];
      DateTime? retried;
      final manager = DownloadManager.forTesting(
        rootDirectory: root,
        chapterDetailLoader: (_, uuid) async {
          details.add(uuid);
          if (uuid == 'ch2') {
            await gate.future;
          } else {
            retried = DateTime.now();
          }
          return _detail(uuid);
        },
        imageDownloader: _writeFakeImage,
      );
      await manager.init();
      await manager.enqueueChapters(
        pathWord: 'pw',
        comic: _comic(),
        chapters: [_chapters(2).last],
      );
      manager.resumeDownloads();
      await _waitUntil(() => !manager.isQueued('pw', 'ch1'));
      gate.complete();
      await _waitUntil(() => !manager.isBusy);
      expect(details, ['ch2', 'ch1']);
      expect(retried?.isBefore(retryAt), isFalse);
      expect(manager.downloadedChapters('pw'), hasLength(2));
    });

    test('恢复混合退避队列时按队序领取，空位只等未暂停的最早重试', () async {
      final now = DateTime.now();
      const offsets = [3, 1, 2, -1, -2];
      SharedPreferences.setMockInitialValues({
        'download_chapter_comments': false,
        'download_queue_state_v1': jsonEncode({
          'version': 1,
          'paused': true,
          'paused_tasks': ['pw|||ch2'],
          'tasks': [
            for (final (i, chapter) in _chapters(offsets.length).indexed)
              DownloadManager.encodeQueueTaskJson(
                pathWord: 'pw',
                group: 'default',
                chapter: chapter,
                isRetry: false,
                attempt: 2,
                notBefore: now.add(Duration(hours: offsets[i])),
              ),
          ],
        }),
      });
      final details = <String>[];
      final manager = DownloadManager.forTesting(
        rootDirectory: root,
        chapterDetailLoader: (_, uuid) async {
          details.add(uuid);
          return _detail(uuid, pages: 1);
        },
        imageDownloader: _writeFakeImage,
      );
      await manager.init();

      // 记录实际退避闹钟，不让测试等待小时级超时。
      final waits = <Duration>[];
      runZoned(
        manager.resumeDownloads,
        zoneSpecification: ZoneSpecification(
          createTimer: (self, parent, zone, delay, callback) {
            if (delay > const Duration(minutes: 30)) waits.add(delay);
            return parent.createTimer(zone, delay, callback);
          },
        ),
      );
      expect(details, ['ch4', 'ch5'], reason: '已到期任务按队序而非到期时间领取');
      expect(waits, isEmpty, reason: '名额已满时不设退避闹钟');
      await _waitUntil(
        () =>
            !manager.isDownloading('pw', 'ch4') &&
            !manager.isDownloading('pw', 'ch5'),
      );
      expect(waits, isNotEmpty);
      expect(
        waits.map((d) => d.inMinutes),
        everyElement(inInclusiveRange(119, 120)),
      );
      await manager.deleteQueuedChapters([
        for (final chapter in _chapters(3))
          (pathWord: 'pw', chapterUuid: chapter.uuid),
      ]);
      await _waitUntil(() => !manager.isBusy);
      expect(details, ['ch4', 'ch5']);
    });

    test(
      'two paused chapters let the next finish and resume in place',
      () async {
        final gate = Completer<void>();
        final commentsGate = Completer<void>();
        final comments = <String>[];
        final details = <String>[];
        final images = <String>[];
        late final DownloadManager manager;
        manager = DownloadManager.forTesting(
          rootDirectory: root,
          chapterDetailLoader: (_, uuid) async {
            details.add(uuid);
            return _detail(uuid, pages: 3);
          },
          chapterCommentsLoader: (uuid) async {
            comments.add(uuid);
            await commentsGate.future;
            return (list: const <ChapterComment>[], total: 0);
          },
          imageDownloader: (url, dir, index) async {
            final uuid = Uri.parse(url).pathSegments.first;
            images.add(url);
            if (index == 1 && uuid != 'ch3') {
              manager.pauseChapter('pw', uuid);
              await gate.future;
            }
            return _writeFakeImage(url, dir, index);
          },
        );
        await manager.init();
        await manager.setDownloadCommentsEnabled(true);
        await manager.setImageDownloadConcurrency(2);
        final chapters = _chapters(3);
        await manager.enqueueChapters(
          pathWord: 'pw',
          comic: _comic(),
          chapters: chapters,
        );
        await _waitUntil(() => images.length == 2);
        await Future<void>.delayed(Duration.zero);
        expect(details, ['ch1', 'ch2'], reason: '在途请求尚未结束不能释放名额');
        gate.complete();
        await _waitUntil(
          () =>
              manager.progressOf('pw', 'ch1')?.completed == 1 &&
              manager.progressOf('pw', 'ch2')?.completed == 1,
        );
        expect(details, ['ch1', 'ch2'], reason: '评论请求尚未完成');
        commentsGate.complete();
        await _waitUntil(() => !manager.isQueued('pw', 'ch3'));
        expect(manager.isDownloaded('pw', 'ch3'), isTrue);
        expect(manager.tasks, hasLength(2));
        for (final task in manager.tasks) {
          expect(task.status, ComicDownloadTaskStatus.paused);
          expect(task.progress?.completed, 1);
          expect(manager.isDownloading('pw', task.chapterUuid), isFalse);
        }

        manager.resumeChapter('pw', 'ch1');
        manager.resumeChapter('pw', 'ch2');
        await _waitUntil(() => !manager.isBusy);
        expect(details, ['ch1', 'ch2', 'ch3']);
        expect(comments, unorderedEquals(details));
        expect(
          images,
          unorderedEquals([
            for (final chapter in chapters)
              ..._detail(chapter.uuid, pages: 3).contents,
          ]),
        );
        for (final chapter in chapters) {
          final saved = await manager.getDownloadedChapterDetail(
            'pw',
            chapter.uuid,
          );
          expect(saved?.contents, hasLength(3));
          expect(manager.isPartial('pw', chapter.uuid), isFalse);
        }
      },
    );

    test(
      'batch resume waits for a free chapter slot before taking pages',
      () async {
        final firstImage = Completer<void>();
        final nextDetails = Completer<void>();
        final details = <String>[];
        final images = <String>[];
        final manager = DownloadManager.forTesting(
          rootDirectory: root,
          chapterDetailLoader: (_, uuid) async {
            details.add(uuid);
            if (uuid == 'ch3' || uuid == 'ch4') await nextDetails.future;
            return _detail(uuid);
          },
          imageDownloader: (url, dir, index) async {
            images.add(url);
            await firstImage.future;
            return _writeFakeImage(url, dir, index);
          },
        );
        await manager.init();
        await manager.setImageDownloadConcurrency(1);
        final chapters = _chapters(4);
        final keys = [
          for (final chapter in chapters.take(2))
            (pathWord: 'pw', chapterUuid: chapter.uuid),
        ];
        await manager.enqueueChapters(
          pathWord: 'pw',
          comic: _comic(),
          chapters: chapters,
        );
        await _waitUntil(
          () =>
              images.isNotEmpty &&
              keys.every(
                (key) => manager.progressOf('pw', key.chapterUuid) != null,
              ),
        );
        manager.pauseChapters(keys);
        // 没有在途图片的章节应立即让位，另一个要等首图结束。
        await _waitUntil(() => details.length >= 3);
        expect(details, ['ch1', 'ch2', 'ch3']);
        firstImage.complete();
        await _waitUntil(() => details.length == 4);
        manager.resumeChapters(keys);
        await Future<void>.delayed(Duration.zero);
        expect(images, hasLength(1));
        for (final task in manager.tasks.take(2)) {
          expect(task.status, ComicDownloadTaskStatus.pending);
        }
        nextDetails.complete();
        await _waitUntil(() => !manager.isBusy);
        expect(details, ['ch1', 'ch2', 'ch3', 'ch4']);
        expect(
          images,
          unorderedEquals([
            for (final chapter in chapters) ..._detail(chapter.uuid).contents,
          ]),
        );
        expect(manager.downloadedChapters('pw'), hasLength(4));
      },
    );

    test(
      'paused preparation yields without starting requests and can be deleted',
      () async {
        final gate = Completer<void>();
        final comments = <String>[];
        final images = <String>[];
        final manager = DownloadManager.forTesting(
          rootDirectory: root,
          chapterDetailLoader: (_, uuid) async {
            if (uuid != 'ch3') await gate.future;
            return _detail(uuid, pages: 1);
          },
          chapterCommentsLoader: (uuid) async {
            comments.add(uuid);
            return (list: const <ChapterComment>[], total: 0);
          },
          imageDownloader: (url, dir, index) async {
            images.add(url);
            return _writeFakeImage(url, dir, index);
          },
        );
        await manager.init();
        await manager.setDownloadCommentsEnabled(true);
        await manager.enqueueChapters(
          pathWord: 'pw',
          comic: _comic(),
          chapters: _chapters(3),
        );
        manager.pauseChapter('pw', 'ch1');
        manager.pauseChapter('pw', 'ch2');
        gate.complete();
        await _waitUntil(
          () =>
              manager.progressOf('pw', 'ch1') != null &&
              manager.progressOf('pw', 'ch2') != null,
        );
        await _waitUntil(() => !manager.isQueued('pw', 'ch3'));
        await manager.deleteQueuedChapter('pw', 'ch1');
        manager.resumeChapter('pw', 'ch2');
        await _waitUntil(() => !manager.isBusy);
        expect(comments, ['ch3', 'ch2']);
        expect(images, ['https://image/ch3/0.jpg', 'https://image/ch2/0.jpg']);
        expect(manager.downloadedChapterIds('pw'), {'ch2', 'ch3'});
      },
    );

    test('队列旧快照不可删除已下载文件或重新入队的同一章', () async {
      final manager = DownloadManager.forTesting(
        rootDirectory: root,
        chapterDetailLoader: (_, id) async => _detail(id),
        imageDownloader: _writeFakeImage,
      );
      await manager.init();
      manager.pauseDownloads();
      final chapters = _chapters(1);
      Future<int> enqueue() => manager.enqueueChapters(
        pathWord: 'pw',
        comic: _comic(),
        chapters: chapters,
      );
      await enqueue();
      final first = manager.tasks.single;
      expect(await manager.deleteQueueTask(first), isTrue);
      await enqueue();
      final next = manager.tasks.single;
      expect(await manager.deleteQueueTask(first), isFalse);
      expect(manager.tasks.single.queueIdentity, same(next.queueIdentity));
      manager.resumeDownloads();
      await _waitUntil(() => !manager.isBusy);
      expect(await manager.deleteQueueTask(next), isFalse);
      expect(manager.downloadedChapterIds('pw'), {'ch1'});
    });

    test('队列删除写清单失败后保留暂停任务，重建管理器仍可重试', () async {
      final manifest = File('${root.path}${sep}manifest.json');
      final chapter = DownloadedChapterSummary(
        chapterUuid: 'ch2',
        chapterName: '2',
        pageCount: 2,
        savedAt: DateTime.now(),
        failedIndices: const [1],
      );
      await manifest.writeAsString(
        jsonEncode({
          'version': 1,
          'comics': {
            'pw': {'ch2': chapter.toJson()},
          },
        }),
      );
      final manager = DownloadManager.forTesting(rootDirectory: root);
      await manager.init();
      manager.pauseDownloads();
      expect(await manager.retryChapter('pw', 'ch2'), isTrue);
      final original = await manifest.rename('${manifest.path}.saved');
      final blocker = await Directory(manifest.path).create();
      await expectLater(
        manager.deleteQueuedChapter('pw', 'ch2'),
        throwsA(isA<FileSystemException>()),
      );
      await blocker.delete();
      await original.rename(manifest.path);
      expect(manager.tasks.single.chapterUuid, 'ch2');
      expect(manager.isChapterPaused('pw', 'ch2'), isTrue);
      expect(manager.isPartial('pw', 'ch2'), isTrue);
      final restored = DownloadManager.forTesting(rootDirectory: root);
      await restored.init();
      expect(restored.isChapterPaused('pw', 'ch2'), isTrue);
      expect(await restored.deleteQueueTask(restored.tasks.single), isTrue);
      expect(restored.tasks, isEmpty);
      expect(restored.downloadedChapterIds('pw'), isEmpty);
    });

    test('deleting a pending chapter keeps other chapters queued', () async {
      final manager = DownloadManager.forTesting(
        rootDirectory: root,
        chapterDetailLoader: (pathWord, chapterUuid) async =>
            _detail(chapterUuid),
        imageDownloader: _writeFakeImage,
      );
      await manager.init();
      manager.pauseDownloads();

      await manager.enqueueChapters(
        pathWord: 'pw',
        comic: _comic(),
        chapters: [
          Chapter(uuid: 'ch1', index: 1, name: '1'),
          Chapter(uuid: 'ch2', index: 2, name: '2'),
        ],
      );

      await manager.deleteQueuedChapter('pw', 'ch1');

      expect(manager.isQueued('pw', 'ch1'), isFalse);
      expect(manager.isQueued('pw', 'ch2'), isTrue);
      expect(manager.tasks.map((task) => task.chapterUuid), ['ch2']);

      await manager.deleteQueuedChapter('pw', 'ch2');
    });

    test('deleting while chapter details are loading releases the run', () async {
      final detailStarted = Completer<void>();
      final detailGate = Completer<void>();
      var firstDetail = true;
      final manager = DownloadManager.forTesting(
        rootDirectory: root,
        chapterDetailLoader: (pathWord, chapterUuid) async {
          if (firstDetail) {
            firstDetail = false;
            detailStarted.complete();
            await detailGate.future;
          }
          return _detail(chapterUuid);
        },
        imageDownloader: _writeFakeImage,
      );
      await manager.init();

      await manager.enqueueChapters(
        pathWord: 'pw',
        comic: _comic(),
        chapters: [Chapter(uuid: 'ch1', index: 1, name: '1')],
      );
      await detailStarted.future;

      final deleting = manager.deleteQueuedChapter('pw', 'ch1');
      expect(manager.tasks, isEmpty);
      detailGate.complete();
      await deleting;

      expect(manager.isBusy, isFalse);
      expect(manager.isQueued('pw', 'ch1'), isFalse);
      expect(
        Directory(
          '${root.path}${Platform.pathSeparator}pw${Platform.pathSeparator}ch1',
        ).existsSync(),
        isFalse,
      );

      final prefs = await SharedPreferences.getInstance();
      final state =
          jsonDecode(prefs.getString('download_queue_state_v1')!)
              as Map<String, dynamic>;
      expect(state['tasks'], isEmpty);

      // The cancelled key must not poison a later task with the same identity.
      await manager.enqueueChapters(
        pathWord: 'pw',
        comic: _comic(),
        chapters: [Chapter(uuid: 'ch1', index: 1, name: '1')],
      );
      await _waitUntil(() => !manager.isQueued('pw', 'ch1'));
      expect(manager.isDownloaded('pw', 'ch1'), isTrue);
    });

    test(
      'deleting while an image request is in flight cleans the chapter',
      () async {
        final imageStarted = Completer<void>();
        final imageGate = Completer<void>();
        final manager = DownloadManager.forTesting(
          rootDirectory: root,
          chapterDetailLoader: (pathWord, chapterUuid) async =>
              _detail(chapterUuid),
          imageDownloader: (url, directory, index) async {
            if (!imageStarted.isCompleted) imageStarted.complete();
            await imageGate.future;
            return _writeFakeImage(url, directory, index);
          },
        );
        await manager.init();

        await manager.enqueueChapters(
          pathWord: 'pw',
          comic: _comic(),
          chapters: [Chapter(uuid: 'ch1', index: 1, name: '1')],
        );
        await imageStarted.future;

        final deleting = manager.deleteQueuedChapter('pw', 'ch1');
        expect(manager.tasks, isEmpty);
        imageGate.complete();
        await deleting;

        expect(manager.isBusy, isFalse);
        expect(manager.isDownloaded('pw', 'ch1'), isFalse);
        expect(manager.downloadedChapters('pw'), isEmpty);
      },
    );

    test(
      'resume starts a queue restored in the globally paused state',
      () async {
        final chapter = Chapter(uuid: 'ch1', index: 1, name: '1');
        SharedPreferences.setMockInitialValues({
          'download_chapter_comments': false,
          'download_queue_state_v1': jsonEncode({
            'version': 1,
            'paused': true,
            'paused_tasks': [],
            'tasks': [
              DownloadManager.encodeQueueTaskJson(
                pathWord: 'pw',
                group: 'default',
                chapter: chapter,
                isRetry: false,
                attempt: 1,
              ),
            ],
            'succeeded': 0,
            'batch_failures': [],
          }),
        });

        var detailCalls = 0;
        final manager = DownloadManager.forTesting(
          rootDirectory: root,
          chapterDetailLoader: (pathWord, chapterUuid) async {
            detailCalls++;
            return _detail(chapterUuid);
          },
          imageDownloader: _writeFakeImage,
        );
        await manager.init();
        expect(manager.paused, isTrue);
        expect(manager.tasks.single.status, ComicDownloadTaskStatus.paused);
        expect(detailCalls, 0);

        manager.resumeDownloads();
        await _waitUntil(() => manager.tasks.isEmpty);

        expect(detailCalls, 1);
        expect(manager.isDownloaded('pw', 'ch1'), isTrue);
      },
    );

    test('local comic deletion also cancels queued chapters', () async {
      final manager = DownloadManager.forTesting(
        rootDirectory: root,
        chapterDetailLoader: (pathWord, chapterUuid) async =>
            _detail(chapterUuid),
        imageDownloader: _writeFakeImage,
      );
      await manager.init();
      manager.pauseDownloads();
      await manager.enqueueChapters(
        pathWord: 'pw',
        comic: _comic(),
        chapters: [
          Chapter(uuid: 'ch1', index: 1, name: '1'),
          Chapter(uuid: 'ch2', index: 2, name: '2'),
        ],
      );

      await manager.deleteLocalComics(['pw']);

      expect(manager.tasks, isEmpty);
      expect(manager.isBusy, isFalse);
      expect(manager.localComics(), isEmpty);
    });

    test('concurrent chapter deletion keeps remaining comic files', () async {
      final manager = DownloadManager.forTesting(
        rootDirectory: root,
        chapterDetailLoader: (pathWord, chapterUuid) async =>
            _detail(chapterUuid, pages: 1),
        imageDownloader: _writeFakeImage,
      );
      await manager.init();
      await manager.enqueueChapters(
        pathWord: 'pw',
        comic: _comic(),
        chapters: [
          Chapter(uuid: 'ch1', index: 1, name: '1'),
          Chapter(uuid: 'ch2', index: 2, name: '2'),
        ],
      );
      await _waitUntil(() => manager.tasks.isEmpty);
      expect(manager.downloadedChapters('pw'), hasLength(2));

      await Future.wait([
        manager.deleteQueuedChapter('pw', 'ch1'),
        manager.deleteQueuedChapter('pw', 'ch2'),
      ]);

      expect(manager.downloadedChapters('pw'), isEmpty);
      expect(manager.localComics(), isEmpty);
      expect(Directory(root.path).listSync(), isNotEmpty);
    });

    test('downloaded file count excludes chapter metadata', () async {
      final manager = DownloadManager.forTesting(rootDirectory: root);
      await manager.init();
      final chapterDir = Directory(
        '${root.path}${Platform.pathSeparator}pw${Platform.pathSeparator}ch1',
      )..createSync(recursive: true);
      File(
        '${chapterDir.path}${Platform.pathSeparator}001.jpg',
      ).writeAsStringSync('a');
      File(
        '${chapterDir.path}${Platform.pathSeparator}002.png',
      ).writeAsStringSync('b');
      File(
        '${chapterDir.path}${Platform.pathSeparator}chapter.json',
      ).writeAsStringSync('{}');
      File(
        '${chapterDir.path}${Platform.pathSeparator}temporary.bin',
      ).writeAsStringSync('10164');

      expect(await manager.downloadedFileCountOf('pw', 'ch1'), 2);
    });
  });

  group('queue task persistence round-trip', () {
    test('encode/decode preserves all task fields', () {
      final encoded = DownloadManager.encodeQueueTaskJson(
        pathWord: 'comic-a',
        group: 'g1',
        chapter: Chapter(uuid: 'ch-9', index: 3, name: '第3话', ordered: 9),
        isRetry: true,
        attempt: 2,
        notBefore: DateTime(2026, 1, 2, 3, 4, 5),
      );

      final restored = DownloadManager.decodeQueueTaskJson(encoded);

      expect(restored, isNotNull);
      expect(restored!.pathWord, 'comic-a');
      expect(restored.group, 'g1');
      expect(restored.chapter.uuid, 'ch-9');
      expect(restored.chapter.index, 3);
      expect(restored.chapter.name, '第3话');
      expect(restored.chapter.ordered, 9);
      expect(restored.isRetry, isTrue);
      expect(restored.attempt, 2);
      expect(restored.notBefore, DateTime(2026, 1, 2, 3, 4, 5));
    });

    test('decode defaults group to "default" and attempt to 1', () {
      final restored = DownloadManager.decodeQueueTaskJson({
        'path_word': 'pw',
        'chapter_uuid': 'ch',
      });
      expect(restored, isNotNull);
      expect(restored!.group, 'default');
      expect(restored.attempt, 1);
      expect(restored.isRetry, isFalse);
      expect(restored.notBefore, isNull);
    });

    test('decode returns null for missing pathWord or chapterUuid', () {
      expect(
        DownloadManager.decodeQueueTaskJson({'chapter_uuid': 'ch'}),
        isNull,
      );
      expect(DownloadManager.decodeQueueTaskJson({'path_word': 'pw'}), isNull);
      expect(DownloadManager.decodeQueueTaskJson('not-a-map'), isNull);
      expect(DownloadManager.decodeQueueTaskJson(null), isNull);
    });
  });

  group('DownloadedChapterSummary.failedIndices', () {
    test('round-trips non-empty failed indices', () {
      final original = DownloadedChapterSummary(
        chapterUuid: 'u-1',
        chapterName: '第1话',
        chapterGroup: 'g',
        chapterIndex: 1,
        chapterOrder: 2,
        pageCount: 200,
        savedAt: DateTime(2024, 1, 2, 3, 4, 5),
        failedIndices: const [3, 189, 190],
      );

      final restored = DownloadedChapterSummary.fromJson(original.toJson());

      expect(restored.failedIndices, [3, 189, 190]);
      expect(restored.isPartial, isTrue);
      expect(restored.pageCount, 200);
      expect(restored.chapterUuid, 'u-1');
    });

    test('empty failed indices => not partial', () {
      final original = DownloadedChapterSummary(
        chapterUuid: 'u-2',
        chapterName: '第2话',
        pageCount: 10,
        savedAt: DateTime(2024),
      );
      final restored = DownloadedChapterSummary.fromJson(original.toJson());

      expect(restored.failedIndices, isEmpty);
      expect(restored.isPartial, isFalse);
    });

    test('legacy manifest without failed_indices field defaults to empty', () {
      final legacyJson = <String, dynamic>{
        'chapter_uuid': 'u-3',
        'chapter_name': '第3话',
        'chapter_group': 'default',
        'chapter_index': 0,
        'chapter_order': 0,
        'page_count': 5,
        'saved_at': '2024-01-01T00:00:00.000',
      };
      final restored = DownloadedChapterSummary.fromJson(legacyJson);

      expect(restored.failedIndices, isEmpty);
      expect(restored.isPartial, isFalse);
      expect(restored.pageCount, 5);
    });

    test('sortOrder prefers chapterOrder when non-zero', () {
      final summary = DownloadedChapterSummary(
        chapterUuid: 'u',
        chapterName: 'n',
        pageCount: 1,
        savedAt: DateTime(2024),
        chapterIndex: 5,
        chapterOrder: 9,
      );
      expect(summary.sortOrder, 9);
    });
  });

  group('chapterDownloadOrder', () {
    Chapter ch(int ordered, int index, [String uuid = 'u']) =>
        Chapter(uuid: uuid, index: index, name: 'n', ordered: ordered);

    test('sorts by ordered ascending', () {
      final list = [ch(29, 0, 'a'), ch(13, 1, 'b')];
      list.sort(DownloadManager.chapterDownloadOrder);
      expect(list.map((c) => c.ordered).toList(), [13, 29]);
    });

    test('falls back to index when ordered is 0', () {
      final list = [ch(0, 5, 'a'), ch(0, 2, 'b')];
      list.sort(DownloadManager.chapterDownloadOrder);
      expect(list.map((c) => c.index).toList(), [2, 5]);
    });

    test('mixed ordered/index uses ordered when present', () {
      final list = [ch(0, 7, 'a'), ch(3, 1, 'b'), ch(0, 2, 'c')];
      list.sort(DownloadManager.chapterDownloadOrder);
      expect(list.map((c) => c.ordered > 0 ? c.ordered : c.index).toList(), [
        2,
        3,
        7,
      ]);
    });

    test('equal keys resolve deterministically by uuid', () {
      final list = [ch(1, 0, 'b'), ch(1, 0, 'a')];
      list.sort(DownloadManager.chapterDownloadOrder);
      expect(list.first.uuid, 'a');
    });
  });

  group('chapterRetryDelay', () {
    test('escalates 5s/15s/30s and clamps out-of-range indices', () {
      expect(DownloadManager.chapterRetryDelay(1), const Duration(seconds: 5));
      expect(DownloadManager.chapterRetryDelay(2), const Duration(seconds: 15));
      expect(DownloadManager.chapterRetryDelay(3), const Duration(seconds: 30));
      expect(
        DownloadManager.chapterRetryDelay(99),
        const Duration(seconds: 30),
      );
      expect(DownloadManager.chapterRetryDelay(0), const Duration(seconds: 5));
    });
  });

  group('imageRetryDelay', () {
    test('base delays 1s/2s, rate-limited doubles and clamps', () {
      expect(DownloadManager.imageRetryDelay(1), const Duration(seconds: 1));
      expect(DownloadManager.imageRetryDelay(2), const Duration(seconds: 2));
      expect(DownloadManager.imageRetryDelay(3), const Duration(seconds: 2));
      expect(
        DownloadManager.imageRetryDelay(1, rateLimited: true),
        const Duration(seconds: 4),
      );
      expect(
        DownloadManager.imageRetryDelay(2, rateLimited: true),
        const Duration(seconds: 8),
      );
      expect(DownloadManager.imageRetryDelay(0), const Duration(seconds: 1));
    });
  });

  group('ChapterDownloadProgress', () {
    test('ratio is completed/total, failed defaults to 0', () {
      const progress = ChapterDownloadProgress(completed: 3, total: 10);
      expect(progress.ratio, closeTo(0.3, 1e-9));
      expect(progress.failed, 0);
    });

    test('zero total guards against division by zero', () {
      const progress = ChapterDownloadProgress(
        completed: 0,
        total: 0,
        failed: 2,
      );
      expect(progress.ratio, 0);
      expect(progress.failed, 2);
    });
  });

  group('DownloadMigrationProgress', () {
    test('ratio guards against zero total', () {
      const progress = DownloadMigrationProgress(
        current: 2,
        total: 0,
        pathWord: 'a',
      );
      expect(progress.ratio, 0);
    });
  });

  group('normalizeDirectoryPath', () {
    test('null / empty / whitespace => null', () {
      expect(DownloadManager.normalizeDirectoryPath(null), isNull);
      expect(DownloadManager.normalizeDirectoryPath(''), isNull);
      expect(DownloadManager.normalizeDirectoryPath('   '), isNull);
    });

    test('strips trailing separators and whitespace', () {
      expect(DownloadManager.normalizeDirectoryPath('/a/b/'), '/a/b');
      expect(DownloadManager.normalizeDirectoryPath('  /a/b\\  '), '/a/b');
    });

    test('keeps filesystem roots intact', () {
      expect(DownloadManager.normalizeDirectoryPath('/'), '/');
      expect(DownloadManager.normalizeDirectoryPath('D:\\'), 'D:\\');
    });
  });

  group('rewritePathPrefix', () {
    test('rewrites paths under the old root', () {
      expect(
        DownloadManager.rewritePathPrefix('/old/a/b/001.jpg', '/old', '/new'),
        '/new${sep}a${sep}b${sep}001.jpg',
      );
    });

    test('tolerates trailing separators on both roots', () {
      expect(
        DownloadManager.rewritePathPrefix('/old/x/1.jpg', '/old/', '/new/'),
        '/new${sep}x${sep}1.jpg',
      );
    });

    test('accepts backslash separator in stored paths', () {
      expect(
        DownloadManager.rewritePathPrefix(
          r'C:\old\x\1.jpg',
          r'C:\old',
          r'D:\new',
        ),
        '${r'D:\new'}${sep}x${sep}1.jpg',
      );
    });

    test('returns null for paths outside the old root', () {
      expect(
        DownloadManager.rewritePathPrefix('/other/a.jpg', '/old', '/new'),
        isNull,
      );
      expect(
        DownloadManager.rewritePathPrefix('/oldx/a.jpg', '/old', '/new'),
        isNull,
      );
    });

    test('returns null for the root itself or empty inputs', () {
      expect(DownloadManager.rewritePathPrefix('/old', '/old', '/new'), isNull);
      expect(DownloadManager.rewritePathPrefix('', '/old', '/new'), isNull);
      expect(
        DownloadManager.rewritePathPrefix('/old/a.jpg', '', '/new'),
        isNull,
      );
      expect(
        DownloadManager.rewritePathPrefix('/old/a.jpg', '/old', ''),
        isNull,
      );
    });
  });

  group('isDirectoryWritable', () {
    late Directory sandbox;

    setUp(() async {
      sandbox = await Directory.systemTemp.createTemp('kira_probe_test');
    });

    tearDown(() async {
      if (await sandbox.exists()) await sandbox.delete(recursive: true);
    });

    test('writable directory reports true', () async {
      expect(await DownloadManager.isDirectoryWritable(sandbox), isTrue);
      expect(
        sandbox.listSync(),
        isEmpty,
        reason: 'probe file must be cleaned up',
      );
    });

    test('file path reports false', () async {
      final filePath = '${sandbox.path}${sep}occupied.txt';
      File(filePath).writeAsStringSync('10164');
      expect(
        await DownloadManager.isDirectoryWritable(Directory(filePath)),
        isFalse,
      );
    });
  });

  group('resolveRootDirectory', () {
    late Directory sandbox;

    setUp(() async {
      sandbox = await Directory.systemTemp.createTemp('kira_root_test');
    });

    tearDown(() async {
      if (await sandbox.exists()) await sandbox.delete(recursive: true);
    });

    Directory defaultRoot() =>
        Directory('${sandbox.path}${sep}comic_downloads');

    test('null custom path falls back to default', () async {
      final root = await DownloadManager.resolveRootDirectory(
        customPath: null,
        defaultParentPath: sandbox.path,
      );
      expect(root.path, defaultRoot().path);
    });

    test('missing custom path is created and used', () async {
      final custom = '${sandbox.path}${sep}custom';
      final root = await DownloadManager.resolveRootDirectory(
        customPath: custom,
        defaultParentPath: sandbox.path,
      );
      expect(root.path, custom);
      expect(Directory(custom).existsSync(), isTrue);
    });

    test('custom path occupied by a file falls back to default', () async {
      final filePath = '${sandbox.path}${sep}occupied.txt';
      File(filePath).writeAsStringSync('10164');

      final root = await DownloadManager.resolveRootDirectory(
        customPath: filePath,
        defaultParentPath: sandbox.path,
      );
      expect(root.path, defaultRoot().path);
    });
  });
}
