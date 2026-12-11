import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/api/api_client.dart';
import 'package:kira/api/manga/manga_api.dart';
import 'package:kira/models/chapter.dart';
import 'package:kira/models/reader_settings.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/pages/reader_page.dart';
import 'package:kira/utils/bookmark_store.dart';
import 'package:kira/utils/reading_history.dart';
import 'package:kira/widgets/app_sheet.dart';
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

  final Map<String, FutureOr<ChapterDetail>> chapters;
  final requests = <String>[];

  @override
  Future<ChapterDetail> getChapterDetail(
    String pathWord,
    String chapterUuid, {
    bool forceRefresh = false,
  }) async {
    requests.add(chapterUuid);
    return chapters[chapterUuid]!;
  }
}

class _MouseDragBehavior extends MaterialScrollBehavior {
  @override
  Set<PointerDeviceKind> get dragDevices => {
    ...super.dragDevices,
    PointerDeviceKind.mouse,
  };
}

const _viewport = Size(1000, 700);
const _portrait = Size(100, 200);
const _center = Offset(500, 350);
final _pageView = find.byType(PageView);
final _scrollList = find.byType(ScrollablePositionedList);
late String _imagePath;

ChapterDetail _chapter(
  String uuid, {
  int pages = 6,
  String? next,
  String? prev,
}) => ChapterDetail(
  uuid: uuid,
  index: 0,
  name: uuid,
  prev: prev,
  next: next,
  contents: List.filled(pages, _imagePath),
  isDownloaded: true,
);

Finder _image(String chapter, int index) =>
    find.byKey(ValueKey('reader-image-$chapter-$index'));

Rect _paintedPage(WidgetTester tester, String chapter, int index) {
  final image = tester.getRect(
    find.descendant(
      of: _image(chapter, index),
      matching: find.byType(RawImage),
    ),
  );
  return Alignment.center.inscribe(
    applyBoxFit(BoxFit.contain, _portrait, image.size).destination,
    image,
  );
}

PageController _pageController(WidgetTester tester) =>
    tester.widget<PageView>(_pageView).controller!;

double _horizontalOffset(WidgetTester tester) => tester
    .state<ScrollableState>(
      find.descendant(of: _scrollList, matching: find.byType(Scrollable)),
    )
    .position
    .pixels;

void _wheel(
  WidgetTester tester,
  Offset delta, {
  Offset at = _center,
  PointerDeviceKind kind = PointerDeviceKind.mouse,
}) => tester.binding.handlePointerEvent(
  PointerScrollEvent(
    kind: kind,
    viewId: tester.view.viewId,
    position: at,
    scrollDelta: delta,
  ),
);

Future<_ReaderMangaApi> _openReader(
  WidgetTester tester, {
  bool pageMode = false,
  bool doublePage = false,
  bool instantTurn = true,
  int direction = 2,
  int? width,
  int scale = 100,
  int initialPage = 1,
  Map<String, FutureOr<ChapterDetail>>? chapters,
  bool reducedMotion = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = _viewport;
  addTearDown(() {
    tester.view.resetDevicePixelRatio();
    tester.view.resetPhysicalSize();
  });
  final settings = UserManager().reader;
  await settings.setMode(pageMode ? 1 : 0);
  await settings.setDoublePage(doublePage);
  await settings.setDoublePageCoverAlone(false);
  await settings.setInstantPageTurn(instantTurn);
  await settings.setScrollDirection(direction);
  await settings.setDesktopScrollImageWidth(width);
  await settings.setDesktopPageImageScale(scale);
  final api = _ReaderMangaApi(chapters ?? {'first': _chapter('first')});
  ApiClient.setTestInstance(_ReaderApi(api));
  await tester.pumpWidget(
    wrapWithApp(
      Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ReaderPage(
                pathWord: 'desktop-reader-test',
                group: 'default',
                chapterUuid: 'first',
                chapterName: 'first',
                initialPage: initialPage,
              ),
            ),
          ),
          child: const Text('打开漫画'),
        ),
      ),
      builder: (context, child) => ScrollConfiguration(
        behavior: _MouseDragBehavior(),
        child: MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(disableAnimations: reducedMotion),
          child: child!,
        ),
      ),
    ),
  );
  final openButton = find.text('打开漫画');
  final horizontalScroll = !pageMode && direction != 2;
  final provider = ResizeImage.resizeIfNeeded(
    horizontalScroll ? null : _viewport.width.toInt(),
    horizontalScroll ? _viewport.height.toInt() : null,
    FileImage(File(_imagePath)),
  );
  final context = tester.element(openButton);
  await tester.runAsync(() => precacheImage(provider, context));
  await tester.tap(openButton);
  await _settleImages(tester);
  expect(pageMode ? _pageView : _scrollList, findsOneWidget);
  return api;
}

Future<void> _settleImages(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
  }
  await tester.pumpAndSettle();
}

Future<void> _openSettings(WidgetTester tester) async {
  await tester.tapAt(_center, kind: PointerDeviceKind.mouse);
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('阅读设置'));
  await tester.pumpAndSettle();
  expect(find.byType(AppSheet), findsOneWidget);
}

Finder _sizeSlider(ReaderDesktopImageSize kind) => find.descendant(
  of: find.byKey(ValueKey(kind)),
  matching: find.byType(Slider),
);

void _readerTest(
  String description,
  WidgetTesterCallback callback, {
  TargetPlatform platform = TargetPlatform.windows,
}) {
  testWidgets(
    description,
    callback,
    variant: TargetPlatformVariant.only(platform),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late ApiClient originalApi;
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');

  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('kira-desktop-reader-');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProvider, (_) async => directory.path);
    final recorder = ui.PictureRecorder();
    Canvas(
      recorder,
    ).drawRect(Offset.zero & _portrait, Paint()..color = Colors.green);
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      _portrait.width.toInt(),
      _portrait.height.toInt(),
    );
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    final file = File('${directory.path}/portrait.png');
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    _imagePath = file.path;
  });

  tearDownAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProvider, null);
    await directory.delete(recursive: true);
  });

  setUp(() async {
    await ReadingHistory.flush();
    SharedPreferences.setMockInitialValues({});
    setupSecureCredentialStoreForTest();
    BookmarkStore().debugReset();
    originalApi = ApiClient();
    await UserManager().init();
  });

  tearDown(() async {
    await ReadingHistory.flush();
    BookmarkStore().debugReset();
    ApiClient.setTestInstance(originalApi);
    teardownSecureCredentialStoreForTest();
  });

  for (final direction in [0, 1]) {
    _readerTest('横向滚动方向 $direction：普通滚轮按阅读顺序、原有横滑与 Shift 不重复响应', (
      tester,
    ) async {
      await _openReader(tester, direction: direction);
      final start = _horizontalOffset(tester);
      _wheel(tester, const Offset(0, 90));
      await tester.pumpAndSettle();
      expect(_horizontalOffset(tester), closeTo(start + 90, 1));
      _wheel(tester, const Offset(0, -45));
      await tester.pumpAndSettle();
      expect(_horizontalOffset(tester), closeTo(start + 45, 1));

      final physicalForward = direction == 1 ? -60.0 : 60.0;
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      _wheel(tester, Offset(0, physicalForward));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(_horizontalOffset(tester), closeTo(start + 105, 1));

      _wheel(
        tester,
        Offset(physicalForward, 0),
        kind: PointerDeviceKind.trackpad,
      );
      await tester.pumpAndSettle();
      expect(_horizontalOffset(tester), closeTo(start + 165, 1));
    });
  }

  _readerTest('横向图片滑杆可缩至视口高度的 50%，并保持居中', (tester) async {
    await _openReader(tester, direction: 0);
    final image = _image('first', 0);
    expect(tester.getSize(image).height, _viewport.height);
    await _openSettings(tester);

    final slider = find.descendant(
      of: find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.label == '横向图片大小',
      ),
      matching: find.byType(Slider),
    );
    final control = tester.widget<Slider>(slider);
    expect(control.min, 0.5);
    expect(control.max, 1);
    expect(control.divisions, 10);
    expect(control.value, 1);
    await tester.ensureVisible(slider);
    await tester.pumpAndSettle();
    final rect = tester.getRect(slider);
    await tester.tapAt(Offset(rect.left + 8, rect.center.dy));
    await tester.pumpAndSettle();
    expect(tester.widget<Slider>(slider).value, 0.5);
    expect(UserManager().readerHorizontalImageScale, 0.5);

    Navigator.of(tester.element(find.byType(AppSheet))).pop();
    await tester.pumpAndSettle();
    expect(tester.getSize(image).height, _viewport.height / 2);
    expect(tester.getCenter(image).dy, _center.dy);
  });

  _readerTest('纵向列宽居中，窄窗口只限制显示；设置可恢复跟随窗口', (tester) async {
    await _openReader(tester, width: 850);
    final image = _image('first', 0);
    expect(tester.getRect(image).left, closeTo(75, 1));
    expect(tester.getSize(image).width, 850);
    tester.view.physicalSize = const Size(650, 700);
    await tester.pumpAndSettle();
    expect(tester.getSize(image).width, 650);
    tester.view.physicalSize = const Size(1400, 700);
    await tester.pumpAndSettle();
    expect(tester.getSize(image).width, 850);
    expect(UserManager().reader.desktopScrollImageWidth, 850);
    tester.view.physicalSize = _viewport;
    await tester.pumpAndSettle();

    await _openSettings(tester);
    final slider = _sizeSlider(ReaderDesktopImageSize.scrollWidth);
    expect(tester.widget<Slider>(slider).value, 850);
    expect(_sizeSlider(ReaderDesktopImageSize.pageScale), findsNothing);
    tester.widget<Slider>(slider).onChanged!(600);
    await tester.pumpAndSettle();
    expect(tester.getSize(image).width, 600);
    expect(UserManager().reader.desktopScrollImageWidth, 850);
    tester.widget<Slider>(slider).onChangeEnd!(600);
    await tester.pumpAndSettle();
    expect(UserManager().reader.desktopScrollImageWidth, 600);
    final reset = find.text('恢复默认');
    await tester.ensureVisible(reset);
    await tester.tap(reset);
    await tester.pumpAndSettle();
    expect(find.text('跟随窗口'), findsOneWidget);
    expect(tester.getSize(image).width, _viewport.width);
    expect(UserManager().reader.desktopScrollImageWidth, isNull);
  });

  _readerTest('纵向 Ctrl＋滚轮锚定指针下的画面，连续滚动量不泄漏给正文', (tester) async {
    await _openReader(tester);
    final image = _image('first', 0);
    const focal = Offset(570, 200);
    _wheel(tester, const Offset(0, 500));
    await tester.pumpAndSettle();
    double sceneY() {
      final box = tester.getRect(image);
      return (focal.dy - box.top) / box.height;
    }

    final before = sceneY();
    expect(before, inExclusiveRange(0.15, 0.9));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    _wheel(tester, const Offset(0, 60), at: focal);
    _wheel(tester, const Offset(0, 60), at: focal);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(tester.getSize(image).width, 900);
    expect(sceneY(), closeTo(before, 0.005));
    await tester.pump(const Duration(milliseconds: 200));
    expect(UserManager().reader.desktopScrollImageWidth, 900);
  });

  _readerTest('竖向翻页的滚轮只翻一页，动画期间的输入不排队', (tester) async {
    await _openReader(tester, pageMode: true, instantTurn: false);
    final controller = _pageController(tester);
    _wheel(tester, const Offset(0, 24));
    await tester.pump(const Duration(milliseconds: 100));
    _wheel(tester, const Offset(0, 500));
    await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
    await tester.pumpAndSettle();
    expect(controller.page, 1);
    _wheel(tester, const Offset(0, -24), kind: PointerDeviceKind.trackpad);
    await tester.pumpAndSettle();
    expect(controller.page, 0);
  });

  _readerTest('右到左翻页的键位正确，忽略长按；设置弹层保留键盘焦点', (tester) async {
    await _openReader(tester, pageMode: true, direction: 1);
    final controller = _pageController(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(controller.page, 1);
    await tester.pump(const Duration(milliseconds: 180));
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(controller.page, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(controller.page, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(controller.page, 1);

    await _openSettings(tester);
    expect(_sizeSlider(ReaderDesktopImageSize.scrollWidth), findsNothing);
    final scale = _sizeSlider(ReaderDesktopImageSize.pageScale);
    final slider = tester.widget<Slider>(scale);
    expect(slider.min, 50);
    expect(slider.max, 100);
    expect(slider.divisions, 10);
    expect(slider.value, 100);
    await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
    await tester.pumpAndSettle();
    expect(controller.page, 1);
    await tester.ensureVisible(scale);
    await tester.pumpAndSettle();
    final rect = tester.getRect(scale);
    await tester.tapAt(Offset(rect.left + 8, rect.center.dy));
    await tester.pumpAndSettle();
    expect(tester.widget<Slider>(scale).value, 50);
    expect(UserManager().reader.desktopPageImageScale, 50);
    Navigator.of(tester.element(find.byType(AppSheet))).pop();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.pageUp);
    await tester.pumpAndSettle();
    expect(controller.page, 0);
    final image = _paintedPage(tester, 'first', 0);
    expect(image.height, closeTo(350, 1));
    expect(image.center, _center);
  });

  _readerTest('滚轮无动画翻页限速，跨话等待加载并从末页返回目录', (tester) async {
    final nextChapter = Completer<ChapterDetail>();
    final api = await _openReader(
      tester,
      pageMode: true,
      initialPage: 2,
      chapters: {
        'first': _chapter('first', pages: 2, next: 'last'),
        'last': nextChapter.future,
      },
    );
    final controller = _pageController(tester);
    _wheel(tester, const Offset(0, 100));
    await tester.pump(const Duration(milliseconds: 150));
    expect(api.requests, ['first', 'last']);
    _wheel(tester, const Offset(0, 100));
    await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
    expect(controller.page, 1);
    nextChapter.complete(_chapter('last', prev: 'first', pages: 2));
    await _settleImages(tester);
    expect(controller.page, 2);
    _wheel(tester, const Offset(0, 100));
    await tester.pump();
    expect(controller.page, 3);
    _wheel(tester, const Offset(0, 100));
    await tester.pump();
    expect(controller.page, 3);
    await tester.pump(const Duration(milliseconds: 150));
    _wheel(tester, const Offset(0, 100));
    await tester.pumpAndSettle();
    expect(find.text('打开漫画'), findsOneWidget);
    expect(find.byType(ReaderPage), findsNothing);
  });

  _readerTest('翻页 Ctrl＋滚轮锚定鼠标，不超出 50%–100%，换页后居中', (tester) async {
    await _openReader(tester, pageMode: true);
    final start = _paintedPage(tester, 'first', 0);
    expect(start.height, closeTo(700, 1));
    const focal = Offset(550, 210);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    _wheel(tester, const Offset(0, -100), at: focal);
    await tester.pumpAndSettle();
    expect(_paintedPage(tester, 'first', 0), start);

    _wheel(tester, const Offset(0, 100), at: focal);
    await tester.pumpAndSettle();
    final scaled = _paintedPage(tester, 'first', 0);
    expect(scaled.height, closeTo(665, 1));
    expect(
      (focal.dy - scaled.top) / scaled.height,
      closeTo((focal.dy - start.top) / start.height, 0.005),
    );
    for (var i = 0; i < 10; i++) {
      _wheel(tester, const Offset(0, 100), at: focal);
    }
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump(const Duration(milliseconds: 250));
    expect(_pageController(tester).page, 0);
    expect(_paintedPage(tester, 'first', 0).height, closeTo(350, 1));
    expect(UserManager().reader.desktopPageImageScale, 50);

    await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
    await _settleImages(tester);
    final next = _paintedPage(tester, 'first', 1);
    expect(next.height, closeTo(350, 1));
    expect(next.center, _center);
  });

  _readerTest('缩小画面仍保留触控板捏合和滑动，换页只复位临时缩放', (tester) async {
    await _openReader(
      tester,
      pageMode: true,
      instantTurn: false,
      direction: 0,
      scale: 75,
    );
    final controller = _pageController(tester);
    final pinch = await tester.startGesture(
      _center,
      kind: PointerDeviceKind.trackpad,
    );
    await pinch.panZoomUpdate(_center, scale: 1.25);
    await pinch.panZoomUpdate(_center, scale: 1.5);
    await pinch.panZoomEnd();
    await tester.pumpAndSettle();
    expect(controller.page, 0);
    expect(_paintedPage(tester, 'first', 0).height, greaterThan(525));

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await _settleImages(tester);
    expect(controller.page, 1);
    expect(_paintedPage(tester, 'first', 1).height, closeTo(525, 1));

    final swipe = await tester.startGesture(
      _center,
      kind: PointerDeviceKind.trackpad,
    );
    await swipe.panZoomUpdate(_center, pan: const Offset(-24, 0));
    await swipe.panZoomUpdate(
      _center,
      pan: const Offset(-700, 0),
      timeStamp: const Duration(seconds: 1),
    );
    await swipe.panZoomEnd(timeStamp: const Duration(seconds: 2));
    await _settleImages(tester);
    expect(controller.page, 2);
    expect(UserManager().reader.desktopPageImageScale, 75);
  });

  _readerTest('右到左双页以 50% 整组居中，滚轮翻页后保留倍率', (tester) async {
    await _openReader(
      tester,
      pageMode: true,
      doublePage: true,
      direction: 1,
      scale: 50,
    );
    final first = _paintedPage(tester, 'first', 0);
    final second = _paintedPage(tester, 'first', 1);
    expect(first.height, closeTo(350, 1));
    expect(first.left, closeTo(_center.dx, 1));
    expect(second.right, closeTo(first.left, 1));
    expect(first.expandToInclude(second).center, _center);

    _wheel(tester, const Offset(0, 80));
    await _settleImages(tester);
    expect(_pageController(tester).page, 1);
    expect(_paintedPage(tester, 'first', 2), first);
    expect(_paintedPage(tester, 'first', 3), second);
  });

  _readerTest('移动端不使用桌面缩放设置或翻页键', (tester) async {
    await _openReader(tester, pageMode: true, scale: 50);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(_pageController(tester).page, 0);
    expect(
      _paintedPage(tester, 'first', 0).height,
      closeTo(_viewport.height, 1),
    );
    await _openSettings(tester);
    expect(find.text('翻页画面大小'), findsNothing);
    expect(find.text('漫画列宽'), findsNothing);
  }, platform: TargetPlatform.android);
}
