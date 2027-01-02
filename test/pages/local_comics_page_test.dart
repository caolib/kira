import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kira/models/chapter.dart';
import 'package:kira/models/comic.dart' hide Theme;
import 'package:kira/models/reader_settings.dart';
import 'package:kira/pages/local_comics_page.dart';
import 'package:kira/routing/app_router.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/utils/download_manager.dart';
import 'package:kira/widgets/comic_group_selector.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';
import 'comic_detail/metadata_test_support.dart';

class _ChapterSeed {
  const _ChapterSeed(this.uuid, this.name, this.group, this.order);

  final String uuid;
  final String name;
  final String group;
  final int order;
}

List<_ChapterSeed> _chapterSeeds(String group, String namePrefix, int count) =>
    [
      for (var i = 1; i <= count; i++)
        _ChapterSeed('$group-$i', '$namePrefix$i话', group, i),
    ];

class _Harness {
  _Harness(this.downloads, this.tempDir);

  final DownloadManager downloads;
  final Directory tempDir;
  ReaderExtra? opened;
  String? openedChapterUuid;
  late final GoRouter router = GoRouter(
    initialLocation: '/shelf/detail',
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(body: Text('首页')),
        routes: [
          GoRoute(
            path: 'shelf',
            builder: (_, _) => const Scaffold(body: Text('书架')),
            routes: [
              GoRoute(
                path: 'detail',
                builder: (_, _) => LocalComicDetailPage(
                  pathWord: 'comic',
                  downloads: downloads,
                ),
              ),
            ],
          ),
        ],
      ),
      rankingTestRoute,
      GoRoute(
        path: '/reader/:pathWord/:chapterUuid',
        name: AppRoutes.reader,
        builder: (_, state) {
          openedChapterUuid = state.pathParameters['chapterUuid'];
          opened = state.extra is ReaderExtra
              ? state.extra as ReaderExtra
              : null;
          return const Scaffold(body: Text('reader'));
        },
      ),
    ],
  );

  static Future<_Harness> create(
    WidgetTester tester, {
    required Map<String, String> groups,
    required List<_ChapterSeed> seeds,
    bool withPages = false,
    String? brief,
    Comic? metadata,
  }) async {
    final tempDir = Directory.systemTemp.createTempSync('local_comic_test_');
    final comic = Comic(
      name: '本地漫画',
      pathWord: 'comic',
      cover: '',
      brief: brief,
      popular: metadata?.popular ?? 0,
      datetimeUpdated: metadata?.datetimeUpdated,
      authors: metadata?.authors ?? const [],
      themes: metadata?.themes ?? const [],
      status: metadata?.status,
      region: metadata?.region,
      groups: {
        for (final entry in groups.entries)
          entry.key: ComicGroup(
            pathWord: entry.key,
            count: seeds.where((seed) => seed.group == entry.key).length,
            name: entry.value,
          ),
      },
    );
    final summaries = [
      for (final seed in seeds)
        DownloadedChapterSummary(
          chapterUuid: seed.uuid,
          chapterName: seed.name,
          chapterGroup: seed.group,
          chapterIndex: seed.order,
          chapterOrder: seed.order,
          pageCount: withPages ? 1 : 10,
          savedAt: DateTime(2026),
        ),
    ];
    late DownloadManager manager;
    // Real file I/O and preference loading must run outside the fake-async zone.
    await tester.runAsync(() async {
      final manifest = {
        'version': 1,
        'comics': {
          'comic': {
            for (final summary in summaries)
              summary.chapterUuid: summary.toJson(),
          },
        },
      };
      await File(
        '${tempDir.path}/manifest.json',
      ).writeAsString(jsonEncode(manifest));
      final comicDir = Directory('${tempDir.path}/comic');
      await comicDir.create(recursive: true);
      await File('${comicDir.path}/comic.json').writeAsString(
        jsonEncode(
          LocalComicInfo(
            comic: comic,
            coverPath: null,
            updatedAt: DateTime(2026),
          ).toJson(),
        ),
      );
      if (withPages) {
        final png = base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR4nGNgAAIAAAUAAXpeqz8AAAAASUVORK5CYII=',
        );
        for (final seed in seeds) {
          final dir = await Directory('${comicDir.path}/${seed.uuid}').create();
          final page = await File('${dir.path}/001.png').writeAsBytes(png);
          final detail = ChapterDetail(
            uuid: seed.uuid,
            index: seed.order,
            name: seed.name,
            contents: [page.path],
            isDownloaded: true,
          );
          await File(
            '${dir.path}/chapter.json',
          ).writeAsString(jsonEncode(detail.toDownloadJson()));
        }
      }
      manager = DownloadManager.forTesting(rootDirectory: tempDir);
      await manager.init();
      await ReaderSettings().initFromPrefs(
        await SharedPreferences.getInstance(),
      );
    });
    final harness = _Harness(manager, tempDir);
    addTearDown(() {
      harness.router.dispose();
      manager.dispose();
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    return harness;
  }

  static Future<void> seedHistory({
    required String group,
    required String chapterUuid,
    required String chapterName,
    int page = 3,
    int totalPage = 10,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final key = group == 'default'
        ? 'reading_history_comic'
        : 'reading_history_comic_group_$group';
    await prefs.setString(
      key,
      jsonEncode({
        'group': group,
        'comicName': '本地漫画',
        'chapterUuid': chapterUuid,
        'chapterName': chapterName,
        'page': page,
        'totalPage': totalPage,
        'updatedAt': '2026-01-01T00:00:00.000',
        'readChapterUuids': [chapterUuid],
      }),
    );
  }

  Future<void> pump(WidgetTester tester, {double textScale = 1}) async {
    await tester.pumpWidget(
      wrapWithApp(
        Router.withConfig(config: router),
        wrapInScaffold: false,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: true,
            textScaler: TextScaler.linear(textScale),
          ),
          child: child!,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }
}

void _setView(WidgetTester tester) {
  tester.view.physicalSize = const Size(400, 600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Finder _fab(String tag) => find.byWidgetPredicate(
  (widget) => widget is FloatingActionButton && widget.heroTag == tag,
);

Finder get _continueFab => _fab('local_continue_reading');
Finder get _nextFab => _fab('local_next_chapter');

String _continueLabel(WidgetTester tester) {
  final label = tester.widget<Text>(
    find.descendant(of: _continueFab, matching: find.byType(Text)),
  );
  return label.data ?? '';
}

void main() {
  setUp(() {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({
      'reader_auto_locate_last_read_chapter': false,
    });
  });
  tearDown(teardownSecureCredentialStoreForTest);

  testWidgets('单组也显示本地分组胶囊，排序与定位按钮沿用漫画规格', (tester) async {
    _setView(tester);
    final harness = await _Harness.create(
      tester,
      groups: const {'default': '默认'},
      seeds: _chapterSeeds('default', '第', 3),
    );
    await harness.pump(tester);

    expect(find.byType(ComicGroupSelector), findsOneWidget);
    expect(find.text('本地(3)'), findsOneWidget);
    expect(find.text('默认(3)'), findsNothing);
    expect(find.textContaining('本地章节'), findsNothing);

    final sort = tester.widget<FilledButton>(
      find.byKey(const ValueKey('local-comic-sort')),
    );
    final locate = tester.widget<FilledButton>(
      find.byKey(const ValueKey('local-comic-locate')),
    );
    for (final button in [sort, locate]) {
      expect(button.style!.fixedSize!.resolve({}), const Size(38, 38));
      expect(button.style!.minimumSize!.resolve({}), const Size(38, 38));
      expect(button.style!.maximumSize!.resolve({}), const Size(38, 38));
      expect(button.style!.padding!.resolve({}), EdgeInsets.zero);
    }
    final cs = Theme.of(
      tester.element(find.byKey(const ValueKey('local-comic-sort'))),
    ).colorScheme;
    expect(sort.style!.side!.resolve({})!.color, cs.outlineVariant);
    expect(locate.style!.side!.resolve({})!.color, cs.outlineVariant);
    expect(sort.style!.backgroundColor!.resolve({}), cs.surfaceContainerHigh);
    final group = find.byType(ComicGroupSelector);
    final surface = tester.widget<Material>(
      find.descendant(of: group, matching: find.byType(Material)).first,
    );
    expect((surface.shape! as StadiumBorder).side.color, cs.outlineVariant);
    expect(
      tester.getSize(find.byType(ComicGroupSelector)).width,
      greaterThan(200),
    );

    expect(
      tester.getTopLeft(find.text('第3话')).dx,
      lessThan(tester.getTopLeft(find.text('第1话')).dx),
    );
    await tester.tap(find.byKey(const ValueKey('local-comic-sort')));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('第1话')).dx,
      lessThan(tester.getTopLeft(find.text('第3话')).dx),
    );
  });

  testWidgets('默认组置顶，登记组按定义顺序、其余按章数倒序，所选组消失后回退并重读历史', (tester) async {
    _setView(tester);
    final harness = await _Harness.create(
      tester,
      groups: const {'vol2': '乙卷', 'vol1': '甲卷', 'default': '默认'},
      seeds: [
        ..._chapterSeeds('a', '短篇', 1),
        ..._chapterSeeds('vol1', '甲', 2),
        ..._chapterSeeds('vol2', '乙', 1),
        ..._chapterSeeds('z', '长篇', 3),
        ..._chapterSeeds('default', '第', 1),
      ],
    );
    await _Harness.seedHistory(
      group: 'default',
      chapterUuid: 'default-1',
      chapterName: '默认进度',
    );
    await harness.pump(tester);

    ComicGroupSelector groups() => tester.widget<ComicGroupSelector>(
      find.byKey(const ValueKey('local-comic-group')),
    );
    expect(groups().labels.keys, ['default', 'vol2', 'vol1', 'z', 'a']);
    expect(groups().selected, 'default');
    await tester.tap(find.text('乙卷(1)'));
    await tester.pumpAndSettle();
    expect(find.text('乙1话'), findsOneWidget);
    expect(_continueFab, findsNothing);

    await tester.runAsync(
      () => harness.downloads.deleteChapters('comic', ['vol2-1']),
    );
    await tester.pumpAndSettle();
    expect(find.text('乙卷(1)'), findsNothing);
    expect(groups().selected, 'default');
    expect(find.text('第1话'), findsOneWidget);
    expect(_continueLabel(tester), '默认进度 · 3/10');
  });

  testWidgets('删除最后一组时多次下载通知只从详情返回书架一次', (tester) async {
    _setView(tester);
    final harness = await _Harness.create(
      tester,
      groups: const {'extra': '番外'},
      seeds: _chapterSeeds('extra', '番外第', 1),
      withPages: true,
    );
    await harness.pump(tester);
    expect(find.text('番外第1话'), findsOneWidget);

    // 同一批删除在单章清理和批次收尾时都会通知，此时详情还没有卸载。
    await tester.runAsync(
      () => harness.downloads.deleteChapters('comic', ['extra-1']),
    );
    await tester.pumpAndSettle();
    expect(harness.downloads.localComicCount, 0);
    expect(find.byType(LocalComicDetailPage), findsNothing);
    expect(find.text('书架'), findsOneWidget);
    expect(harness.router.canPop(), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('多分组切换按真实组读取续读记录', (tester) async {
    _setView(tester);
    final harness = await _Harness.create(
      tester,
      groups: const {'default': '默认', 'vol1': '单行本'},
      seeds: [
        ..._chapterSeeds('default', '第', 2),
        ..._chapterSeeds('vol1', '单行本第', 2),
      ],
    );
    await _Harness.seedHistory(
      group: 'default',
      chapterUuid: 'default-1',
      chapterName: '默认第一话',
    );
    await _Harness.seedHistory(
      group: 'vol1',
      chapterUuid: 'vol1-2',
      chapterName: '单行本末话',
    );
    await harness.pump(tester);

    expect(find.text('本地(2)'), findsOneWidget);
    expect(find.text('单行本(2)'), findsOneWidget);
    expect(find.text('第1话'), findsOneWidget);
    expect(find.text('单行本末话'), findsNothing);
    expect(_continueLabel(tester), contains('默认第一话'));

    await tester.tap(find.text('单行本(2)'));
    await tester.pumpAndSettle();

    expect(find.text('第1话'), findsNothing);
    expect(find.text('单行本第1话'), findsOneWidget);
    expect(_continueLabel(tester), contains('单行本末话'));
    expect(_continueLabel(tester), isNot(contains('默认第一话')));
  });

  testWidgets('本地详情标签保留非字符串地区、作者筛选、作品跳转、名称回退和缺失路径提示', (tester) async {
    _setView(tester);
    final harness = await _Harness.create(
      tester,
      groups: const {},
      seeds: _chapterSeeds('default', '第', 1),
      metadata: taggedComic('comic', region: 123),
    );
    await harness.pump(tester);
    await checkComicTags(tester, harness.router);
  });

  testWidgets('本地续读和下一话仅截断显示的字符簇，空名不替换为下一话', (tester) async {
    _setView(tester);
    tester.view.physicalSize = const Size(700, 900);
    const long = ' 123456789👩‍💻尾 ';
    const short = '123456789👩‍💻...';
    final harness = await _Harness.create(
      tester,
      groups: const {'default': '默认'},
      seeds: const [
        _ChapterSeed('a', '第一话', 'default', 1),
        _ChapterSeed('b', long, 'default', 2),
        _ChapterSeed('c', '', 'default', 3),
      ],
    );
    Future<void> read(String id, String name) => _Harness.seedHistory(
      group: 'default',
      chapterUuid: id,
      chapterName: name,
      page: 9,
    );
    await read('a', ' ');
    await harness.pump(tester);
    expect(_continueLabel(tester), '9/10');
    expect(
      find.descendant(of: _nextFab, matching: find.text(short)),
      findsOneWidget,
    );
    await tester.tap(_nextFab);
    await tester.pumpAndSettle();
    expect(harness.opened?.chapterName, long);
    await read('b', long);
    harness.router.pop();
    await tester.pumpAndSettle();
    expect(_continueLabel(tester), '$short · 9/10');
    expect(
      find.descendant(of: _nextFab, matching: find.text('')),
      findsOneWidget,
    );
  });

  testWidgets('切组续读携带历史页，返回后 8/10 到 9/10 才出现本组下一话且从首页读', (tester) async {
    _setView(tester);
    tester.view.physicalSize = const Size(560, 800);
    final harness = await _Harness.create(
      tester,
      groups: const {'default': '默认', 'vol1': '单行本'},
      seeds: [
        ..._chapterSeeds('default', '第', 2),
        ..._chapterSeeds('vol1', '卷', 2),
      ],
    );
    await _Harness.seedHistory(
      group: 'default',
      chapterUuid: 'default-1',
      chapterName: '单页章',
      page: 1,
      totalPage: 1,
    );
    Future<void> saveVolumePage(int page) => _Harness.seedHistory(
      group: 'vol1',
      chapterUuid: 'vol1-1',
      chapterName: '卷一',
      page: page,
    );
    await saveVolumePage(8);
    await harness.pump(tester);
    expect(_continueLabel(tester), '单页章');
    expect(_nextFab, findsOneWidget);

    await tester.tap(find.text('单行本(2)'));
    await tester.pumpAndSettle();
    expect(_continueLabel(tester), '卷一 · 8/10');
    expect(_nextFab, findsNothing);
    await tester.tap(_continueFab);
    await tester.pumpAndSettle();
    expect(harness.openedChapterUuid, 'vol1-1');
    expect(harness.opened?.group, 'vol1');
    expect(harness.opened?.chapterName, '卷一');
    expect(harness.opened?.initialPage, 8);

    await saveVolumePage(9);
    harness.router.pop();
    await tester.pumpAndSettle();
    expect(_continueLabel(tester), '卷一 · 9/10');
    await tester.tap(_nextFab);
    await tester.pumpAndSettle();
    expect(harness.openedChapterUuid, 'vol1-2');
    expect(harness.opened?.group, 'vol1');
    expect(harness.opened?.chapterName, '卷2话');
    expect(harness.opened?.initialPage, 1);

    await _Harness.seedHistory(
      group: 'vol1',
      chapterUuid: 'vol1-2',
      chapterName: '末话',
      page: 10,
    );
    harness.router.pop();
    await tester.pumpAndSettle();
    expect(_continueLabel(tester), '末话 · 10/10');
    expect(_nextFab, findsNothing);
  });

  testWidgets('全选并确认删除仅移除当前组，重载后番外三章仍可离线读取', (tester) async {
    _setView(tester);
    final extras = _chapterSeeds('extra', '番外第', 3);
    final harness = await _Harness.create(
      tester,
      groups: const {'default': '默认', 'extra': '番外'},
      seeds: [..._chapterSeeds('default', '第', 2), ...extras],
      withPages: true,
    );
    await harness.pump(tester);
    await tester.tap(find.byTooltip('管理章节'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('全选'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('删除'));
    await tester.pumpAndSettle();
    expect(find.text('确定删除选中的 2 个章节吗？'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await tester.pumpAndSettle();
    // 交替交付磁盘和 fake async 回调，等整批删除完成再重读清单。
    final done = find.text('已删除 2 个章节');
    for (var i = 0; i < 50 && done.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    expect(done, findsOneWidget);
    expect(find.text('本地(2)'), findsNothing);
    expect(find.text('番外(3)'), findsOneWidget);
    await tester.runAsync(() async {
      final reloaded = DownloadManager.forTesting(
        rootDirectory: harness.tempDir,
      );
      addTearDown(reloaded.dispose);
      await reloaded.init();
      expect(
        reloaded.downloadedChapterIds('comic'),
        extras.map((s) => s.uuid).toSet(),
      );
      for (final seed in extras) {
        final chapter = await reloaded.getDownloadedChapterDetail(
          'comic',
          seed.uuid,
        );
        expect(chapter?.name, seed.name);
        expect(await File(chapter!.contents.single).readAsBytes(), isNotEmpty);
      }
    });
    await tester.pump(const Duration(seconds: 2));
    await tester.tap(find.text('番外第1话'));
    await tester.pumpAndSettle();
    expect(harness.opened?.group, 'extra');
    expect(tester.takeException(), isNull);
  });

  testWidgets('管理章节时切组清空隐藏选择，并可在新组全选', (tester) async {
    _setView(tester);
    final harness = await _Harness.create(
      tester,
      groups: const {'default': '默认', 'extra': '番外'},
      seeds: [
        ..._chapterSeeds('default', '第', 2),
        ..._chapterSeeds('extra', '番外第', 3),
      ],
    );
    await harness.pump(tester);
    await tester.longPress(find.text('第1话'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('番外(3)'));
    await tester.pumpAndSettle();
    expect(find.text('已选 0 章'), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(find.widgetWithIcon(IconButton, AppGlyph.delete))
          .onPressed,
      isNull,
    );
    await tester.tap(find.byTooltip('全选'));
    await tester.pumpAndSettle();
    expect(find.text('已选 3 章'), findsOneWidget);
    await tester.tap(find.text('本地(2)'));
    await tester.pumpAndSettle();
    expect(find.text('已选 0 章'), findsOneWidget);
    expect(find.byIcon(AppGlyph.checkCircleFilled), findsNothing);
  });

  testWidgets('开启定位立即滚到本组上次章节，关闭后同步偏好', (tester) async {
    _setView(tester);
    final harness = await _Harness.create(
      tester,
      groups: const {'default': '默认', 'vol1': '单行本'},
      seeds: [
        ..._chapterSeeds('default', '第', 40),
        ..._chapterSeeds('vol1', '单行本第', 40),
      ],
    );
    await _Harness.seedHistory(
      group: 'default',
      chapterUuid: 'default-40',
      chapterName: '第40话',
    );
    await _Harness.seedHistory(
      group: 'vol1',
      chapterUuid: 'vol1-31',
      chapterName: '单行本第31话',
    );
    await harness.pump(tester);

    await tester.tap(find.byKey(const ValueKey('local-comic-locate')));
    await tester.pumpAndSettle();
    expect(ReaderSettings().autoLocateLastReadChapter, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('reader_auto_locate_last_read_chapter'), isTrue);

    await tester.tap(find.text('单行本(40)'));
    await tester.pumpAndSettle();
    final target = find.text('单行本第31话').first;
    expect(target, findsOneWidget);
    final rect = tester.getRect(target);
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(600));
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('减少动画时直接跳到倒序网格末行，定位描边在 1.5 秒后消失', (tester) async {
    _setView(tester);
    final harness = await _Harness.create(
      tester,
      groups: const {'default': '默认'},
      seeds: _chapterSeeds('default', '第', 97),
    );
    await _Harness.seedHistory(
      group: 'default',
      chapterUuid: 'default-1',
      chapterName: '第1话',
    );
    await harness.pump(tester);
    final position = Scrollable.of(
      tester.element(find.byType(SliverGrid)),
    ).position;
    final target = find.widgetWithText(AnimatedContainer, '第1话');
    expect(target, findsNothing);

    await tester.tap(find.byKey(const ValueKey('local-comic-locate')));
    // 只完成偏好回写、帧后定位和重建，不推进动画时钟。
    await tester.pump();
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(position.pixels, position.maxScrollExtent);
    expect(target.hitTestable(), findsOneWidget);

    double highlightAlpha() {
      final card = tester.widget<AnimatedContainer>(target);
      final decoration = card.foregroundDecoration! as BoxDecoration;
      return decoration.border!.top.color.a;
    }

    expect(highlightAlpha(), 1);
    await tester.pump(const Duration(milliseconds: 1499));
    expect(highlightAlpha(), 1);
    await tester.pump(const Duration(milliseconds: 1));
    expect(highlightAlpha(), 0);
    expect(_continueLabel(tester), contains('第1话'));
  });

  testWidgets('待定位时快速切组不滚到旧组，管理态切回也不触发定位', (tester) async {
    _setView(tester);
    final harness = await _Harness.create(
      tester,
      groups: const {'default': '默认', 'extra': '番外'},
      seeds: [
        ..._chapterSeeds('default', '第', 97),
        ..._chapterSeeds('extra', '番外第', 97),
      ],
    );
    await _Harness.seedHistory(
      group: 'default',
      chapterUuid: 'default-1',
      chapterName: '第1话',
    );
    await harness.pump(tester);
    final position = Scrollable.of(
      tester.element(find.byType(SliverGrid)),
    ).position;
    await tester.tap(find.byKey(const ValueKey('local-comic-locate')));
    await tester.pump();
    await tester.tap(find.text('番外(97)'));
    await tester.pumpAndSettle();
    expect(ReaderSettings().autoLocateLastReadChapter, isTrue);
    expect(position.pixels, 0);
    expect(_continueFab, findsNothing);

    await tester.tap(find.widgetWithIcon(IconButton, AppGlyph.checklist));
    await tester.pumpAndSettle();
    await tester.tap(find.text('本地(97)'));
    await tester.pumpAndSettle();
    expect(_continueLabel(tester), contains('第1话'));
    expect(find.text('已选 0 章'), findsOneWidget);
    expect(position.pixels, 0);
  });

  testWidgets('无阅读记录时开启定位不弹错误提示', (tester) async {
    _setView(tester);
    final harness = await _Harness.create(
      tester,
      groups: const {'default': '默认'},
      seeds: _chapterSeeds('default', '第', 3),
    );
    await harness.pump(tester);

    final locate = find.byKey(const ValueKey('local-comic-locate'));
    void expectLocate(bool enabled) {
      expect(
        find.byTooltip(enabled ? '关闭自动定位上次阅读章节' : '开启自动定位上次阅读章节'),
        findsOneWidget,
      );
      expect(
        find.ancestor(
          of: locate,
          matching: find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.toggled == enabled,
          ),
        ),
        findsOneWidget,
      );
    }

    expectLocate(false);
    await tester.tap(locate);
    await tester.pumpAndSettle();
    expect(ReaderSettings().autoLocateLastReadChapter, isTrue);
    expectLocate(true);
    expect(find.byType(SnackBar), findsNothing);

    await tester.tap(locate);
    await tester.pumpAndSettle();
    expect(ReaderSettings().autoLocateLastReadChapter, isFalse);
    expectLocate(false);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('reader_auto_locate_last_read_chapter'), isFalse);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('从真实分组进入阅读器时携带分组', (tester) async {
    _setView(tester);
    final harness = await _Harness.create(
      tester,
      groups: const {'default': '默认', 'vol1': '单行本'},
      seeds: [
        ..._chapterSeeds('default', '第', 2),
        ..._chapterSeeds('vol1', '单行本第', 2),
      ],
    );
    await _Harness.seedHistory(
      group: 'vol1',
      chapterUuid: 'vol1-2',
      chapterName: '单行本末话',
    );
    await harness.pump(tester);

    await tester.tap(find.text('单行本(2)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('单行本第1话'));
    await tester.pumpAndSettle();

    expect(harness.opened, isNotNull);
    expect(harness.opened!.group, 'vol1');
    expect(harness.opened!.chapterName, '单行本第1话');
  });

  testWidgets('窄屏共用滚动并折叠简介，横屏自动展开且左右栏独立滚动', (tester) async {
    _setView(tester);
    const brief = '第一行\n第二行\n第三行\n第四行';
    final harness = await _Harness.create(
      tester,
      groups: const {'default': '默认'},
      seeds: _chapterSeeds('default', '第', 60),
      brief: brief,
    );
    await harness.pump(tester);
    final description = find.text(brief);
    final chapters = find.text('本地(60)');
    expect(tester.widget<Text>(description).maxLines, 3);
    expect(find.byType(CustomScrollView), findsOneWidget);
    expect(
      tester.getBottomLeft(description).dy,
      lessThan(tester.getTopLeft(chapters).dy),
    );

    tester.view.physicalSize = const Size(960, 540);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(description).maxLines, isNull);
    expect(find.byType(CustomScrollView), findsNWidgets(2));
    expect(
      tester.getTopRight(description).dx,
      lessThan(tester.getTopLeft(chapters).dx),
    );
    final before = tester.getRect(description);
    await tester.drag(find.text('第60话'), const Offset(0, -250));
    await tester.pumpAndSettle();
    expect(find.text('第60话').hitTestable(), findsNothing);
    expect(tester.getRect(description), before);
    expect(tester.takeException(), isNull);
  });

  testWidgets('单组胶囊填满左侧宽度，窄屏大字体不溢出', (tester) async {
    _setView(tester);
    tester.view.physicalSize = const Size(320, 700);
    final harness = await _Harness.create(
      tester,
      groups: const {'default': '默认'},
      seeds: _chapterSeeds('default', '第', 2),
    );
    await harness.pump(tester, textScale: 2);

    final group = find.byType(ComicGroupSelector);
    expect(group, findsOneWidget);
    expect(tester.getSize(group).width, greaterThan(150));
    expect(
      tester.getSize(find.widgetWithText(TextButton, '本地(2)')).width,
      tester.getSize(group).width,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('多真实分组可横向滚动，大字体不溢出且小按钮保持规格', (tester) async {
    _setView(tester);
    tester.view.physicalSize = const Size(320, 700);
    final harness = await _Harness.create(
      tester,
      groups: const {'default': '默认', 'vol1': '单行本', 'vol2': '超长真实分组名'},
      seeds: [
        ..._chapterSeeds('default', '第', 2),
        ..._chapterSeeds('vol1', '单行本第', 2),
        ..._chapterSeeds('vol2', '长组第', 2),
      ],
    );
    await harness.pump(tester, textScale: 2);

    final short = find.widgetWithText(TextButton, '本地(2)');
    final long = find.widgetWithText(TextButton, '超长真实分组名(2)');
    expect(
      tester.getSize(long).width,
      greaterThan(tester.getSize(short).width),
    );
    expect(tester.getSize(long).height, tester.getSize(short).height);
    expect(long.hitTestable(), findsNothing);
    await tester.ensureVisible(find.text('单行本(2)'));
    await tester.tap(find.text('单行本(2)'));
    await tester.pumpAndSettle();
    expect(find.text('单行本第1话'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final sort = tester.widget<FilledButton>(
      find.byKey(const ValueKey('local-comic-sort')),
    );
    expect(sort.style!.fixedSize!.resolve({}), const Size(38, 38));
    expect(sort.style!.padding!.resolve({}), EdgeInsets.zero);
  });
}
