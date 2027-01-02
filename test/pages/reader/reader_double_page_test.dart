import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/api/api_client.dart';
import 'package:kira/api/manga/manga_api.dart';
import 'package:kira/models/chapter.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/pages/reader/reader_long_press_zoom.dart';
import 'package:kira/pages/reader_page.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/utils/bookmark_store.dart';
import 'package:kira/utils/double_page_layout.dart';
import 'package:kira/utils/reading_history.dart';
import 'package:kira/widgets/pinch_zoomable.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../test_helpers.dart';

class _ReaderApi extends Fake implements ApiClient {
  _ReaderApi(this.manga);

  @override
  final MangaApi manga;
}

class _ReaderMangaApi extends Fake implements MangaApi {
  _ReaderMangaApi(this.chapters, {this.failing = const {}});

  final Map<String, ChapterDetail> chapters;
  final Set<String> failing;
  final requestedChapters = <String>[];

  @override
  Future<ChapterDetail> getChapterDetail(
    String pathWord,
    String chapterUuid, {
    bool forceRefresh = false,
  }) async {
    requestedChapters.add(chapterUuid);
    if (failing.contains(chapterUuid)) {
      throw Exception('boom');
    }
    return chapters[chapterUuid]!;
  }
}

ChapterDetail _chapter(
  String uuid, {
  String? prev,
  String? next,
  int pages = 1,
  bool downloaded = true,
  List<String>? contents,
}) {
  return ChapterDetail(
    uuid: uuid,
    index: 0,
    name: uuid,
    prev: prev,
    next: next,
    contents:
        contents ??
        List.filled(pages, File('assets/ic_launcher.png').absolute.path),
    isDownloaded: downloaded,
  );
}

/// 当前上屏的 PageView 控制器（分组变化时会换新控制器，必须每次重新取）。
PageController _controller(WidgetTester tester) {
  return tester.widget<PageView>(find.byType(PageView)).controller!;
}

/// 测试用临时目录（setUpAll 里创建，供生成的测试图片落盘）。
late Directory _tempDirectory;

/// setUpAll 里预生成的测试图：竖页与横向跨页大图。
///
/// `Picture.toImage` 依赖真实事件循环，只能放在 setUpAll（testWidgets 的
/// 假时钟区域内 await 它会永远挂住）。
late String _portraitPath;
late String _widePath;

/// 生成指定像素尺寸的纯色 PNG 落盘，用来模拟「竖页」与「横向跨页大图」。
///
/// 双页排版靠真实宽高比决定并排宽度与是否独占跨页，正方形图标测不出来。
Future<String> _pageImage(int width, int height) async {
  final path = '${_tempDirectory.path}/page_${width}x$height.png';
  final existing = File(path);
  if (await existing.exists()) return existing.absolute.path;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    Paint()..color = const Color(0xFF2E7D32),
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  picture.dispose();
  image.dispose();
  await existing.writeAsBytes(data!.buffer.asUint8List());
  return existing.absolute.path;
}

/// 等图片解码、尺寸解析与随后的重排都跑完。
Future<void> _settleImages(WidgetTester tester) async {
  for (var round = 0; round < 8; round++) {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 40));
    });
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

Future<void> _pumpUntilPageView(WidgetTester tester) async {
  for (var attempt = 0; attempt < 10; attempt++) {
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    if (find.byType(PageView).evaluate().isNotEmpty) return;
  }
  fail('阅读器没有进入翻页模式');
}

Future<UserManager> _openDoublePageReader(
  WidgetTester tester, {
  required Map<String, ChapterDetail> chapters,
  String chapterUuid = 'only',
  int initialPage = 1,
  bool coverAlone = true,
  int direction = 0,
  Set<String> failing = const {},
  bool doublePage = true,
  _ReaderMangaApi? manga,
}) async {
  ApiClient.setTestInstance(
    _ReaderApi(manga ?? _ReaderMangaApi(chapters, failing: failing)),
  );
  final user = UserManager();
  await user.init();
  await user.setReaderMode(1);
  await user.setReaderScrollDirection(direction);
  await user.setReaderContinuousReading(true);
  await user.setReaderDoublePage(doublePage);
  await user.setReaderDoublePageCoverAlone(coverAlone);

  await tester.pumpWidget(
    wrapWithApp(
      Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ReaderPage(
                pathWord: 'reader-double-test',
                comicName: '测试漫画',
                group: 'default',
                chapterUuid: chapterUuid,
                chapterName: chapterUuid,
                initialPage: initialPage,
              ),
            ),
          ),
          child: const Text('打开阅读器'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('打开阅读器'));
  await _pumpUntilPageView(tester);
  expect(find.byType(ReaderPage), findsOneWidget);
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
  });
  await tester.pumpAndSettle();
  return user;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ApiClient originalApi;
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');

  setUpAll(() async {
    _tempDirectory = await Directory.systemTemp.createTemp(
      'kira-reader-double-',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          pathProvider,
          (_) async => _tempDirectory.path,
        );
    _portraitPath = await _pageImage(1200, 1700);
    _widePath = await _pageImage(2400, 1200);
  });

  tearDownAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProvider, null);
    await _tempDirectory.delete(recursive: true);
  });

  setUp(() async {
    await ReadingHistory.flush();
    SharedPreferences.setMockInitialValues({});
    setupSecureCredentialStoreForTest();
    BookmarkStore().debugReset();
    originalApi = ApiClient();
    UserManager().reader.resetPrefsCache();
    await UserManager().reader.initFromPrefs(
      await SharedPreferences.getInstance(),
    );
  });

  tearDown(() async {
    await ReadingHistory.flush();
    BookmarkStore().debugReset();
    ApiClient.setTestInstance(originalApi);
    teardownSecureCredentialStoreForTest();
  });

  testWidgets('非首页续读：initialPage 成为跨页首页，不丢那一页', (tester) async {
    // 20 页 + 首图单页：自然分组是 [0] [1,2] [3,4] [5,6] [7,8] [9,10]…。
    // 续读传入第 11 页（下标 10）后，它被登记为锚点：下标 9 拆成落单页，
    // 跨页 6 以第 11 页开头，页码也直接沿用 11，不再被改写成 10。
    await _openDoublePageReader(
      tester,
      chapters: {'only': _chapter('only', pages: 20)},
      initialPage: 11,
    );

    expect(_controller(tester).page, 6);
    expect(tester.widget<Slider>(find.byType(Slider)).value, 11);
  });

  testWidgets('关闭「首图单独成页」后画面与页码同步重定位', (tester) async {
    // 20 页 + 首图单页，滑到第 4 页（下标 3）落在 [3,4] → 跨页 2。
    final user = await _openDoublePageReader(
      tester,
      chapters: {'only': _chapter('only', pages: 20)},
    );
    tester.widget<Slider>(find.byType(Slider)).onChanged!(4);
    await tester.pumpAndSettle();
    expect(_controller(tester).page, 2);
    expect(tester.widget<Slider>(find.byType(Slider)).value, 4);

    // 取消首图单页后 [0,1] [2,3]：同一个第 4 页落在跨页 1，跨页首页是第 3 页。
    await user.setReaderDoublePageCoverAlone(false);
    await tester.pumpAndSettle();

    expect(_controller(tester).page, 1);
    expect(tester.widget<Slider>(find.byType(Slider)).value, 3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('滑块选择同一跨页第二页时按跨页首页记录页码', (tester) async {
    await _openDoublePageReader(
      tester,
      chapters: {'only': _chapter('only', pages: 20)},
      coverAlone: false,
    );
    expect(tester.widget<Slider>(find.byType(Slider)).value, 1);

    // 无首图单页：跨页是 [0,1] [2,3] …。滑到第 4 页（下标 3）仍属跨页 1，
    // 页码、书签与历史都必须记成跨页首页的第 3 页，而不是 4。
    tester.widget<Slider>(find.byType(Slider)).onChanged!(4);
    await tester.pumpAndSettle();

    expect(_controller(tester).page, 1);
    expect(tester.widget<Slider>(find.byType(Slider)).value, 3);
  });

  test('横向大图独占跨页，不影响前后单页配对', () {
    // 5 页，第 2 页（下标 1）本身已是横向跨页大图。
    final layout = DoublePageLayout.fromPageCounts([5], widePages: {(0, 1)});

    expect(layout.spreadCount, 4);
    expect(layout.pagesInSpread(0).single.imageIndex, 0);
    expect(layout.pagesInSpread(1).single.imageIndex, 1);
    // 大图之后的单页继续两两配对，不会因为大图插入而错位。
    expect(
      [for (final page in layout.pagesInSpread(2)) page.imageIndex],
      [2, 3],
    );
    expect(layout.pagesInSpread(3).single.imageIndex, 4);
    expect(layout.spreadIndexOf(0, 4), 3);
  });

  testWidgets('刷新章节后仍停在原跨页', (tester) async {
    await _openDoublePageReader(
      tester,
      chapters: {'only': _chapter('only', pages: 20)},
      initialPage: 11,
    );
    expect(_controller(tester).page, 6);

    // 轻点屏幕中间唤出工具栏（单击要等双击超时后才回调）。
    await tester.tapAt(const Offset(400, 300));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(AppGlyph.refresh));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();

    // 刷新沿用 previousPage，双页下必须换算回同一个跨页；这一轮重载还会
    // 命中图片缓存（尺寸解析同步回调），不能在布局阶段抛 setState 异常。
    expect(_controller(tester).page, 6);
    expect(tester.widget<Slider>(find.byType(Slider)).value, 11);
    expect(tester.takeException(), isNull);
  });

  testWidgets('跨页内两根手指可以捏合缩放并锁定翻页', (tester) async {
    await _openDoublePageReader(
      tester,
      chapters: {'only': _chapter('only', pages: 20)},
    );
    // 两页并排时整组共用一个缩放手势容器，否则左右页各拿一根指针、无法识别。
    final pinch = find.byType(PinchZoomable);
    expect(pinch, findsWidgets);

    final center = tester.getCenter(find.byType(PinchZoomable).first);
    final left = await tester.startGesture(
      center + const Offset(-60, 0),
      pointer: 1,
    );
    final right = await tester.startGesture(
      center + const Offset(60, 0),
      pointer: 2,
    );
    await left.moveBy(const Offset(-60, 0));
    await right.moveBy(const Offset(60, 0));
    await tester.pump();
    await left.up();
    await right.up();
    await tester.pumpAndSettle();

    // 放大后翻页手势被锁住，避免缩放过程中滑走。
    expect(
      tester.widget<PageView>(find.byType(PageView)).physics,
      isA<NeverScrollableScrollPhysics>(),
    );
  });

  testWidgets('下一话加载失败时停留在当前跨页', (tester) async {
    final manga = _ReaderMangaApi(
      {
        'only': _chapter('only', next: 'boom', pages: 2),
        'boom': _chapter('boom', pages: 2, downloaded: false),
      },
      failing: {'boom'},
    );
    await _openDoublePageReader(
      tester,
      chapters: const {},
      manga: manga,
      failing: {'boom'},
    );

    final pageViewSize = tester.getSize(find.byType(PageView));
    final rightTap = Offset(
      pageViewSize.width * 0.9,
      pageViewSize.height * 0.5,
    );
    // 图片手势同时注册了双击，单击要等双击超时后才回调，须显式推进时间。
    await tester.tapAt(rightTap);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(_controller(tester).page, 1);

    // 再往前翻：加载下一话失败，必须留在原跨页，不能跳回本章首页。
    await tester.tapAt(rightTap);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();

    expect(manga.requestedChapters, contains('boom'));
    expect(_controller(tester).page, 1);
    expect(find.byType(ReaderPage), findsOneWidget);
  });

  testWidgets('续读目标页本身是横向大图时仍停在那张图', (tester) async {
    // 20 页，第 11 页（下标 10）就是横向跨页大图。
    final contents = [
      for (var i = 0; i < 20; i++) i == 10 ? _widePath : _portraitPath,
    ];

    await _openDoublePageReader(
      tester,
      chapters: {'only': _chapter('only', pages: 20, contents: contents)},
      initialPage: 11,
    );
    await _settleImages(tester);

    // 锚点让第 11 页成为跨页 6 的首页；解码发现它是大图后只把内容换成
    // 「独占整屏」，落点不能挪到相邻页（旧代码会落到第 10 页那一屏）。
    expect(_controller(tester).page, 6);
    expect(tester.widget<Slider>(find.byType(Slider)).value, 11);
    expect(tester.takeException(), isNull);
    // 大图铺满整屏：图片构件宽度等于视口宽度。
    final viewport = tester.getSize(find.byType(PageView));
    final wideBox = tester.getSize(
      find.descendant(
        of: find.byKey(const ValueKey('reader-image-only-10')),
        matching: find.byType(Image),
      ),
    );
    expect(wideBox.width, closeTo(viewport.width, 1));
  });

  testWidgets('横图前的落单竖页贴左，空白侧提示不拦截翻页', (tester) async {
    // 11 页 + 不启用「首图单独成页」：自然分组 [0,1] [2,3] [4,5] [6,7]…
    // 下标 5 是横向大图，解码后它独占一屏，下标 4 就成了落单的竖页。
    final contents = [
      for (var i = 0; i < 11; i++) i == 5 ? _widePath : _portraitPath,
    ];

    await _openDoublePageReader(
      tester,
      chapters: {'only': _chapter('only', pages: 11, contents: contents)},
      coverAlone: false,
    );
    tester.widget<Slider>(find.byType(Slider)).onChanged!(5);
    await _settleImages(tester);

    // 落单的第 4 页独占跨页 2（[0,1] [2,3] [4] [5] [6,7]…）。
    expect(_controller(tester).page, 2);
    final loneBox = tester.getSize(
      find.descendant(
        of: find.byKey(const ValueKey('reader-image-only-4')),
        matching: find.byType(Image),
      ),
    );
    final loneOrigin = tester.getTopLeft(
      find.byKey(const ValueKey('reader-image-only-4')),
    );
    // 竖页只占两个等宽槽位之一（1200×1700 的图在 800×600 视口约 400 宽），
    // 左到右阅读时贴在左边缘，右侧留空白。
    expect(loneBox.width, closeTo(400, 3));
    expect(loneOrigin.dx, closeTo(0, 3));
    final hint = tester.getCenter(find.text('下一页是横图'));
    expect(hint.dx, closeTo(600, 3));
    await tester.tapAt(hint);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(_controller(tester).page, 3);
    expect(tester.widget<Slider>(find.byType(Slider)).value, 6);
  });

  testWidgets('右到左阅读时落单竖页贴在右边缘，横图提示在左侧', (tester) async {
    final contents = [
      for (var i = 0; i < 11; i++) i == 5 ? _widePath : _portraitPath,
    ];

    await _openDoublePageReader(
      tester,
      chapters: {'only': _chapter('only', pages: 11, contents: contents)},
      coverAlone: false,
      direction: 1,
    );
    tester.widget<Slider>(find.byType(Slider)).onChanged!(5);
    await _settleImages(tester);

    expect(_controller(tester).page, 2);
    final loneOrigin = tester.getTopLeft(
      find.byKey(const ValueKey('reader-image-only-4')),
    );
    // 800 宽的视口里占满右侧槽位：起点在 400 附近，左侧留空白。
    expect(loneOrigin.dx, closeTo(400, 3));
    expect(tester.getCenter(find.text('下一页是横图')).dx, closeTo(200, 3));
  });

  testWidgets('横图紧接单独封面时不提示，横图、正常双页和章末落单也不提示', (tester) async {
    // [封面] [横图] [竖页, 竖页] [章末竖页]。
    await _openDoublePageReader(
      tester,
      chapters: {
        'only': _chapter(
          'only',
          contents: [
            _portraitPath,
            _widePath,
            _portraitPath,
            _portraitPath,
            _portraitPath,
          ],
        ),
      },
    );
    await _settleImages(tester);
    expect(find.text('下一页是横图'), findsNothing);
    tester.widget<Slider>(find.byType(Slider)).onChanged!(5);
    await _settleImages(tester);
    expect(_controller(tester).page, 3);
    expect(find.text('下一页是横图'), findsNothing);
  });

  testWidgets('当前页加载失败，即使下一页已确认为横图也不提示', (tester) async {
    final missing = File('${_tempDirectory.path}/missing-portrait.png');
    await _openDoublePageReader(
      tester,
      chapters: {
        'only': _chapter('only', contents: [missing.absolute.path, _widePath]),
      },
      coverAlone: false,
    );
    await _settleImages(tester);
    expect(find.text('下一页是横图'), findsNothing);
  });

  testWidgets('本地图片持续解析失败时不会反复重排', (tester) async {
    // 全部指向不存在的文件：尺寸解析必然失败，旧实现会「失败→重建→再请求」
    // 无界循环，pumpAndSettle 永远等不到静止。
    final missing = [
      for (var i = 0; i < 20; i++)
        File('${_tempDirectory.path}/missing-$i.png').absolute.path,
    ];

    await _openDoublePageReader(
      tester,
      chapters: {'only': _chapter('only', pages: 20, contents: missing)},
      initialPage: 11,
    );
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 20),
    );

    expect(_controller(tester).page, 6);
    expect(tester.widget<Slider>(find.byType(Slider)).value, 11);
    expect(find.byType(ReaderPage), findsOneWidget);
  });

  testWidgets('外部关闭双页后按单页索引重建控制器', (tester) async {
    // 回归：设置面板之外的入口（如 UserManager 监听）关掉双页时，
    // _pageController 必须从跨页索引换回单页索引，否则画面停在错误位置。
    final user = await _openDoublePageReader(
      tester,
      chapters: {'only': _chapter('only', pages: 20)},
      initialPage: 11,
    );
    expect(_controller(tester).page, 6);

    await user.setReaderDoublePage(false);
    await tester.pumpAndSettle();

    final key = tester.widget<PageView>(find.byType(PageView)).key!;
    expect(
      (key as ValueKey<String>).value,
      startsWith('page-continuous-'),
      reason: '关闭双页后应回到单页 PageView',
    );
    // 第 11 页在单页模式下的索引 = 链内全局页序号 10。
    expect(_controller(tester).page, 10);
    expect(tester.widget<Slider>(find.byType(Slider)).value, 11);
    expect(tester.takeException(), isNull);
  });

  testWidgets('首图单独成页：左到右时空白补在左侧、图在右槽', (tester) async {
    await _openDoublePageReader(
      tester,
      chapters: {'only': _chapter('only', pages: 20)},
    );
    await _settleImages(tester);

    final ltrImage = find.byKey(const ValueKey('reader-image-only-0'));
    expect(ltrImage, findsOneWidget);
    final ltrBox = tester.getRect(ltrImage);
    expect(ltrBox.width, closeTo(400, 2));
    // 左到右：空白在左侧，首图在右侧槽位（起点 400）。
    expect(ltrBox.left, closeTo(400, 2));
  });

  testWidgets('首图单独成页：右到左时空白补在右侧、图在左槽', (tester) async {
    await _openDoublePageReader(
      tester,
      chapters: {'only': _chapter('only', pages: 20)},
      direction: 1,
    );
    await _settleImages(tester);

    final rtlImage = find.byKey(const ValueKey('reader-image-only-0'));
    expect(rtlImage, findsOneWidget);
    final rtlBox = tester.getRect(rtlImage);
    expect(rtlBox.width, closeTo(400, 2));
    // 右到左：空白在右侧，首图在左侧槽位（起点 0）。
    expect(rtlBox.left, closeTo(0, 2));
  });

  testWidgets('宽屏下落单竖页与居中双页槽位对齐，且缩放容器占满视口', (tester) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await _openDoublePageReader(
      tester,
      chapters: {
        'only': _chapter(
          'only',
          pages: 6,
          contents: List.filled(6, _portraitPath),
        ),
      },
      direction: 1,
    );
    await _settleImages(tester);

    // 1600×900 屏，竖图 1200×1700：双页总宽 ≈ 1270.6，居中后中缝在 x = 800。
    // 右到左首图在左槽（右缘贴中缝 800，左缘 ≈ 164.7，不是 0）。
    final coverBox = tester.getRect(
      find.byKey(const ValueKey('reader-image-only-0')),
    );
    expect(coverBox.right, closeTo(800, 2));
    expect(coverBox.left, greaterThan(150));

    // 单页 PinchZoomable 位于全屏外层，不被半屏槽位裁切。
    final zoomBox = tester.getSize(find.byType(PinchZoomable).first);
    expect(zoomBox.width, closeTo(1600, 1));
    expect(zoomBox.height, closeTo(900, 1));

    // 翻到下一跨页 [1, 2]（右到左：右槽 1、左槽 2），验证与首图槽位像素级对齐。
    tester.widget<Slider>(find.byType(Slider)).onChanged!(2);
    await tester.pumpAndSettle();
    await _settleImages(tester);

    final leftSpreadBox = tester.getRect(
      find.byKey(const ValueKey('reader-image-only-2')),
    );
    final rightSpreadBox = tester.getRect(
      find.byKey(const ValueKey('reader-image-only-1')),
    );
    expect(leftSpreadBox.left, closeTo(coverBox.left, 2));
    expect(leftSpreadBox.right, closeTo(coverBox.right, 2));
    expect(rightSpreadBox.left, closeTo(800, 2));
  });

  testWidgets('续读第 4 页后关闭「首页单独显示」清除锚点并重排', (tester) async {
    final user = await _openDoublePageReader(
      tester,
      chapters: {'only': _chapter('only', pages: 10)},
      initialPage: 4,
    );
    await _settleImages(tester);
    // 初始 coverAlone=true，第 4 页（下标 3）位于 [3, 4]（跨页 2）。
    expect(_controller(tester).page, 2);

    await user.setReaderDoublePageCoverAlone(false);
    await tester.pumpAndSettle();
    await _settleImages(tester);

    // 锚点清除后按 coverAlone=false 重排：[0, 1]、[2, 3]、[4, 5]…
    // 第 4 页（下标 3）归入跨页 1，页码取该跨页首页 3。
    expect(_controller(tester).page, 1);
    expect(tester.widget<Slider>(find.byType(Slider)).value, 3);
  });

  testWidgets('设置面板双页开关在顶部卡片、开启时禁用上到下且仅重建一次', (tester) async {
    final user = await _openDoublePageReader(
      tester,
      chapters: {'only': _chapter('only', pages: 10)},
      direction: 2,
      doublePage: false,
    );
    await _settleImages(tester);

    int versionOfPageView() {
      final key =
          (tester.widget<PageView>(find.byType(PageView)).key!
                  as ValueKey<String>)
              .value;
      return int.parse(key.split('-').last);
    }

    final versionBefore = versionOfPageView();

    // 呼出工具栏并打开阅读设置。
    await tester.tapAt(const Offset(400, 300));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(AppGlyph.gear));
    await tester.pumpAndSettle();

    final modeCard = find.byKey(const ValueKey('reader-mode-card'));
    expect(
      find.descendant(of: modeCard, matching: find.text('双页模式')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: modeCard, matching: find.text('上到下')),
      findsOneWidget,
    );

    // 在「上到下」下开启双页模式：自动切右到左并将「上到下」置为不可用，且仅重建一次。
    await tester.tap(
      find.descendant(of: modeCard, matching: find.text('双页模式')),
    );
    await tester.pumpAndSettle();

    expect(user.readerDoublePage, isTrue);
    expect(user.readerScrollDirection, 1);
    expect(
      (await SharedPreferences.getInstance()).getInt('reader_scroll_direction'),
      1,
    );
    expect(tester.widget<PageView>(find.byType(PageView)).reverse, isTrue);
    final directionButton = tester.widget<SegmentedButton<int>>(
      find
          .descendant(of: modeCard, matching: find.byType(SegmentedButton<int>))
          .last,
    );
    expect(directionButton.selected, {1});
    final topToBottomSegment = directionButton.segments.firstWhere(
      (s) => s.value == 2,
    );
    expect(topToBottomSegment.enabled, isFalse);
    expect(
      find.descendant(of: modeCard, matching: find.text('首页单独显示')),
      findsOneWidget,
    );
    expect(versionOfPageView(), versionBefore + 1);
  });

  testWidgets('双页末页仅保留单行提示，不渲染大按钮操作栏', (tester) async {
    await _openDoublePageReader(
      tester,
      chapters: {'only': _chapter('only', pages: 3)},
    );
    await _settleImages(tester);

    // 跳到末跨页 [1, 2]（第 2~3 页）。
    tester.widget<Slider>(find.byType(Slider)).onChanged!(3);
    await tester.pumpAndSettle();
    await _settleImages(tester);

    expect(find.text('当前已无下一话'), findsOneWidget);
    expect(find.byType(OutlinedButton), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('续读锚点在章中时，往回翻仍是一整屏两页', (tester) async {
    // 回归：锚点若用「自然配对 + 把紧邻锚点那页拆出来」的写法，会在这个
    // 锚点前面留下一个只有单页的跨页；续读后往回翻看到的是一半画面空白。
    await _openDoublePageReader(
      tester,
      chapters: {'only': _chapter('only', pages: 20)},
      initialPage: 11,
    );
    await _settleImages(tester);
    expect(_controller(tester).page, 6);

    // 拖回第 9 页（下标 8），它应与下标 9 并排，而不是单独占一屏。
    tester.widget<Slider>(find.byType(Slider)).onChanged!(9);
    await tester.pumpAndSettle();
    await _settleImages(tester);

    final left = tester.getRect(
      find.byKey(const ValueKey('reader-image-only-8')),
    );
    final right = tester.getRect(
      find.byKey(const ValueKey('reader-image-only-9')),
    );
    expect(left.width, closeTo(400, 2));
    expect(right.width, closeTo(400, 2));
    expect(left.right, closeTo(right.left, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('双页并排长按放大作用于整组跨页，两页同步放大并可跨图拖动', (tester) async {
    await _openDoublePageReader(
      tester,
      chapters: {
        'only': _chapter('only', contents: [_portraitPath, _portraitPath]),
      },
      coverAlone: false,
    );
    await _settleImages(tester);

    final leftImage = find.byKey(const ValueKey('reader-image-only-0'));
    final rightImage = find.byKey(const ValueKey('reader-image-only-1'));
    final spreadSurface = find.ancestor(
      of: leftImage,
      matching: find.byType(ReaderLongPressZoomSurface),
    );
    expect(spreadSurface, findsOneWidget);
    // 两张图片共用同一个外层长按放大容器，单图内部不再各自嵌套。
    expect(
      find.ancestor(
        of: rightImage,
        matching: find.byType(ReaderLongPressZoomSurface),
      ),
      findsOneWidget,
    );
    expect(
      tester.widget<ReaderLongPressZoomSurface>(spreadSurface),
      same(
        tester.widget<ReaderLongPressZoomSurface>(
          find.ancestor(
            of: rightImage,
            matching: find.byType(ReaderLongPressZoomSurface),
          ),
        ),
      ),
    );
    expect(
      find.descendant(
        of: leftImage,
        matching: find.byType(ReaderLongPressZoomSurface),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: rightImage,
        matching: find.byType(ReaderLongPressZoomSurface),
      ),
      findsNothing,
    );

    final leftBefore = tester.getRect(leftImage);
    final rightBefore = tester.getRect(rightImage);

    // 在左图长按触发放大：两张图同步放大且保持紧贴。
    final gesture = await tester.startGesture(leftBefore.center);
    await tester.pump(const Duration(milliseconds: 251));
    await tester.pump(const Duration(milliseconds: 370));

    final transform = tester.widget<Transform>(
      find.descendant(
        of: spreadSurface,
        matching: find.byKey(
          const ValueKey('reader-long-press-zoom-transform'),
        ),
      ),
    );
    expect(transform.transform.getMaxScaleOnAxis(), closeTo(1.75, 0.01));

    final leftZoomed = tester.getRect(leftImage);
    final rightZoomed = tester.getRect(rightImage);
    expect(leftZoomed.width, closeTo(leftBefore.width * 1.75, 2));
    expect(rightZoomed.width, closeTo(rightBefore.width * 1.75, 2));
    expect(leftZoomed.right, closeTo(rightZoomed.left, 2));

    // 向左拖动把视野移向右侧图片：两张图一起平移。
    await gesture.moveBy(const Offset(-120, 0));
    await tester.pump();
    final leftPanned = tester.getRect(leftImage);
    final rightPanned = tester.getRect(rightImage);
    expect(leftPanned.left, lessThan(leftZoomed.left));
    expect(rightPanned.left, lessThan(rightZoomed.left));
    expect(leftPanned.right, closeTo(rightPanned.left, 2));

    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 370));
    final transformAfter = tester.widget<Transform>(
      find.descendant(
        of: spreadSurface,
        matching: find.byKey(
          const ValueKey('reader-long-press-zoom-transform'),
        ),
      ),
    );
    expect(transformAfter.transform.getMaxScaleOnAxis(), closeTo(1.0, 0.01));
  });

  testWidgets('双页落单竖页长按放大位于全屏跨页外层，空白区亦可触发且不被半屏裁切', (tester) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _openDoublePageReader(
      tester,
      chapters: {
        'only': _chapter(
          'only',
          contents: [_portraitPath, _portraitPath, _portraitPath],
        ),
      },
      direction: 1,
    );
    await _settleImages(tester);

    final coverImage = find.byKey(const ValueKey('reader-image-only-0'));
    final spreadSurface = find.ancestor(
      of: coverImage,
      matching: find.byType(ReaderLongPressZoomSurface),
    );
    expect(spreadSurface, findsOneWidget);
    expect(
      find.descendant(
        of: coverImage,
        matching: find.byType(ReaderLongPressZoomSurface),
      ),
      findsNothing,
    );

    final surfaceSize = tester.getSize(spreadSurface);
    expect(surfaceSize.width, closeTo(1600, 1));
    expect(surfaceSize.height, closeTo(900, 1));

    // 右到左首图在左槽，右侧为空白区；在右侧空白区长按也能触发整屏放大。
    final gesture = await tester.startGesture(const Offset(1200, 450));
    await tester.pump(const Duration(milliseconds: 251));
    await tester.pump(const Duration(milliseconds: 370));

    final transform = tester.widget<Transform>(
      find.descendant(
        of: spreadSurface,
        matching: find.byKey(
          const ValueKey('reader-long-press-zoom-transform'),
        ),
      ),
    );
    expect(transform.transform.getMaxScaleOnAxis(), closeTo(1.75, 0.01));

    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 370));
  });
}
