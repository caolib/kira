import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/api/api_client.dart';
import 'package:kira/api/manga/manga_api.dart';
import 'package:kira/main.dart';
import 'package:kira/models/chapter.dart';
import 'package:kira/models/reader_tap_layout.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/pages/reader/reader_image_viewer.dart';
import 'package:kira/pages/reader_page.dart';
import 'package:kira/utils/bookmark_store.dart';
import 'package:kira/utils/reading_history.dart';
import 'package:kira/widgets/pinch_zoomable.dart';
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

  @override
  Future<ChapterDetail> getChapterDetail(
    String pathWord,
    String chapterUuid, {
    bool forceRefresh = false,
  }) async => chapters[chapterUuid]!;
}

const _viewport = Size(800, 600);
const _portrait = Size(400, 800);
late String _imagePath;

ChapterDetail _chapter(String uuid, {int pages = 6}) => ChapterDetail(
  uuid: uuid,
  index: 0,
  name: uuid,
  contents: List.filled(pages, _imagePath),
  isDownloaded: true,
);

Future<void> _openReader(
  WidgetTester tester, {
  bool pageMode = false,
  bool doublePage = false,
  bool instantTurn = false,
  int direction = 2,
  bool longPressZoomEnabled = true,
  ReaderTapLayouts? tapLayouts,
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
  await settings.setLongPressZoomEnabled(longPressZoomEnabled);
  await settings.setLongPressZoomHoldDurationMs(250);
  if (tapLayouts != null) {
    await settings.setTapLayouts(tapLayouts);
  }

  await tester.pumpWidget(
    wrapWithApp(
      Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const ReaderPage(
                pathWord: 'stylus-reader-test',
                comicName: '触控笔测试漫画',
                group: 'default',
                chapterUuid: 'ch1',
                chapterName: '第1话',
              ),
            ),
          ),
          child: const Text('打开漫画'),
        ),
      ),
      scrollBehavior: const AppScrollBehavior(),
    ),
  );

  final openButton = find.text('打开漫画');
  final horizontalScroll = !pageMode && direction != 2;
  final provider = ResizeImage.resizeIfNeeded(
    horizontalScroll ? null : _viewport.width.toInt(),
    horizontalScroll ? _viewport.height.toInt() : null,
    FileImage(File(_imagePath)),
  );
  await tester.runAsync(
    () => precacheImage(provider, tester.element(openButton)),
  );
  await tester.tap(openButton);

  for (var attempt = 0; attempt < 10; attempt++) {
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    if (find.byType(PageView).evaluate().isNotEmpty ||
        find.byType(ScrollablePositionedList).evaluate().isNotEmpty) {
      break;
    }
  }
  await tester.pumpAndSettle();
  expect(
    pageMode ? find.byType(PageView) : find.byType(ScrollablePositionedList),
    findsOneWidget,
  );
}

ScrollPosition _scrollPosition(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byType(ScrollablePositionedList),
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position;

PageController _pageController(WidgetTester tester) =>
    tester.widget<PageView>(find.byType(PageView)).controller!;

Transform _pinchTransform(WidgetTester tester) => tester
    .widgetList<Transform>(
      find.descendant(
        of: find.byType(PinchZoomable),
        matching: find.byType(Transform),
      ),
    )
    .first;

Transform _longPressTransform(WidgetTester tester) => tester.widget<Transform>(
  find.byKey(const ValueKey('reader-long-press-zoom-transform')),
);

List<AnimatedSlide> _toolbarSlides(WidgetTester tester) =>
    tester.widgetList<AnimatedSlide>(find.byType(AnimatedSlide)).toList();

Future<void> _pinchToZoom(WidgetTester tester) async {
  final g1 = await tester.startGesture(const Offset(250, 200));
  final g2 = await tester.startGesture(const Offset(550, 400));
  await tester.pump();
  const steps = 10.0;
  for (var i = 0; i < steps; i++) {
    await g1.moveBy(const Offset(-90, -90) / steps);
    await g2.moveBy(const Offset(90, 90) / steps);
    await tester.pump(const Duration(milliseconds: 16));
  }
  await tester.pump(const Duration(milliseconds: 100));
  await g1.up();
  await g2.up();
  await tester.pumpAndSettle();
}

Future<void> _stylusDrag(
  WidgetTester tester, {
  required PointerDeviceKind kind,
  required Offset start,
  required Offset stepDelta,
  int steps = 10,
  int stepMs = 16,
  int pointerId = 90,
}) async {
  final pointer = TestPointer(pointerId, kind);
  var ts = 1000;
  await tester.sendEventToBinding(
    pointer.down(start, timeStamp: Duration(milliseconds: ts)),
  );
  await tester.pump();
  var current = start;
  for (var i = 0; i < steps; i++) {
    ts += stepMs;
    current += stepDelta;
    await tester.sendEventToBinding(
      pointer.move(current, timeStamp: Duration(milliseconds: ts)),
    );
    await tester.pump(Duration(milliseconds: stepMs));
  }
  ts += stepMs;
  await tester.sendEventToBinding(
    pointer.up(timeStamp: Duration(milliseconds: ts)),
  );
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late ApiClient originalApi;
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');

  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('kira-stylus-reader-');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProvider, (_) async => directory.path);
    final recorder = ui.PictureRecorder();
    Canvas(
      recorder,
    ).drawRect(Offset.zero & _portrait, Paint()..color = Colors.blue);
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
    ApiClient.setTestInstance(
      _ReaderApi(_ReaderMangaApi({'ch1': _chapter('ch1')})),
    );
    await UserManager().init();
  });

  tearDown(() async {
    await ReadingHistory.flush();
    BookmarkStore().debugReset();
    ApiClient.setTestInstance(originalApi);
    teardownSecureCredentialStoreForTest();
  });

  test('AppScrollBehavior retains stylus and mouse dragDevices', () {
    const behavior = AppScrollBehavior();
    expect(
      behavior.dragDevices,
      containsAll([
        PointerDeviceKind.touch,
        PointerDeviceKind.stylus,
        PointerDeviceKind.invertedStylus,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.unknown,
        PointerDeviceKind.mouse,
      ]),
    );
  });

  for (final kind in [
    PointerDeviceKind.stylus,
    PointerDeviceKind.invertedStylus,
  ]) {
    group('${kind.name} in comic reader', () {
      testWidgets('scroll mode vertical & horizontal drag scrolls', (
        tester,
      ) async {
        await _openReader(tester);
        final beforeVertical = _scrollPosition(tester).pixels;
        await tester.drag(
          find.byType(ScrollablePositionedList),
          const Offset(0, -240),
          kind: kind,
        );
        await tester.pumpAndSettle();
        expect(_scrollPosition(tester).pixels, greaterThan(beforeVertical));

        await UserManager().reader.setScrollDirection(0);
        await tester.pumpAndSettle();
        final beforeHorizontal = _scrollPosition(tester).pixels;
        await tester.drag(
          find.byType(ScrollablePositionedList),
          const Offset(-240, 0),
          kind: kind,
        );
        await tester.pumpAndSettle();
        expect(_scrollPosition(tester).pixels, greaterThan(beforeHorizontal));
      });

      testWidgets('scroll mode single tap, double tap, and long-press zoom', (
        tester,
      ) async {
        await _openReader(
          tester,
          tapLayouts: const ReaderTapLayouts(scroll: ReaderTapNode.leaf()),
        );

        for (final slide in _toolbarSlides(tester)) {
          expect(slide.offset, isNot(Offset.zero));
        }

        // Single tap toggles toolbar after the double-tap timeout.
        await tester.tapAt(const Offset(400, 300), kind: kind);
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();
        for (final slide in _toolbarSlides(tester)) {
          expect(slide.offset, Offset.zero);
        }

        // Long press activates magnifier zoom; release restores 1.0.
        final hold = await tester.startGesture(
          const Offset(400, 300),
          kind: kind,
        );
        await tester.pump(const Duration(milliseconds: 251));
        await tester.pump(const Duration(milliseconds: 370));
        expect(
          _longPressTransform(tester).transform.getMaxScaleOnAxis(),
          closeTo(1.75, 0.01),
        );
        await hold.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 370));
        expect(
          _longPressTransform(tester).transform.getMaxScaleOnAxis(),
          closeTo(1.0, 0.01),
        );

        // Double tap opens ReaderImageViewer.
        await tester.tapAt(const Offset(400, 300), kind: kind);
        await tester.pump(const Duration(milliseconds: 100));
        await tester.tapAt(const Offset(400, 300), kind: kind);
        await tester.pumpAndSettle();
        expect(find.byType(ReaderImageViewer), findsOneWidget);
      });

      testWidgets('zoomed scroll mode pans cross-axis and flings on release', (
        tester,
      ) async {
        await _openReader(tester, longPressZoomEnabled: false);
        await _pinchToZoom(tester);
        final scaleAfterPinch = _pinchTransform(
          tester,
        ).transform.getMaxScaleOnAxis();
        expect(scaleAfterPinch, greaterThan(1.5));

        final beforeDx = _pinchTransform(tester).transform.getTranslation().x;
        await _stylusDrag(
          tester,
          kind: kind,
          start: const Offset(400, 300),
          stepDelta: const Offset(-20, 0),
          steps: 5,
        );
        final atReleaseDx = _pinchTransform(
          tester,
        ).transform.getTranslation().x;
        expect(atReleaseDx, lessThan(beforeDx));

        await tester.pump(const Duration(milliseconds: 120));
        final afterFlingDx = _pinchTransform(
          tester,
        ).transform.getTranslation().x;
        expect(afterFlingDx, lessThan(atReleaseDx));

        await tester.pumpAndSettle();
      });

      testWidgets('page mode animated single & double page swipe turns pages', (
        tester,
      ) async {
        await _openReader(tester, pageMode: true, direction: 0);
        expect(_pageController(tester).page, closeTo(0, 0.01));

        await tester.drag(
          find.byType(PageView),
          const Offset(-500, 0),
          kind: kind,
        );
        await tester.pumpAndSettle();
        expect(_pageController(tester).page, closeTo(1, 0.01));

        // Double page mode swipe.
        await UserManager().reader.setDoublePage(true);
        await tester.pumpAndSettle();
        final spreadBefore = _pageController(tester).page!.round();
        await tester.drag(
          find.byType(PageView),
          const Offset(-500, 0),
          kind: kind,
        );
        await tester.pumpAndSettle();
        expect(_pageController(tester).page!.round(), spreadBefore + 1);
      });

      testWidgets('page mode instant turn swipe and tap work', (tester) async {
        await _openReader(
          tester,
          pageMode: true,
          instantTurn: true,
          direction: 0,
          tapLayouts: ReaderTapLayouts(
            page: ReaderTapNode.split(
              axis: ReaderTapAxis.vertical,
              ratio: 0.5,
              first: const ReaderTapNode.leaf(),
              second: const ReaderTapNode.leaf(ReaderTapAction.forward),
            ),
          ),
        );
        expect(_pageController(tester).page, closeTo(0, 0.01));

        await tester.drag(
          find.byType(PageView),
          const Offset(-300, 0),
          kind: kind,
        );
        await tester.pumpAndSettle();
        expect(_pageController(tester).page, closeTo(1, 0.01));

        await tester.tapAt(const Offset(600, 300), kind: kind);
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();
        expect(_pageController(tester).page, closeTo(2, 0.01));
      });

      testWidgets('zoomed page mode pans without turning page', (tester) async {
        await _openReader(
          tester,
          pageMode: true,
          direction: 0,
          longPressZoomEnabled: false,
        );
        await _pinchToZoom(tester);
        expect(
          _pinchTransform(tester).transform.getMaxScaleOnAxis(),
          greaterThan(1.5),
        );
        final beforeTranslation = _pinchTransform(
          tester,
        ).transform.getTranslation();

        await tester.drag(
          find.byType(PageView),
          const Offset(-160, 0),
          kind: kind,
        );
        await tester.pumpAndSettle();

        expect(_pageController(tester).page, closeTo(0, 0.01));
        expect(
          _pinchTransform(tester).transform.getTranslation(),
          isNot(equals(beforeTranslation)),
        );
      });
    });
  }

  testWidgets(
    'zoomed scroll mode pans with primary mouse drag and ignores secondary drag',
    (tester) async {
      await _openReader(tester, longPressZoomEnabled: false);
      await _pinchToZoom(tester);
      expect(
        _pinchTransform(tester).transform.getMaxScaleOnAxis(),
        greaterThan(1.5),
      );

      final beforeSecondaryDx = _pinchTransform(
        tester,
      ).transform.getTranslation().x;
      final rightMouse = TestPointer(95, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(
        rightMouse.down(
          const Offset(400, 300),
          buttons: kSecondaryMouseButton,
          timeStamp: const Duration(milliseconds: 1000),
        ),
      );
      await tester.pump();
      for (var i = 1; i <= 4; i++) {
        await tester.sendEventToBinding(
          rightMouse.move(
            Offset(400 - 20.0 * i, 300),
            timeStamp: Duration(milliseconds: 1000 + 16 * i),
          ),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.sendEventToBinding(
        rightMouse.up(timeStamp: const Duration(milliseconds: 1080)),
      );
      await tester.pumpAndSettle();
      expect(
        _pinchTransform(tester).transform.getTranslation().x,
        equals(beforeSecondaryDx),
      );

      final leftMouse = TestPointer(96, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(
        leftMouse.down(
          const Offset(400, 300),
          buttons: kPrimaryMouseButton,
          timeStamp: const Duration(milliseconds: 2000),
        ),
      );
      await tester.pump();
      for (var i = 1; i <= 5; i++) {
        await tester.sendEventToBinding(
          leftMouse.move(
            Offset(400 - 20.0 * i, 300),
            timeStamp: Duration(milliseconds: 2000 + 16 * i),
          ),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.sendEventToBinding(
        leftMouse.up(timeStamp: const Duration(milliseconds: 2096)),
      );
      await tester.pump();
      expect(
        _pinchTransform(tester).transform.getTranslation().x,
        lessThan(beforeSecondaryDx),
      );
      await tester.pumpAndSettle();
    },
  );
}
