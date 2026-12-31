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
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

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
  late final GoRouter router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) =>
            LocalComicDetailPage(pathWord: 'comic', downloads: downloads),
      ),
      GoRoute(
        path: '/reader/:pathWord/:chapterUuid',
        name: AppRoutes.reader,
        builder: (_, state) {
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
  }) async {
    final tempDir = Directory.systemTemp.createTempSync('local_comic_test_');
    final comic = Comic(
      name: '本地漫画',
      pathWord: 'comic',
      cover: '',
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
        'page': 3,
        'totalPage': 10,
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

Finder get _continueFab => find.byWidgetPredicate(
  (widget) =>
      widget is FloatingActionButton &&
      widget.heroTag == 'local_continue_reading',
);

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

    expect(find.byType(SegmentedButton<String>), findsOneWidget);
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
    final group = tester.widget<SegmentedButton<String>>(
      find.byType(SegmentedButton<String>),
    );
    expect(group.style!.side!.resolve({})!.color, cs.outlineVariant);
    expect(group.expandedInsets, EdgeInsets.zero);
    expect(
      tester.getSize(find.byType(SegmentedButton<String>)).width,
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

  testWidgets('无阅读记录时开启定位不弹错误提示', (tester) async {
    _setView(tester);
    final harness = await _Harness.create(
      tester,
      groups: const {'default': '默认'},
      seeds: _chapterSeeds('default', '第', 3),
    );
    await harness.pump(tester);

    final locate = find.byKey(const ValueKey('local-comic-locate'));
    await tester.tap(locate);
    await tester.pumpAndSettle();
    expect(ReaderSettings().autoLocateLastReadChapter, isTrue);
    expect(find.byType(SnackBar), findsNothing);

    await tester.tap(locate);
    await tester.pumpAndSettle();
    expect(ReaderSettings().autoLocateLastReadChapter, isFalse);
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

  testWidgets('单组胶囊填满左侧宽度，窄屏大字体不溢出', (tester) async {
    _setView(tester);
    tester.view.physicalSize = const Size(320, 700);
    final harness = await _Harness.create(
      tester,
      groups: const {'default': '默认'},
      seeds: _chapterSeeds('default', '第', 2),
    );
    await harness.pump(tester, textScale: 2);

    final group = find.byType(SegmentedButton<String>);
    expect(group, findsOneWidget);
    expect(
      tester.widget<SegmentedButton<String>>(group).expandedInsets,
      EdgeInsets.zero,
    );
    expect(tester.getSize(group).width, greaterThan(150));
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

    final group = find.byType(SegmentedButton<String>);
    expect(
      tester.widget<SegmentedButton<String>>(group).expandedInsets,
      isNull,
    );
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
