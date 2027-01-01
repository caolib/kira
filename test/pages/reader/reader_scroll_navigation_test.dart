import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/api/api_client.dart';
import 'package:kira/api/manga/manga_api.dart';
import 'package:kira/models/chapter.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/pages/reader/reader_image_viewer.dart';
import 'package:kira/pages/reader_page.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/utils/bookmark_store.dart';
import 'package:kira/utils/reading_history.dart';
import 'package:kira/widgets/app_loading_indicator.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../test_helpers.dart';

class _ReaderApi extends Fake implements ApiClient {
  _ReaderApi(this.manga);

  @override
  final MangaApi manga;
}

class _ReaderMangaApi extends Fake implements MangaApi {
  _ReaderMangaApi(this.chapters);

  final Map<String, ChapterDetail> chapters;
  final requestedChapters = <String>[];
  final pending = <(String, bool), Completer<ChapterDetail>>{};

  @override
  Future<ChapterDetail> getChapterDetail(
    String pathWord,
    String chapterUuid, {
    bool forceRefresh = false,
  }) async {
    requestedChapters.add(chapterUuid);
    final response = pending.remove((chapterUuid, forceRefresh));
    if (response != null) return response.future;
    return chapters[chapterUuid]!;
  }
}

ChapterDetail _chapter(
  String uuid, {
  String? prev,
  String? next,
  int pages = 1,
}) {
  return ChapterDetail(
    uuid: uuid,
    index: 0,
    name: uuid,
    prev: prev,
    next: next,
    contents: List.filled(pages, File('assets/ic_launcher.png').absolute.path),
    isDownloaded: true,
  );
}

ScrollablePositionedList _scrollList(WidgetTester tester) {
  return tester.widget<ScrollablePositionedList>(
    find.byType(ScrollablePositionedList),
  );
}

Future<void> _openReader(
  WidgetTester tester, {
  String chapterUuid = 'last',
  int direction = 0,
  bool continuousReading = true,
  bool pageMode = false,
}) async {
  final user = UserManager();
  await user.setReaderMode(pageMode ? 1 : 0);
  await user.setReaderScrollDirection(direction);
  await user.setReaderContinuousReading(continuousReading);

  await tester.pumpWidget(
    wrapWithApp(
      Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ReaderPage(
                pathWord: 'reader-scroll-test',
                comicName: '测试漫画',
                group: 'default',
                chapterUuid: chapterUuid,
                chapterName: chapterUuid,
              ),
            ),
          ),
          child: const Text('打开阅读器'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('打开阅读器'));
  for (var attempt = 0; attempt < 10; attempt++) {
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    if (find.byType(ScrollablePositionedList).evaluate().isNotEmpty ||
        find.byType(PageView).evaluate().isNotEmpty) {
      break;
    }
  }
  expect(find.byType(ReaderPage), findsOneWidget);
  expect(
    pageMode ? find.byType(PageView) : find.byType(ScrollablePositionedList),
    findsOneWidget,
    reason: tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data)
        .join('; '),
  );
  if (!pageMode) {
    expect(
      _scrollList(tester).scrollDirection,
      direction == 2 ? Axis.vertical : Axis.horizontal,
    );
    expect(_scrollList(tester).reverse, direction == 1);
  }
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
  });
  await tester.pumpAndSettle();
}

Future<void> _showTail(WidgetTester tester, {double alignment = 0}) async {
  final list = _scrollList(tester);
  list.itemScrollController!.jumpTo(
    index: list.itemCount - 1,
    alignment: alignment,
  );
  await tester.pumpAndSettle();
  final tail = list.itemPositionsNotifier!.itemPositions.value.singleWhere(
    (position) => position.index == list.itemCount - 1,
  );
  expect(tail.itemLeadingEdge, greaterThanOrEqualTo(-0.05));
  if (list.scrollDirection == Axis.horizontal) {
    expect(tail.itemTrailingEdge, lessThanOrEqualTo(1.05));
  }
}

void _sendScroll(
  WidgetTester tester, {
  double delta = 20,
  bool overscroll = false,
  bool dragging = false,
}) {
  final list = _scrollList(tester);
  final context = tester.element(find.byType(ScrollablePositionedList));
  final metrics = FixedScrollMetrics(
    minScrollExtent: 0,
    maxScrollExtent: 1000,
    pixels: 1000,
    viewportDimension: 800,
    axisDirection: list.scrollDirection == Axis.vertical
        ? AxisDirection.down
        : (list.reverse ? AxisDirection.left : AxisDirection.right),
    devicePixelRatio: 1,
  );
  final notification = overscroll
      ? OverscrollNotification(
          metrics: metrics,
          context: context,
          overscroll: delta,
          dragDetails: dragging
              ? DragUpdateDetails(globalPosition: Offset.zero)
              : null,
        )
      : ScrollUpdateNotification(
          metrics: metrics,
          context: context,
          scrollDelta: delta,
          dragDetails: dragging
              ? DragUpdateDetails(globalPosition: Offset.zero)
              : null,
        );
  notification.dispatch(context);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ApiClient originalApi;
  late Directory tempDirectory;
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');

  setUpAll(() async {
    tempDirectory = await Directory.systemTemp.createTemp(
      'kira-reader-scroll-',
    );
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
    ApiClient.setTestInstance(
      _ReaderApi(_ReaderMangaApi({'last': _chapter('last', prev: 'previous')})),
    );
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

  testWidgets('待加载的漫画页和全屏看图放大动画，减少动画时可静止', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    const url = 'https://images.invalid/reader/waiting.png';
    const provider = CachedNetworkImageProvider(url);
    // 将两种解码尺寸停在首帧前，不访问网络。
    for (final image in <ImageProvider>[
      provider,
      ResizeImage(provider, width: tester.view.physicalSize.width.round()),
    ]) {
      final key = await image.obtainKey(ImageConfiguration.empty);
      imageCache.putIfAbsent(
        key,
        () => OneFrameImageStreamCompleter(Completer<ImageInfo>().future),
      );
      addTearDown(() => imageCache.evict(key));
    }
    final chapter = _chapter(
      'last',
    ).copyWith(isDownloaded: false, contents: [url]);
    ApiClient.setTestInstance(_ReaderApi(_ReaderMangaApi({'last': chapter})));
    await _openReader(tester, pageMode: true);
    final loading = find.byType(AppLoadingIndicator);
    expect(tester.getSize(loading), const Size.square(128));
    final network = tester.widget<CachedNetworkImage>(
      find.byType(CachedNetworkImage),
    );
    final viewer = ReaderImageViewer(
      imageSource: url,
      cacheManager: network.cacheManager,
      pageNumber: 1,
      pageCount: 1,
    );
    unawaited(Navigator.of(tester.element(loading)).push(viewer.asRoute()));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderImageViewer), findsOneWidget);
    expect(tester.getSize(loading), const Size.square(128));
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  Future<_ReaderMangaApi> openOnlineChapter(WidgetTester tester) async {
    // 预填原图与视口缩放缓存，走真实在线章的刷新按钮，但不发图片请求。
    const url = 'https://images.invalid/reader/10.png';
    const provider = CachedNetworkImageProvider(url);
    for (final image in <ImageProvider>[
      provider,
      ResizeImage(provider, width: tester.view.physicalSize.width.round()),
    ]) {
      final key = await image.obtainKey(ImageConfiguration.empty);
      final frame = (await tester.runAsync(
        () => createTestImage(width: 30, height: 45),
      ))!;
      imageCache.putIfAbsent(
        key,
        () =>
            OneFrameImageStreamCompleter(Future.value(ImageInfo(image: frame))),
      );
      addTearDown(() => imageCache.evict(key));
    }
    final manga = _ReaderMangaApi({
      'ch10': _chapter(
        'ch10',
        next: 'ch11',
      ).copyWith(isDownloaded: false, contents: [url, url, url]),
      'ch11': _chapter('ch11', next: 'ch12', pages: 4),
      'ch12': _chapter('ch12', prev: 'ch11', pages: 2),
    });
    ApiClient.setTestInstance(_ReaderApi(manga));
    await _openReader(tester, chapterUuid: 'ch10', pageMode: true);
    await tester.tapAt(tester.getCenter(find.byType(PageView)));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    return manga;
  }

  for (final fail in [false, true]) {
    testWidgets('切章后忽略旧刷新${fail ? '失败' : '结果'}，书签、续读及下一话仍指向新章', (tester) async {
      final manga = await openOnlineChapter(tester);
      final refresh = Completer<ChapterDetail>();
      manga.pending[('ch10', true)] = refresh;
      await tester.tap(find.widgetWithIcon(IconButton, AppGlyph.refresh));
      await tester.pump();
      expect(manga.requestedChapters, ['ch10', 'ch10']);
      await tester.tap(
        find.widgetWithIcon(IconButton, AppGlyph.skipNextRounded),
      );
      await tester.pumpAndSettle();
      expect(find.text('ch11'), findsOneWidget);
      if (fail) {
        refresh.completeError(StateError('过期刷新错误'));
      } else {
        refresh.complete(_chapter('ch10', next: 'wrong').copyWith(name: '旧画面'));
      }
      await tester.pumpAndSettle();
      expect(find.textContaining('过期刷新错误'), findsNothing);
      expect(find.text('ch11'), findsOneWidget);
      expect(
        tester
            .widget<PageView>(find.byType(PageView))
            .childrenDelegate
            .estimatedChildCount,
        4,
      );
      await tester.tap(find.byIcon(AppGlyph.bookmarks));
      await tester.pumpAndSettle();
      final bookmark = BookmarkStore().bookmarks.single;
      expect(bookmark.chapterUuid, 'ch11');
      expect(bookmark.chapterName, 'ch11');
      expect(bookmark.page, 1);
      await tester.tap(
        find.widgetWithIcon(IconButton, AppGlyph.skipNextRounded),
      );
      await tester.pumpAndSettle();
      expect(manga.requestedChapters.last, 'ch12');
      await tester.tap(find.byIcon(AppGlyph.back));
      await tester.pumpAndSettle();
      await ReadingHistory.flush();
      final record = await ReadingHistory.get('reader-scroll-test');
      expect(record?.chapterUuid, 'ch12');
      expect(record?.chapterName, 'ch12');
      expect(record?.page, 1);
    });
  }

  testWidgets('刷新期间连续翻到下一话再返回同一话，旧刷新仍然失效', (tester) async {
    final manga = await openOnlineChapter(tester);
    final refresh = Completer<ChapterDetail>();
    manga.pending[('ch10', true)] = refresh;
    await tester.tap(find.widgetWithIcon(IconButton, AppGlyph.refresh));
    await tester.pump();
    final controller = tester
        .widget<PageView>(find.byType(PageView))
        .controller!;
    controller.jumpToPage(2);
    await tester.pump();
    await tester.pump();
    expect(manga.requestedChapters.last, 'ch11');
    controller.jumpToPage(3);
    await tester.pumpAndSettle();
    expect(find.text('ch11'), findsOneWidget);
    controller.jumpToPage(2);
    await tester.pumpAndSettle();
    refresh.complete(_chapter('ch10', next: 'wrong').copyWith(name: '过期画面'));
    await tester.pumpAndSettle();
    expect(find.text('ch10'), findsOneWidget);
    expect(controller.page, 2);
    expect(find.widgetWithIcon(IconButton, AppGlyph.refresh), findsOneWidget);
    await ReadingHistory.flush();
    final record = await ReadingHistory.get('reader-scroll-test');
    expect(record?.chapterUuid, 'ch10');
    expect(record?.page, 3);
  });

  testWidgets('同章刷新后迟到的连续阅读追加不能接入新链', (tester) async {
    final manga = await openOnlineChapter(tester);
    final append = Completer<ChapterDetail>();
    manga.pending[('ch11', false)] = append;
    tester.widget<PageView>(find.byType(PageView)).controller!.jumpToPage(1);
    await tester.pumpAndSettle();
    expect(manga.requestedChapters.last, 'ch11');
    await tester.tapAt(tester.getCenter(find.byType(PageView)));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    manga.chapters['ch10'] = _chapter('ch10', next: 'ch12', pages: 5);
    await tester.tap(find.widgetWithIcon(IconButton, AppGlyph.refresh));
    await tester.pumpAndSettle();
    expect(manga.requestedChapters.last, 'ch10');
    append.complete(_chapter('ch11', next: 'ch12', pages: 4));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<PageView>(find.byType(PageView))
          .childrenDelegate
          .estimatedChildCount,
      5,
    );
    await tester.tap(find.widgetWithIcon(IconButton, AppGlyph.skipNextRounded));
    await tester.pumpAndSettle();
    expect(manga.requestedChapters.last, 'ch12');
  });

  testWidgets('子 store 改变滚动方向会即时更新阅读器', (tester) async {
    final user = UserManager();
    await user.init();
    await _openReader(tester, continuousReading: false);
    expect(_scrollList(tester).scrollDirection, Axis.horizontal);
    expect(_scrollList(tester).reverse, isFalse);

    await user.reader.setScrollDirection(1);
    await tester.pumpAndSettle();
    expect(user.readerScrollDirection, 1);
    expect(_scrollList(tester).scrollDirection, Axis.horizontal);
    expect(_scrollList(tester).reverse, isTrue);

    await user.setReaderScrollDirection(2);
    await tester.pumpAndSettle();
    expect(user.reader.scrollDirection, 2);
    expect(_scrollList(tester).scrollDirection, Axis.vertical);
    expect(_scrollList(tester).reverse, isFalse);
    expect(tester.takeException(), isNull);
  });

  for (final direction in [0, 1]) {
    for (final continuousReading in [false, true]) {
      testWidgets('horizontal last chapter stays open after scrolling '
          '(direction=$direction, continuous=$continuousReading)', (
        tester,
      ) async {
        await _openReader(
          tester,
          direction: direction,
          continuousReading: continuousReading,
        );
        await _showTail(tester);
        expect(find.text('当前已无下一话'), findsOneWidget);

        _sendScroll(tester, dragging: true);
        await tester.pumpAndSettle();
        expect(find.byType(ReaderPage), findsOneWidget);

        _sendScroll(tester);
        await tester.pumpAndSettle();
        expect(find.byType(ReaderPage), findsOneWidget);

        _sendScroll(tester, overscroll: true, dragging: true);
        await tester.pumpAndSettle();
        expect(find.byType(ReaderPage), findsOneWidget);

        _sendScroll(tester, overscroll: true);
        await tester.pumpAndSettle();
        expect(find.byType(ReaderPage), findsOneWidget);

        final drag = direction == 1
            ? const Offset(300, 0)
            : const Offset(-300, 0);
        await tester.fling(find.byType(ScrollablePositionedList), drag, 1800);
        await tester.pumpAndSettle();
        expect(find.byType(ReaderPage), findsOneWidget);

        await tester.tap(find.widgetWithText(OutlinedButton, '目录').last);
        await tester.pumpAndSettle();
        expect(find.byType(ReaderPage), findsNothing);
        expect(find.text('打开阅读器'), findsOneWidget);
      });

      testWidgets('horizontal scrolling still enters the next chapter '
          '(direction=$direction, continuous=$continuousReading)', (
        tester,
      ) async {
        final manga = _ReaderMangaApi({
          'middle': _chapter('middle', next: 'last', pages: 3),
          'last': _chapter('last', prev: 'middle', pages: 3),
        });
        ApiClient.setTestInstance(_ReaderApi(manga));
        await _openReader(
          tester,
          chapterUuid: 'middle',
          direction: direction,
          continuousReading: continuousReading,
        );
        await _showTail(tester);
        _sendScroll(tester, dragging: true);
        await tester.pumpAndSettle();

        expect(manga.requestedChapters, contains('last'));
        expect(find.byType(ReaderPage), findsOneWidget);
        await _showTail(tester);
        final lastImageIndex = _scrollList(tester).itemCount - 2;
        _scrollList(tester).itemScrollController!.jumpTo(index: lastImageIndex);
        await tester.pumpAndSettle();
        expect(find.text('last'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
      });
    }

    testWidgets(
      'non-continuous first chapter still exits on backward scrolling '
      '(direction=$direction)',
      (tester) async {
        ApiClient.setTestInstance(
          _ReaderApi(
            _ReaderMangaApi({
              'first': _chapter('first', next: 'next', pages: 3),
            }),
          ),
        );
        await _openReader(
          tester,
          chapterUuid: 'first',
          direction: direction,
          continuousReading: false,
        );
        _scrollList(tester).itemScrollController!.jumpTo(index: 0);
        await tester.pumpAndSettle();
        _sendScroll(tester, delta: -20, dragging: true);
        await tester.pumpAndSettle();
        expect(find.byType(ReaderPage), findsNothing);
      },
    );

    testWidgets(
      'page mode still exits at the last blank page (direction=$direction)',
      (tester) async {
        await _openReader(tester, direction: direction, pageMode: true);
        final pageView = tester.widget<PageView>(find.byType(PageView));
        pageView.controller!.jumpToPage(1);
        await tester.pumpAndSettle();
        expect(find.byType(ReaderPage), findsNothing);
      },
    );
  }

  for (final continuousReading in [false, true]) {
    testWidgets('vertical scrolling still exits at the last chapter '
        '(continuous=$continuousReading)', (tester) async {
      await _openReader(
        tester,
        direction: 2,
        continuousReading: continuousReading,
      );
      await _showTail(tester, alignment: 0.3);
      _sendScroll(tester, dragging: true);
      await tester.pumpAndSettle();
      expect(find.byType(ReaderPage), findsOneWidget);

      await tester.drag(
        find.byType(ScrollablePositionedList),
        const Offset(0, -120),
      );
      await tester.pumpAndSettle();
      _sendScroll(tester, dragging: true);
      await tester.pumpAndSettle();
      expect(find.byType(ReaderPage), findsNothing);
    });
  }

  testWidgets('章节评论区点击下一话进入下一话后立刻隐藏阅读器工具栏', (tester) async {
    final manga = _ReaderMangaApi({
      'ch1': _chapter('ch1', next: 'ch2'),
      'ch2': _chapter('ch2', prev: 'ch1'),
    });
    ApiClient.setTestInstance(_ReaderApi(manga));

    await _openReader(
      tester,
      chapterUuid: 'ch1',
      direction: 2,
      continuousReading: false,
    );

    // 点击画面中心呼出工具栏（图片上有双击识别器，需等待双击窗口超时）
    final readerRect = tester.getRect(find.byType(ReaderPage));
    await tester.tapAt(readerRect.center);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    List<AnimatedSlide> toolbarSlides() =>
        tester.widgetList<AnimatedSlide>(find.byType(AnimatedSlide)).toList();

    expect(toolbarSlides(), isNotEmpty);
    for (final slide in toolbarSlides()) {
      expect(slide.offset, Offset.zero);
    }

    // 打开底部工具栏中的章节评论区
    await tester.tap(find.byTooltip('章节评论'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('chapter_next_action')), findsOneWidget);

    // 点击评论区里的「下一话」
    await tester.tap(find.byKey(const ValueKey('chapter_next_action')));
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pumpAndSettle();

    expect(manga.requestedChapters, contains('ch2'));
    expect(find.byKey(const ValueKey('chapter_next_action')), findsNothing);
    for (final slide in toolbarSlides()) {
      expect(slide.offset, isNot(Offset.zero));
    }

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
