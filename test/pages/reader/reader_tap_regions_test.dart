import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/api/api_client.dart';
import 'package:kira/api/manga/manga_api.dart';
import 'package:kira/models/chapter.dart';
import 'package:kira/models/reader_tap_layout.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/pages/reader/reader_image_viewer.dart';
import 'package:kira/pages/reader_page.dart';
import 'package:kira/utils/bookmark_store.dart';
import 'package:kira/utils/reading_history.dart';
import 'package:kira/widgets/reader_tap_region_editor.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../test_helpers.dart';

class _Api extends Fake implements ApiClient {
  @override
  final MangaApi manga = _Manga();
}

class _Manga extends Fake implements MangaApi {
  @override
  Future<ChapterDetail> getChapterDetail(
    String pathWord,
    String chapterUuid, {
    bool forceRefresh = false,
  }) async => ChapterDetail(
    uuid: chapterUuid,
    index: 0,
    name: '测试章节',
    contents: List.filled(8, File('assets/ic_launcher.png').absolute.path),
    isDownloaded: true,
  );
}

ReaderTapNode _layout() => ReaderTapNode.split(
  axis: ReaderTapAxis.vertical,
  ratio: 0.25,
  first: const ReaderTapNode.leaf(),
  second: ReaderTapNode.split(
    axis: ReaderTapAxis.horizontal,
    ratio: 0.5,
    first: const ReaderTapNode.leaf(ReaderTapAction.none),
    second: const ReaderTapNode.leaf(ReaderTapAction.forward),
  ),
);

Future<void> _open(
  WidgetTester tester, {
  bool pageMode = false,
  int direction = 2,
}) async {
  final user = UserManager();
  await user.init();
  await user.setReaderMode(pageMode ? 1 : 0);
  await user.setReaderScrollDirection(direction);
  await user.setReaderInstantPageTurn(true);
  await user.reader.setTapLayouts(
    ReaderTapLayouts(scroll: _layout(), page: _layout()),
  );
  await tester.pumpWidget(
    wrapWithApp(
      const ReaderPage(
        pathWord: 'reader-tap-test',
        comicName: '测试漫画',
        group: 'default',
        chapterUuid: 'chapter',
        chapterName: '测试章节',
        initialPage: 2,
      ),
    ),
  );
  for (var attempt = 0; attempt < 10; attempt++) {
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    if (find.byType(PageView).evaluate().isNotEmpty ||
        find.byType(ScrollablePositionedList).evaluate().isNotEmpty) {
      break;
    }
  }
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
  });
  await tester.pumpAndSettle();
  expect(find.byType(ReaderPage), findsOneWidget);
}

Future<void> _tap(WidgetTester tester, Offset position) async {
  await tester.tapAt(position);
  // 图片上的单击会等待双击识别窗口；测试不能把紧随的点击当成双击。
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

ScrollableState _scrollable(WidgetTester tester) =>
    tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byType(ScrollablePositionedList),
            matching: find.byType(Scrollable),
          )
          .first,
    );

int _visiblePage(WidgetTester tester) {
  final list = tester.widget<ScrollablePositionedList>(
    find.byType(ScrollablePositionedList),
  );
  // 假接口有 8 张图片；第 0 项是章首提示，图片项索引即实际页码。
  final images = list.itemPositionsNotifier!.itemPositions.value.where(
    (position) => position.index >= 1 && position.index <= 8,
  );
  double visibleExtent(ItemPosition position) =>
      position.itemTrailingEdge.clamp(0.0, 1.0) -
      position.itemLeadingEdge.clamp(0.0, 1.0);
  return images
      .reduce((a, b) => visibleExtent(a) >= visibleExtent(b) ? a : b)
      .index;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  late Directory tempDirectory;
  late ApiClient originalApi;

  setUpAll(() async {
    tempDirectory = await Directory.systemTemp.createTemp('kira-reader-tap-');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          pathProvider,
          (_) async => tempDirectory.path,
        );
  });
  tearDownAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProvider, null);
    await tempDirectory.delete(recursive: true);
  });
  setUp(() async {
    await ReadingHistory.flush();
    SharedPreferences.setMockInitialValues({});
    setupSecureCredentialStoreForTest();
    BookmarkStore().debugReset();
    originalApi = ApiClient();
    ApiClient.setTestInstance(_Api());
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

  for (final direction in [0, 1, 2]) {
    testWidgets('翻页方向 $direction 下自定义区域固定，无动作不翻页', (tester) async {
      await _open(tester, pageMode: true, direction: direction);
      final pageView = tester.widget<PageView>(find.byType(PageView));
      final before = pageView.controller!.page;
      await _tap(tester, const Offset(700, 200));
      expect(pageView.controller!.page, before);
      expect(tester.getCenter(find.byTooltip('点击区域')).dy, lessThan(0));
      await _tap(tester, const Offset(700, 450));
      expect(pageView.controller!.page, before! + 1);
      await UserManager().reader.setTapLayouts(
        ReaderTapLayouts(
          page: _layout().withAction('10', ReaderTapAction.backward),
        ),
      );
      await tester.pumpAndSettle();
      await _tap(tester, const Offset(700, 200));
      expect(pageView.controller!.page, before);
      await _tap(tester, const Offset(100, 300));
      expect(tester.getCenter(find.byTooltip('点击区域')).dy, greaterThan(0));
      expect(tester.takeException(), isNull);
    });

    testWidgets('滚动方向 $direction 下单击前进 80% 视口，无动作不滚动', (tester) async {
      await _open(tester, direction: direction);
      final position = _scrollable(tester).position;
      final before = position.pixels;
      await _tap(tester, const Offset(700, 200));
      expect(position.pixels, before);
      expect(tester.getCenter(find.byTooltip('点击区域')).dy, lessThan(0));
      final viewport = direction == 2 ? 600.0 : 800.0;
      await _tap(tester, const Offset(700, 450));
      expect(position.pixels - before, closeTo(viewport * 0.8, 0.1));
      await UserManager().reader.setTapLayouts(
        ReaderTapLayouts(
          scroll: _layout().withAction('10', ReaderTapAction.backward),
        ),
      );
      await tester.pumpAndSettle();
      await _tap(tester, const Offset(700, 200));
      expect(position.pixels, closeTo(before, 0.1));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('右到左滚动的下一页显示后续页码，上一页回到原页码', (tester) async {
    await _open(tester, direction: 1);
    final list = tester.widget<ScrollablePositionedList>(
      find.byType(ScrollablePositionedList),
    );
    expect(list.reverse, isTrue);
    final before = _visiblePage(tester);
    await _tap(tester, const Offset(700, 450));
    expect(_visiblePage(tester), greaterThan(before));
    await UserManager().reader.setTapLayouts(
      ReaderTapLayouts(
        scroll: _layout().withAction('10', ReaderTapAction.backward),
      ),
    );
    await tester.pumpAndSettle();
    await _tap(tester, const Offset(700, 200));
    expect(_visiblePage(tester), before);
    expect(tester.takeException(), isNull);
  });

  testWidgets('无动作仅屏蔽单击，不影响双击查看图片', (tester) async {
    await _open(tester);
    await tester.tapAt(const Offset(700, 200));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tapAt(const Offset(700, 200));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderImageViewer), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('顶栏进入编辑，编辑模式切换不改变阅读模式，返回先关闭编辑', (tester) async {
    await _open(tester);
    await _tap(tester, const Offset(100, 300));
    await tester.tap(find.byTooltip('点击区域'));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderTapRegionEditor), findsOneWidget);
    final before = _scrollable(tester).position.pixels;
    await tester.tap(find.text('翻页'));
    await tester.pumpAndSettle();
    expect(UserManager().readerMode, 0);
    expect(_scrollable(tester).position.pixels, before);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ReaderTapRegionEditor), findsNothing);
    expect(find.byType(ReaderPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
