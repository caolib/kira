import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models/novel.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/pages/download_center_page.dart';
import 'package:kira/pages/local_comics_page.dart';
import 'package:kira/pages/local_novels_page.dart';
import 'package:kira/providers/novel_providers.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/utils/download_manager.dart';
import 'package:kira/utils/novel_download_manager.dart';
import 'package:kira/widgets/select_tile.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

/// 只保存内存状态，不创建真实管理器、不读写磁盘或发起下载。
class _FakeComicDownloads extends ChangeNotifier implements DownloadManager {
  _FakeComicDownloads({
    List<ComicDownloadTaskInfo> tasks = const [],
    bool paused = false,
  }) : _tasks = [...tasks],
       _paused = paused;

  final List<ComicDownloadTaskInfo> _tasks;
  bool _paused;
  int pauseCalls = 0;
  int resumeCalls = 0;
  final deleted = <String>[];
  final failures = <String>{};

  @override
  List<ComicDownloadTaskInfo> get tasks => [
    for (final task in _tasks)
      if (_paused)
        ComicDownloadTaskInfo(
          queueIdentity: task.queueIdentity,
          pathWord: task.pathWord,
          chapterUuid: task.chapterUuid,
          chapterName: task.chapterName,
          comicName: task.comicName,
          status: ComicDownloadTaskStatus.paused,
          progress: task.progress,
        )
      else
        task,
  ];

  @override
  bool get paused => _paused;

  @override
  DownloadBatchSummary? get lastBatchSummary => null;

  @override
  void pauseDownloads() {
    pauseCalls++;
    _paused = true;
    notifyListeners();
  }

  @override
  void resumeDownloads() {
    resumeCalls++;
    _paused = false;
    notifyListeners();
  }

  @override
  Future<bool> deleteQueueTask(ComicDownloadTaskInfo task) async {
    final index = _tasks.indexWhere(
      (t) => t.queueIdentity == task.queueIdentity,
    );
    if (index == -1) return false;
    deleted.add(task.chapterUuid);
    final removed = _tasks.removeAt(index);
    notifyListeners();
    if (failures.contains(task.chapterUuid)) {
      _tasks.add(removed);
      notifyListeners();
      throw StateError('漫画删除失败');
    }
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError(
    'Unexpected comic manager call: ${invocation.memberName}',
  );
}

class _FakeNovelDownloads extends ChangeNotifier
    implements NovelDownloadManager {
  _FakeNovelDownloads({
    List<NovelDownloadTask> tasks = const [],
    bool paused = false,
  }) : _tasks = [...tasks],
       _paused = paused {
    if (paused) {
      for (final task in _tasks) {
        task.status = NovelDownloadStatus.paused;
      }
    }
  }

  final List<NovelDownloadTask> _tasks;
  bool _paused;
  int pauseCalls = 0;
  int resumeCalls = 0;
  final deleted = <String>[];
  final failures = <String>{};

  @override
  List<NovelDownloadTask> get tasks => List.unmodifiable(_tasks);

  @override
  bool get paused => _paused;

  @override
  List<LocalNovelInfo> get localNovels => const [];

  @override
  String? get customSaveDirectory => null;

  @override
  String? get rootPath => null;

  @override
  Future<void> init() async {}

  @override
  Future<void> pauseDownloads() async {
    pauseCalls++;
    _paused = true;
    for (final task in _tasks) {
      task.status = NovelDownloadStatus.paused;
    }
    notifyListeners();
  }

  @override
  Future<void> resumeDownloads() async {
    resumeCalls++;
    _paused = false;
    for (final task in _tasks) {
      if (task.status == NovelDownloadStatus.paused) {
        task.status = NovelDownloadStatus.queued;
      }
    }
    notifyListeners();
  }

  Completer<void>? gate;

  void replaceTasks(List<NovelDownloadTask> tasks) {
    _tasks
      ..clear()
      ..addAll(tasks);
    notifyListeners();
  }

  @override
  Future<bool> deleteQueueTask(NovelDownloadTask task) async {
    if (!_tasks.contains(task)) return false;
    deleted.add(task.volumeId);
    await gate?.future;
    _tasks.remove(task);
    notifyListeners();
    if (failures.contains(task.volumeId)) {
      task.status = NovelDownloadStatus.paused;
      _tasks.add(task);
      notifyListeners();
      throw StateError('小说文件被占用');
    }
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError(
    'Unexpected novel manager call: ${invocation.memberName}',
  );
}

ComicDownloadTaskInfo _comicTask(String id, ComicDownloadTaskStatus status) =>
    ComicDownloadTaskInfo(
      pathWord: 'comic-book',
      chapterUuid: id,
      chapterName: '漫画-$id',
      comicName: '测试漫画',
      status: status,
    );

NovelDownloadTask _novelTask(String id, NovelDownloadStatus status) {
  final volume = NovelVolume(
    id: id,
    name: '小说-$id',
    bookPathWord: 'novel-book',
  );
  return NovelDownloadTask(
    book: const NovelBook(pathWord: 'novel-book', name: '测试小说'),
    volume: volume,
    volumes: [volume],
    source: const NovelDownloadIdentity(host: 'copy.invalid'),
    status: status,
  );
}

_FakeComicDownloads _mixedComics() => _FakeComicDownloads(
  tasks: [
    _comicTask('active', ComicDownloadTaskStatus.downloading),
    _comicTask('waiting', ComicDownloadTaskStatus.pending),
    _comicTask('paused', ComicDownloadTaskStatus.paused),
  ],
);

_FakeNovelDownloads _mixedNovels() => _FakeNovelDownloads(
  tasks: [
    _novelTask('active', NovelDownloadStatus.downloading),
    _novelTask('waiting', NovelDownloadStatus.queued),
    _novelTask('paused', NovelDownloadStatus.paused),
  ],
);

Finder get _filter => find.byKey(const ValueKey('download_queue_filter'));
Finder get _pause => find.byKey(const ValueKey('download_queue_pause'));
Finder get _selectAll =>
    find.byKey(const ValueKey('download_queue_select_all'));

// 下载中的漫画卡有无限进度动画，不使用 pumpAndSettle。
Future<void> _pumpFrames(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 250));
}

Future<void> _pumpPage(
  WidgetTester tester, {
  required _FakeComicDownloads comics,
  required _FakeNovelDownloads novels,
  int initialTab = 2,
  double width = 400,
  double textScale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 1200);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    comics.dispose();
    novels.dispose();
  });

  await tester.pumpWidget(
    ProviderScope(
      overrides: [novelDownloadManagerProvider.overrideWithValue(novels)],
      child: wrapWithApp(
        DownloadCenterPage(
          initialTab: initialTab,
          comicDownloads: comics,
          novelDownloads: novels,
        ),
        wrapInScaffold: false,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
      ),
    ),
  );
  await _pumpFrames(tester);
}

Future<void> _chooseFilter(WidgetTester tester, String label) async {
  await tester.tap(_filter);
  await _pumpFrames(tester);
  // 当前项也显示在胶囊中，最后一个同名文本才是弹出的菜单项。
  await tester.tap(find.text(label).last);
  await _pumpFrames(tester);
}

void _expectToolbarInOneRow(WidgetTester tester) {
  final filterCenter = tester.getCenter(_filter);
  final pauseCenter = tester.getCenter(_pause);
  final selectCenter = tester.getCenter(_selectAll);
  expect(filterCenter.dy, closeTo(pauseCenter.dy, 1));
  expect(pauseCenter.dy, closeTo(selectCenter.dy, 1));
  expect(filterCenter.dx, lessThan(pauseCenter.dx));
  expect(pauseCenter.dx, lessThan(selectCenter.dx));
}

Future<void> _confirmBatch(WidgetTester tester, int count) async {
  await tester.tap(find.byTooltip('删除所选'));
  await _pumpFrames(tester);
  expect(find.text('删除 $count 个下载任务'), findsOneWidget);
  await tester.tap(find.widgetWithText(FilledButton, '删除'));
  await _pumpFrames(tester);
}

void main() {
  setUp(() {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(teardownSecureCredentialStoreForTest);

  testWidgets('队列批删单项失败继续处理，显示实际数量，仅重试失败任务', (tester) async {
    final comics = _mixedComics()..failures.add('waiting');
    final novels = _mixedNovels()..failures.add('active');
    await _pumpPage(tester, comics: comics, novels: novels);
    await tester.tap(_selectAll);
    await _pumpFrames(tester);
    await _confirmBatch(tester, 6);
    expect(novels.deleted, ['active', 'waiting', 'paused']);
    expect(comics.deleted, ['active', 'waiting', 'paused']);
    expect(find.text('多选: 2'), findsOneWidget);
    expect(find.byIcon(AppGlyph.checkCircleFilled), findsNWidgets(2));
    expect(find.textContaining('已删除 4 个下载任务，2 个未删除'), findsOneWidget);
    expect(find.textContaining('小说文件被占用'), findsOneWidget);
    novels.failures.clear();
    comics.failures.clear();
    await _confirmBatch(tester, 2);
    expect(novels.deleted, ['active', 'waiting', 'paused', 'active']);
    expect(comics.deleted, ['active', 'waiting', 'paused', 'waiting']);
    expect(find.text('下载队列为空'), findsOneWidget);
  });

  testWidgets('队列批删执行中禁止重复提交，已完成或同键重建的任务不再删除', (tester) async {
    final gate = Completer<void>();
    final novels = _mixedNovels()..gate = gate;
    final comics = _FakeComicDownloads();
    await _pumpPage(tester, comics: comics, novels: novels);
    await tester.tap(_selectAll);
    await _pumpFrames(tester);
    final delete = find.widgetWithIcon(IconButton, AppGlyph.delete);
    final submit = tester.widget<IconButton>(delete).onPressed!;
    await _confirmBatch(tester, 3);
    expect(novels.deleted, ['active']);
    expect(tester.widget<IconButton>(delete).onPressed, isNull);
    submit();
    await _pumpFrames(tester);
    expect(find.byType(AlertDialog), findsNothing);
    novels.replaceTasks([
      novels.tasks.first,
      _novelTask('waiting', NovelDownloadStatus.queued),
      _novelTask('new', NovelDownloadStatus.paused),
    ]);
    gate.complete();
    await _pumpFrames(tester);
    expect(novels.deleted, ['active']);
    expect(novels.tasks.map((task) => task.volumeId), ['waiting', 'new']);
    expect(find.textContaining('多选:'), findsNothing);
    expect(find.textContaining('已删除 1 个下载任务，2 个未删除'), findsOneWidget);
  });

  testWidgets('单卷确认期间已完成，跳过删除并保留同卷的新任务', (tester) async {
    final novels = _FakeNovelDownloads(
      tasks: [_novelTask('v1', NovelDownloadStatus.paused)],
    );
    await _pumpPage(tester, comics: _FakeComicDownloads(), novels: novels);
    await tester.tap(find.byTooltip('删除'));
    await _pumpFrames(tester);
    expect(find.textContaining('小说-v1'), findsNWidgets(2));
    final replacement = _novelTask('v1', NovelDownloadStatus.queued);
    novels.replaceTasks([replacement]);
    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await _pumpFrames(tester);
    expect(novels.deleted, isEmpty);
    expect(novels.tasks.single, same(replacement));
    expect(find.textContaining('任务已完成或已变更'), findsOneWidget);
  });

  testWidgets('队列批删失败任务转为暂停时仍然可见并可重试', (tester) async {
    final novels = _mixedNovels()..failures.add('active');
    await _pumpPage(tester, comics: _mixedComics(), novels: novels);
    await _chooseFilter(tester, '下载中 2');
    await tester.tap(_selectAll);
    await _pumpFrames(tester);
    await _confirmBatch(tester, 2);
    expect(find.text('小说-active'), findsOneWidget);
    expect(find.text('多选: 1'), findsOneWidget);
    novels.failures.clear();
    await _confirmBatch(tester, 1);
    expect(novels.deleted, ['active', 'active']);
    expect(find.text('小说-active'), findsNothing);
  });

  testWidgets('队列批删不会带上状态变化后已被筛选隐藏的任务', (tester) async {
    final comics = _mixedComics();
    final novels = _mixedNovels();
    await _pumpPage(tester, comics: comics, novels: novels);
    await _chooseFilter(tester, '下载中 2');
    await tester.tap(_selectAll);
    await _pumpFrames(tester);
    await novels.pauseDownloads();
    await _pumpFrames(tester);
    expect(find.text('多选: 1'), findsOneWidget);
    await _confirmBatch(tester, 1);
    expect(novels.deleted, isEmpty);
    expect(comics.deleted, ['active']);
  });

  testWidgets('窄屏中筛选、暂停、全选同行，AppBar 不再显示暂停按钮', (tester) async {
    await _pumpPage(
      tester,
      comics: _mixedComics(),
      novels: _mixedNovels(),
      width: 320,
    );

    final tabs = tester.widget<TabBar>(find.byType(TabBar));
    expect(tabs.controller!.index, 2);
    expect(tabs.tabs.whereType<Tab>().map((tab) => tab.text), [
      '漫画',
      '轻小说',
      '队列',
    ]);
    final pages = tester.widget<TabBarView>(find.byType(TabBarView));
    expect(pages.children, hasLength(3));
    expect(pages.children[0], isA<LocalComicsPage>());
    expect(pages.children[1], isA<LocalNovelsPage>());
    expect(pages.controller, same(tabs.controller));
    expect(
      find.descendant(of: find.byType(Tab).at(2), matching: find.text('6')),
      findsOneWidget,
    );
    expect(tester.widget(_filter), isA<SelectTile<Object?>>());
    expect(find.text('全部 6'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byIcon(AppGlyph.pauseRounded),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byIcon(AppGlyph.play),
      ),
      findsNothing,
    );
    _expectToolbarInOneRow(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('下拉列表保留混合队列的三种筛选及计数', (tester) async {
    await _pumpPage(tester, comics: _mixedComics(), novels: _mixedNovels());

    await tester.tap(_filter);
    await _pumpFrames(tester);
    expect(find.text('全部 6'), findsNWidgets(2));
    expect(find.text('下载中 2'), findsOneWidget);
    expect(find.text('已暂停 2'), findsOneWidget);
    await tester.tap(find.text('下载中 2'));
    await _pumpFrames(tester);

    expect(find.text('漫画-active'), findsOneWidget);
    expect(find.text('小说-active'), findsOneWidget);
    expect(find.text('漫画-paused'), findsNothing);
    expect(find.text('小说-paused'), findsNothing);
    expect(find.text('漫画-waiting'), findsNothing);
    expect(find.text('小说-waiting'), findsNothing);

    await _chooseFilter(tester, '已暂停 2');
    expect(find.text('漫画-paused'), findsOneWidget);
    expect(find.text('小说-paused'), findsOneWidget);
    expect(find.text('漫画-active'), findsNothing);
    expect(find.text('小说-active'), findsNothing);

    await _chooseFilter(tester, '全部 6');
    expect(find.byType(Card), findsNWidgets(6));
    expect(find.text('漫画-waiting'), findsOneWidget);
    expect(find.text('小说-waiting'), findsOneWidget);
  });

  testWidgets('混合队列卡头保留作品与章节顺序、状态和操作，多选时只隐藏单项操作', (tester) async {
    await _pumpPage(
      tester,
      comics: _FakeComicDownloads(
        tasks: [_comicTask('c', ComicDownloadTaskStatus.paused)],
      ),
      novels: _FakeNovelDownloads(
        tasks: [_novelTask('v', NovelDownloadStatus.failed)],
      ),
    );

    Finder inCard(String title, Finder target) =>
        find.descendant(of: find.widgetWithText(Card, title), matching: target);
    for (final (title, part, status) in [
      ('测试漫画', '漫画-c', '已暂停'),
      ('测试小说', '小说-v', '下载失败'),
    ]) {
      final name = inCard(title, find.text(part));
      expect(
        tester.getTopLeft(find.text(title)).dy,
        lessThan(tester.getTopLeft(name).dy),
      );
      expect(
        tester.getTopLeft(name).dy,
        lessThan(tester.getTopLeft(inCard(title, find.text(status))).dy),
      );
      for (final label in [find.text(title), name]) {
        final text = tester.widget<Text>(label);
        expect(text.maxLines, 1);
        expect(text.overflow, TextOverflow.ellipsis);
      }
    }
    expect(
      inCard('测试漫画', find.byIcon(AppGlyph.pauseCircleOutline)),
      findsOneWidget,
    );
    expect(inCard('测试漫画', find.byTooltip('继续下载')), findsOneWidget);
    expect(inCard('测试漫画', find.byTooltip('删除')), findsOneWidget);
    final cover = inCard('测试小说', find.byIcon(AppGlyph.novel));
    expect(cover, findsOneWidget);
    expect(inCard('测试小说', find.byTooltip('重试')), findsOneWidget);
    final pause = inCard(
      '测试小说',
      find.widgetWithIcon(IconButton, AppGlyph.pauseRounded),
    );
    expect(tester.widget<IconButton>(pause).onPressed, isNull);

    await tester.longPress(find.text('小说-v'));
    await _pumpFrames(tester);
    expect(cover, findsOneWidget);
    expect(
      find.descendant(of: find.byType(Card), matching: find.byType(IconButton)),
      findsNothing,
    );
    final checked = find.byIcon(AppGlyph.checkCircleFilled);
    expect(tester.widget<Icon>(inCard('测试小说', checked)).size, isNull);
    expect(
      tester.widget<Icon>(inCard('测试漫画', find.byIcon(AppGlyph.circle))).size,
      22,
    );
    await tester.tap(find.text('漫画-c'));
    await _pumpFrames(tester);
    expect(checked, findsNWidgets(2));
  });

  testWidgets('全选可取消，切换筛选清空两类任务的选择', (tester) async {
    await _pumpPage(tester, comics: _mixedComics(), novels: _mixedNovels());
    await _chooseFilter(tester, '下载中 2');

    await tester.tap(_selectAll);
    await _pumpFrames(tester);
    expect(find.text('多选: 2'), findsOneWidget);
    expect(find.text('取消全选'), findsOneWidget);
    expect(find.byIcon(AppGlyph.checkCircleFilled), findsNWidgets(2));
    _expectToolbarInOneRow(tester);

    await tester.tap(_selectAll);
    await _pumpFrames(tester);
    expect(find.text('多选: 2'), findsNothing);
    expect(find.text('全选'), findsOneWidget);

    await tester.tap(_selectAll);
    await _pumpFrames(tester);
    await _chooseFilter(tester, '已暂停 2');
    expect(find.text('多选: 2'), findsNothing);
    expect(find.byIcon(AppGlyph.checkCircleFilled), findsNothing);
    expect(find.text('全选'), findsOneWidget);
  });

  testWidgets('全选仅删除可见的漫画与小说任务，删除前必须确认', (tester) async {
    final comics = _mixedComics();
    final novels = _mixedNovels();
    await _pumpPage(tester, comics: comics, novels: novels);
    await _chooseFilter(tester, '已暂停 2');
    await tester.tap(_selectAll);
    await _pumpFrames(tester);

    await tester.tap(find.byTooltip('删除所选'));
    await _pumpFrames(tester);
    expect(find.text('删除 2 个下载任务'), findsOneWidget);
    expect(comics.deleted, isEmpty);
    expect(novels.deleted, isEmpty);

    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await _pumpFrames(tester);
    expect(comics.deleted, isEmpty);
    expect(novels.deleted, isEmpty);
    expect(find.text('多选: 2'), findsOneWidget);

    await tester.tap(find.byTooltip('删除所选'));
    await _pumpFrames(tester);
    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await _pumpFrames(tester);

    expect(comics.deleted, ['paused']);
    expect(novels.deleted, ['paused']);
    expect(comics.tasks.map((task) => task.chapterUuid), ['active', 'waiting']);
    expect(novels.tasks.map((task) => task.volumeId), ['active', 'waiting']);
    expect(find.text('已暂停 0'), findsOneWidget);
    expect(find.text('暂无内容'), findsOneWidget);
    expect(find.text('多选: 2'), findsNothing);
    expect(tester.widget<TextButton>(_selectAll).onPressed, isNull);
    expect(tester.widget<TextButton>(_pause).onPressed, isNotNull);
  });

  testWidgets('同行按钮同时暂停及继续两类下载管理器', (tester) async {
    final comics = _mixedComics();
    final novels = _mixedNovels();
    await _pumpPage(tester, comics: comics, novels: novels);
    expect(find.widgetWithText(TextButton, '暂停'), findsOneWidget);

    await tester.tap(_pause);
    await _pumpFrames(tester);
    expect(comics.pauseCalls, 1);
    expect(novels.pauseCalls, 1);
    expect(comics.paused, isTrue);
    expect(novels.paused, isTrue);
    expect(find.widgetWithText(TextButton, '继续'), findsOneWidget);

    await tester.tap(_pause);
    await _pumpFrames(tester);
    expect(comics.resumeCalls, 1);
    expect(novels.resumeCalls, 1);
    expect(comics.paused, isFalse);
    expect(novels.paused, isFalse);
    expect(find.widgetWithText(TextButton, '暂停'), findsOneWidget);
  });

  for (final comicPaused in [true, false]) {
    testWidgets('${comicPaused ? '漫画' : '小说'}单侧全局暂停时仍能暂停另一侧', (tester) async {
      final comics = _FakeComicDownloads(
        tasks: [_comicTask('active', ComicDownloadTaskStatus.downloading)],
        paused: comicPaused,
      );
      final novels = _FakeNovelDownloads(
        tasks: [_novelTask('active', NovelDownloadStatus.downloading)],
        paused: !comicPaused,
      );
      await _pumpPage(tester, comics: comics, novels: novels);
      expect(find.widgetWithText(TextButton, '暂停'), findsOneWidget);

      await tester.tap(_pause);
      await _pumpFrames(tester);
      expect(comics.paused, isTrue);
      expect(novels.paused, isTrue);
      expect(comics.pauseCalls, 1);
      expect(novels.pauseCalls, 1);
      expect(find.widgetWithText(TextButton, '继续'), findsOneWidget);
    });
  }

  for (final novelOnly in [true, false]) {
    testWidgets('仅有${novelOnly ? '小说' : '漫画'}任务时按有任务一侧的状态继续下载', (tester) async {
      final comics = _FakeComicDownloads(
        tasks: [
          if (!novelOnly) _comicTask('paused', ComicDownloadTaskStatus.paused),
        ],
        paused: !novelOnly,
      );
      final novels = _FakeNovelDownloads(
        tasks: [
          if (novelOnly) _novelTask('paused', NovelDownloadStatus.paused),
        ],
        paused: novelOnly,
      );
      await _pumpPage(tester, comics: comics, novels: novels);
      expect(find.widgetWithText(TextButton, '继续'), findsOneWidget);

      await tester.tap(_pause);
      await _pumpFrames(tester);
      expect(comics.resumeCalls, 1);
      expect(novels.resumeCalls, 1);
      expect(comics.paused, isFalse);
      expect(novels.paused, isFalse);
    });
  }

  testWidgets('空队列保留工具栏并禁用暂停和全选', (tester) async {
    await _pumpPage(
      tester,
      comics: _FakeComicDownloads(),
      novels: _FakeNovelDownloads(),
    );

    expect(find.text('下载队列为空'), findsOneWidget);
    expect(find.text('全部 0'), findsOneWidget);
    expect(tester.widget<TextButton>(_pause).onPressed, isNull);
    expect(tester.widget<TextButton>(_selectAll).onPressed, isNull);
    _expectToolbarInOneRow(tester);
  });

  testWidgets('大字体和取消全选长文案下工具栏仍同行且不溢出', (tester) async {
    await _pumpPage(
      tester,
      comics: _mixedComics(),
      novels: _mixedNovels(),
      width: 320,
      textScale: 1.5,
    );
    await _chooseFilter(tester, '已暂停 2');
    await tester.tap(_selectAll);
    await _pumpFrames(tester);

    expect(find.text('取消全选'), findsOneWidget);
    for (final (tooltip, icon) in [
      ('暂停下载', AppGlyph.pauseRounded),
      ('继续下载', AppGlyph.play),
      ('删除所选', AppGlyph.delete),
      ('取消', AppGlyph.close),
    ]) {
      expect(
        find.descendant(
          of: find.byTooltip(tooltip),
          matching: find.byIcon(icon),
        ),
        findsOneWidget,
      );
    }
    _expectToolbarInOneRow(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('initialTab=1 直接打开小说页，点选与滑切均按新顺序切换', (tester) async {
    await _pumpPage(
      tester,
      comics: _FakeComicDownloads(),
      novels: _FakeNovelDownloads(),
      initialTab: 1,
    );

    final tabs = tester.widget<TabBar>(find.byType(TabBar));
    expect(tabs.tabs, hasLength(3));
    expect(tabs.controller!.index, 1);
    expect(find.byType(LocalNovelsPage), findsOneWidget);
    expect(find.text('还没有本地轻小说'), findsOneWidget);
    expect(_filter, findsNothing);

    await tester.tap(find.widgetWithText(Tab, '队列'));
    await tester.pumpAndSettle();
    expect(tabs.controller!.index, 2);
    expect(find.text('下载队列为空'), findsOneWidget);
    expect(_filter, findsOneWidget);

    await tester.drag(find.byType(TabBarView), const Offset(350, 0));
    await tester.pumpAndSettle();
    expect(tabs.controller!.index, 1);
    expect(find.text('还没有本地轻小说'), findsOneWidget);
    expect(_filter, findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('默认页签仍为漫画', () {
    expect(const DownloadCenterPage().initialTab, 0);
  });

  testWidgets('超过最大索引时打开最后的队列页', (tester) async {
    await _pumpPage(
      tester,
      comics: _FakeComicDownloads(),
      novels: _FakeNovelDownloads(),
      initialTab: 99,
    );

    expect(tester.widget<TabBar>(find.byType(TabBar)).controller!.index, 2);
    expect(find.text('下载队列为空'), findsOneWidget);
    expect(_filter, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('轻小说开关关闭后只剩漫画与队列两个页签', (tester) async {
    SharedPreferences.setMockInitialValues({'nav_show_novel': true});
    await UserManager().theme.setShowNovel(false);
    addTearDown(() => UserManager().theme.setShowNovel(true));

    await _pumpPage(
      tester,
      comics: _FakeComicDownloads(),
      novels: _FakeNovelDownloads(),
      initialTab: 1,
    );

    final tabs = tester.widget<TabBar>(find.byType(TabBar));
    expect(tabs.tabs, hasLength(2));
    // 旧语义 tab=1（轻小说页）落到漫画页。
    expect(tabs.controller!.index, 0);
    expect(find.byType(LocalComicsPage), findsOneWidget);
    expect(find.text('下载队列为空'), findsNothing);

    await tester.tap(find.widgetWithText(Tab, '队列'));
    await tester.pumpAndSettle();
    expect(tabs.controller!.index, 1);
    expect(find.text('下载队列为空'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
