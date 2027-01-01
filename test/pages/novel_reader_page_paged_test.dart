import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/api/novel/novel_api.dart';
import 'package:kira/models/novel.dart';
import 'package:kira/models/novel_reader_rich.dart';
import 'package:kira/models/novel_reader_settings.dart';
import 'package:kira/models/novel_reader_status_settings.dart';
import 'package:kira/models/novel_reading_progress.dart';
import 'package:kira/pages/novel_reader/novel_reader_chapter_divider.dart';
import 'package:kira/pages/novel_reader/novel_reader_document.dart';
import 'package:kira/pages/novel_reader/novel_reader_original_epub.dart';
import 'package:kira/pages/novel_reader/novel_reader_page_view.dart';
import 'package:kira/pages/novel_reader/novel_reader_viewport.dart';
import 'package:kira/pages/novel_reader/novel_tts_bar.dart';
import 'package:kira/pages/novel_reader_page.dart';
import 'package:kira/providers/novel_providers.dart';
import 'package:kira/repositories/epub_library.dart';
import 'package:kira/repositories/novel_repository.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/theme/novel_reader_theme.dart';
import 'package:kira/utils/novel_bookmark_store.dart';
import 'package:kira/utils/novel_reading_store.dart';
import 'package:kira/widgets/novel_page_curl.dart';
import 'package:kira/widgets/reader_status_overlay.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

/// 翻页模式集成测试：点击分区、模式切换的位置交接、音量键拦截、
/// 卷末自动跳卷与进度落盘。
const _volumeChannel = MethodChannel('io.github.caolib.kira/volume');

class _Api implements NovelApi {
  @override
  bool get hasCopyToken => false;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected API access: ${invocation.memberName}');
}

class _Repository implements NovelRepository {
  _Repository(this.content);

  final Map<String, NovelVolumeContent> content;
  final calls = <String>[];

  @override
  Future<NovelVolumeContent> loadVolumeContent(
    String pathWord,
    String volumeId, {
    bool refresh = false,
  }) async {
    calls.add('$pathWord/$volumeId/$refresh');
    return content[volumeId]!;
  }

  @override
  Future<List<NovelVolume>> loadVolumes(
    String pathWord, {
    bool refresh = false,
  }) async => content.values
      .where((item) => item.detail.book.pathWord == pathWord)
      .map((item) => item.detail.volume)
      .toList();

  @override
  Future<NovelVolumeDetail> loadVolumeDetail(
    String pathWord,
    String volumeId, {
    bool refresh = false,
  }) async => content[volumeId]!.detail;

  @override
  Future<NovelVolumeContent?> getCachedVolumeContent(
    String pathWord,
    String volumeId,
  ) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError(
    'Unexpected repository access: ${invocation.memberName}',
  );
}

class _Store implements NovelReadingStore {
  _Store(this.preferences);

  final SharedPreferences preferences;
  final writes = <NovelReadingProgress>[];

  @override
  Future<NovelReadingProgress?> readProgress(String pathWord) async {
    final raw = preferences.getString('test_novel_progress_$pathWord');
    if (raw == null) return null;
    final json = jsonDecode(raw);
    return json is Map<String, dynamic>
        ? NovelReadingProgress.fromJson(json)
        : null;
  }

  @override
  Future<void> saveProgress(NovelReadingProgress progress) async {
    writes.add(progress);
    await preferences.setString(
      'test_novel_progress_${progress.pathWord}',
      jsonEncode(progress.toJson()),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError(
    'Unexpected reading store access: ${invocation.memberName}',
  );
}

NovelVolumeContent _volume({
  String book = 'book',
  String id = 'v1',
  int entries = 3,
  int paragraphs = 100,
  List<List<String>>? entryTexts,
  String? previous,
  String? next,
}) {
  final texts = entryTexts ?? _texts(id, List.filled(entries, paragraphs));
  final parsed = <NovelReaderEntry>[
    for (var entry = 0; entry < texts.length; entry++)
      NovelReaderEntry(
        entryIndex: entry,
        entry: NovelContentEntry(name: '$id chapter $entry', contentType: 1),
        paragraphs: texts[entry],
      ),
  ];
  return NovelVolumeContent(
    detail: NovelVolumeDetail(
      book: NovelBook(pathWord: book, name: '$book title'),
      volume: NovelVolume(
        id: id,
        name: '$id volume',
        bookPathWord: book,
        prev: previous,
        next: next,
        contents: parsed.map((item) => item.entry).toList(),
      ),
    ),
    entries: parsed,
  );
}

class _BookWebViewPlatform extends InAppWebViewPlatform {
  final pages = <_BookWebView>[];

  @override
  PlatformInAppWebViewWidget createPlatformInAppWebViewWidget(
    PlatformInAppWebViewWidgetCreationParams params,
  ) {
    final page = _BookWebView(params);
    pages.add(page);
    return page;
  }
}

class _BookWebView extends PlatformInAppWebViewWidget {
  _BookWebView(super.params) : super.implementation();

  final fake = _BookWebController();
  late final controller = InAppWebViewController.fromPlatform(platform: fake);

  void created() => params.onWebViewCreated!(controller);

  void loaded([WebUri? url]) =>
      params.onLoadStop!(controller, url ?? WebUri('about:blank'));

  void ready() {
    created();
    loaded();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();

  @override
  T controllerFromPlatform<T>(PlatformInAppWebViewController controller) =>
      params.controllerFromPlatform!.call(controller) as T;

  @override
  void dispose() {}
}

class _BookWebController extends PlatformInAppWebViewController {
  _BookWebController()
    : super.implementation(
        const PlatformInAppWebViewControllerCreationParams(id: 0),
      );

  late JavaScriptHandlerCallback post;
  String? script;
  WebUri? requestedUrl;

  @override
  Future<void> loadUrl({
    required URLRequest urlRequest,
    Uri? iosAllowingReadAccessTo,
    WebUri? allowingReadAccessTo,
  }) async {
    requestedUrl = urlRequest.url;
  }

  @override
  void addJavaScriptHandler({
    required String handlerName,
    required JavaScriptHandlerCallback callback,
  }) {
    post = callback;
  }

  @override
  Future<dynamic> evaluateJavascript({
    required String source,
    ContentWorld? contentWorld,
  }) async {
    script = source;
    return null;
  }
}

class _PreparedEpubSource extends EpubNovelReaderSource {
  _PreparedEpubSource(super.library, this.content, this.layout, this.pages);

  final NovelVolumeContent content;
  final EpubOriginalLayout layout;
  final List<EpubOriginalDocument> pages;

  @override
  Future<List<NovelVolume>> loadVolumes(String pathWord) async => [
    content.detail.volume,
  ];

  @override
  Future<NovelVolumeContent?> loadContent(
    String pathWord,
    String volumeId, {
    bool refresh = false,
    bool cachedOnly = false,
  }) async => content;

  @override
  Future<EpubOriginalLayout?> loadOriginalLayout(
    String id, {
    required bool allowLegacy,
  }) async => layout;

  @override
  Future<EpubOriginalDocument> loadOriginalDocument(
    String id,
    EpubOriginalLayout layout,
    int entry,
  ) async => pages[entry];
}

// Valid RGB PNG kept large with uncompressed scanlines. Its data URL crosses
// WebView2's old HTML string limit while remaining within EPUB budgets.
Uint8List _largePagePng() {
  const width = 800;
  const height = 960;
  final header = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8)
    ..setUint8(9, 2);
  final png = BytesBuilder()..add([137, 80, 78, 71, 13, 10, 26, 10]);
  void chunk(String type, List<int> data) {
    final body = Uint8List.fromList([...ascii.encode(type), ...data]);
    final length = ByteData(4)..setUint32(0, data.length);
    final crc = ByteData(4)..setUint32(0, getCrc32(body));
    png
      ..add(length.buffer.asUint8List())
      ..add(body)
      ..add(crc.buffer.asUint8List());
  }

  chunk('IHDR', header.buffer.asUint8List());
  chunk(
    'IDAT',
    ZLibCodec(level: 0).encode(Uint8List((1 + width * 3) * height)),
  );
  chunk('IEND', []);
  return png.takeBytes();
}

class _EpubPagePaths extends PathProviderPlatform {
  _EpubPagePaths(this.cache);

  final Directory cache;

  @override
  Future<String?> getTemporaryPath() async => cache.path;
}

Future<(EpubBook, _PreparedEpubSource)> _originalBook({
  required bool mixed,
  bool largePage = false,
  bool hybrid = false,
}) async {
  final dir = Directory.systemTemp.createTempSync('kira-original-reader-');
  addTearDown(() => dir.deleteSync(recursive: true));
  final library = EpubLibrary(
    rootDirectory: () async => Directory('${dir.path}/library'),
  );
  final archive = Archive();
  for (final entry in <String, String>{
    'mimetype': 'application/epub+zip',
    'META-INF/container.xml':
        '<container><rootfiles><rootfile full-path="book.opf" media-type="application/oebps-package+xml"/></rootfiles></container>',
    'book.opf':
        '''
<package version="3.0"><metadata><title>样书</title></metadata><manifest>
<item id="intro" href="intro.xhtml" media-type="application/xhtml+xml"/>
<item id="page" href="page.xhtml" media-type="application/xhtml+xml"/>
${largePage || hybrid ? '<item id="image" href="page.png" media-type="image/png"/>' : ''}
${hybrid ? '''<item id="complex" href="complex.xhtml" media-type="application/xhtml+xml"/>
<item id="tail" href="tail.xhtml" media-type="application/xhtml+xml"/>''' : ''}
</manifest><spine page-progression-direction="rtl"><itemref idref="intro"/>
<itemref idref="page" ${mixed ? 'properties="rendition:layout-pre-paginated"' : ''}/>
${hybrid ? '<itemref idref="complex" properties="rendition:layout-pre-paginated"/><itemref idref="image" properties="rendition:layout-pre-paginated"/><itemref idref="tail"/>' : ''}
</spine></package>''',
    'intro.xhtml':
        '<html><head><title>序章</title></head><body><p>序章第一段</p><p>序章第二段</p></body></html>',
    'page.xhtml': '''<html><head><title>第二章</title>
<meta name="viewport" content="width=640,height=960"/></head>
<body>${hybrid ? '  <div><svg width="100%" height="100%" viewBox="0 0 640 960"><image href="page.png" width="640" height="960" aria-label="整页插画"/></svg></div>' : '<p>第二章正文</p>${largePage ? '<img src="page.png"/>' : ''}'}</body></html>''',
    if (hybrid) ...{
      'complex.xhtml': '''<html><head><title>复杂页</title>
<meta name="viewport" content="width=640,height=960"/></head>
<body><p style="position:absolute;left:120px">不能重排</p></body></html>''',
      'tail.xhtml':
          '<html><head><title>末章</title></head><body><p>末章正文</p></body></html>',
    },
  }.entries) {
    final file = ArchiveFile.bytes(entry.key, utf8.encode(entry.value));
    if (entry.key == 'mimetype') file.compression = CompressionType.none;
    archive.addFile(file);
  }
  if (largePage || hybrid) {
    archive.addFile(
      ArchiveFile.bytes(
        'page.png',
        largePage
            ? _largePagePng()
            : base64Decode(
                'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR4nGNgAAIAAAUAAXpeqz8AAAAASUVORK5CYII=',
              ),
      ),
    );
  }
  final file = File('${dir.path}/book.epub')
    ..writeAsBytesSync(ZipEncoder().encodeBytes(archive));
  final book = await library.importFile(file.path, fileName: 'book.epub');
  final source = EpubNovelReaderSource(library);
  final content = (await source.loadContent(book.id, EpubLibrary.volumeId))!;
  final layout = (await source.loadOriginalLayout(
    book.id,
    allowLegacy: false,
  ))!;
  return (
    book,
    _PreparedEpubSource(library, content, layout, [
      for (var i = 0; i < layout.length; i++)
        await source.loadOriginalDocument(book.id, layout, i),
    ]),
  );
}

late NovelBookmarkStore _bookmarks;

/// 生成 [counts] 指定的各章节段落文本（内容仅用于区分段落）。
List<List<String>> _texts(String id, List<int> counts) => [
  for (var entry = 0; entry < counts.length; entry++)
    [
      for (var paragraph = 0; paragraph < counts[entry]; paragraph++)
        '$id entry $entry paragraph $paragraph',
    ],
];

Future<void> _seedSettings(
  WidgetTester tester,
  NovelReaderSettings settings,
) async {
  await tester.runAsync(() async {
    SharedPreferences.setMockInitialValues({
      NovelReaderSettings.storageKey: jsonEncode(settings.toJson()),
    });
    await SharedPreferences.getInstance();
  });
}

Future<void> _mount(
  WidgetTester tester, {
  required _Repository repository,
  required _Store store,
  bool paged = true,
  NovelReaderSettings? settings,
  String book = 'book',
  String volume = 'v1',
  bool settle = true,
  EpubNovelReaderSource? source,
  bool resume = false,
}) async {
  await _seedSettings(
    tester,
    settings ??
        NovelReaderSettings(
          mode: paged ? NovelReaderMode.paged : NovelReaderMode.scroll,
        ),
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        novelRepositoryProvider.overrideWithValue(repository),
        novelReadingStoreProvider.overrideWithValue(store),
        novelBookmarkStoreProvider.overrideWithValue(_bookmarks),
        novelApiProvider.overrideWithValue(_Api()),
      ],
      child: wrapWithApp(
        NovelReaderPage(
          pathWord: book,
          volumeId: volume,
          source: source,
          resume: resume,
        ),
        wrapInScaffold: false,
      ),
    ),
  );
  if (settle) await _settle(tester);
}

Future<void> _settle(WidgetTester tester) async {
  for (var frame = 0; frame < 8; frame++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 20));
  }
  await tester.pumpAndSettle(
    const Duration(milliseconds: 20),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 3),
  );
}

Future<void> _remove(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await _settle(tester);
}

NovelReaderPageViewState _pager(WidgetTester tester) =>
    tester.state<NovelReaderPageViewState>(find.byType(NovelReaderPageView));

NovelReaderLocation _pagedLocation(WidgetTester tester) =>
    _pager(tester).currentLocation!;

/// 工具栏收起时只是滑出屏幕（保留在树里做过渡），所以按位移判断显隐。
bool _toolbarHidden(WidgetTester tester) {
  final slide = tester.widget<AnimatedSlide>(
    find.ancestor(
      of: find.byKey(const ValueKey('novel-reader-back')),
      matching: find.byType(AnimatedSlide),
    ),
  );
  return slide.offset.dy != 0;
}

/// 模拟原生侧的音量键回调。
Future<void> _pressVolume(WidgetTester tester, String method) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    _volumeChannel.name,
    const StandardMethodCodec().encodeMethodCall(MethodCall(method)),
    (ByteData? _) {},
  );
  await _settle(tester);
}

/// 顶部屏障区域：底部弹层之外，点按即关闭弹层。
Future<void> _dismissSheet(WidgetTester tester) async {
  await tester.tapAt(const Offset(400, 40));
  await _settle(tester);
}

Future<void> _showToolbar(WidgetTester tester) async {
  if (!_toolbarHidden(tester)) return;
  final surface = find.byType(NovelReaderPageView).evaluate().isNotEmpty
      ? find.byType(NovelReaderPageView)
      : find.byType(NovelReaderViewport);
  await tester.tapAt(tester.getCenter(surface));
  await _settle(tester);
  expect(_toolbarHidden(tester), isFalse);
}

Future<void> _openSettings(WidgetTester tester) async {
  await _showToolbar(tester);
  await tester.tap(find.byKey(const ValueKey('novel-reader-settings')));
  await _settle(tester);
}

Future<void> _tapSheetSwitch(WidgetTester tester, String key) async {
  final expand = find.descendant(
    of: find.byKey(const ValueKey('novel-page-turn-settings')),
    matching: find.byIcon(AppGlyph.expand),
  );
  if (expand.evaluate().isNotEmpty) {
    await tester.ensureVisible(expand);
    await _settle(tester);
    await tester.tap(expand);
    await _settle(tester);
  }
  final finder = find.descendant(
    of: find.byKey(ValueKey(key)),
    matching: find.byType(Switch),
  );
  await tester.ensureVisible(finder);
  await _settle(tester);
  await tester.tap(finder);
  await _settle(tester);
}

Future<void> _slideTo(WidgetTester tester, double item) async {
  await _showToolbar(tester);
  final slider = tester.widget<Slider>(
    find.byKey(const ValueKey('novel-reader-progress')),
  );
  slider.onChanged!(item);
  slider.onChangeEnd!(item);
  await _settle(tester);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Store store;
  late _Repository repository;

  setUp(() async {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({});
    store = _Store(await SharedPreferences.getInstance());
    _bookmarks = NovelBookmarkStore.forTesting(
      prefs: Future.value(store.preferences),
    );
    repository = _Repository({'v1': _volume()});
  });

  tearDown(teardownSecureCredentialStoreForTest);

  for (final mode in NovelReaderMode.values) {
    testWidgets(
      'EPUB chapter divider stays centered and themed (${mode.name})',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(375, 812);
        addTearDown(tester.view.reset);
        final dispatcher = tester.platformDispatcher;
        dispatcher.platformBrightnessTestValue = Brightness.light;
        addTearDown(dispatcher.clearPlatformBrightnessTestValue);
        final (book, source) = (await tester.runAsync(
          () => _originalBook(mixed: false),
        ))!;
        final settings = NovelReaderSettings(
          mode: mode,
          lightThemeId: 'green',
          darkThemeId: 'dark',
        );
        await _mount(
          tester,
          repository: repository,
          store: store,
          source: source,
          book: book.id,
          volume: EpubLibrary.volumeId,
          settings: settings,
        );
        final divider = find.byType(NovelReaderChapterDivider);
        final ornament = find.descendant(
          of: divider,
          matching: find.byType(CustomPaint),
        );
        expect(divider, findsOneWidget);
        expect(tester.getSize(divider).height, 32);
        final bounds = tester.getRect(ornament);
        expect(bounds.size, const Size(88, 10));
        expect(bounds.center, tester.getCenter(divider));
        expect(bounds.center.dx, 375 / 2);
        expect(
          bounds.top,
          greaterThan(tester.getBottomLeft(find.text('序章第二段')).dy),
        );
        expect(
          bounds.bottom,
          lessThan(tester.getTopLeft(find.text('第二章正文')).dy),
        );

        void expectOrnament(Brightness brightness) {
          final color = NovelReaderPalette.resolve(
            settings,
            brightness,
          ).foreground;
          final pattern = paints
            ..path(color: color, includes: [const Offset(44, 5)]);
          for (final distance in const [13.0, 26.0, 39.0]) {
            pattern
              ..circle(x: 44 - distance, y: 5, radius: 2.5, color: color)
              ..circle(x: 44 + distance, y: 5, radius: 2.5, color: color);
          }
          expect(tester.renderObject(ornament), pattern);
        }

        expectOrnament(Brightness.light);
        dispatcher.platformBrightnessTestValue = Brightness.dark;
        await _settle(tester);
        expect(tester.getRect(ornament), bounds);
        expectOrnament(Brightness.dark);
        await _remove(tester);
      },
    );
  }

  for (final paged in [false, true]) {
    testWidgets(
      'mixed EPUB only opens complex pages in WebView (paged=$paged)',
      (tester) async {
        final (book, source) = (await tester.runAsync(
          () => _originalBook(mixed: true, hybrid: true),
        ))!;
        final platform = _BookWebViewPlatform();
        final previousPlatform = InAppWebViewPlatform.instance;
        InAppWebViewPlatform.instance = platform;
        if (previousPlatform != null) {
          addTearDown(() => InAppWebViewPlatform.instance = previousPlatform);
        }
        await _mount(
          tester,
          repository: repository,
          store: store,
          source: source,
          book: book.id,
          volume: EpubLibrary.volumeId,
          paged: paged,
        );
        expect(platform.pages, isEmpty);
        expect(find.text('序章第一段'), findsOneWidget);

        if (paged) {
          _pager(tester).nextPage();
          await _settle(tester);
          expect(_pagedLocation(tester).anchor.entryIndex, 1);
          expect(find.bySemanticsLabel('整页插画'), findsOneWidget);
          expect(find.byType(NovelReaderChapterDivider), findsNothing);
          _pager(tester).nextPage();
        } else {
          expect(
            find.byKey(const ValueKey('novel-chapter-gap')),
            findsOneWidget,
          );
          expect(find.bySemanticsLabel('整页插画'), findsOneWidget);
          final next = find.byKey(const ValueKey(('epub-section-step', 1)));
          await tester.drag(
            find.byType(NovelReaderViewport),
            const Offset(0, -460),
          );
          await _settle(tester);
          await tester.tap(next.hitTestable());
        }
        await tester.pump();
        await tester.pump();
        final original = find.byType(NovelReaderOriginalEpub);
        expect(tester.widget<NovelReaderOriginalEpub>(original).entry, 2);
        final webView = platform.pages.single;
        expect(webView.params.initialData!.data, contains('position:absolute'));
        webView.ready();
        await _settle(tester);

        // Moving forward restores the Kira view, including another fixed image.
        await tester.tapAt(tester.getCenter(original));
        await _settle(tester);
        final webViewsBeforeLeaving = platform.pages.length;
        await tester.tap(find.byKey(const ValueKey('novel-reader-next')));
        await _settle(tester);
        expect(original, findsNothing);
        expect(platform.pages, hasLength(webViewsBeforeLeaving));
        expect(
          find.byKey(const ValueKey('novel-paragraph-3-0')),
          paged ? findsNothing : findsOneWidget,
        );
        if (paged) {
          expect(_pagedLocation(tester).anchor.entryIndex, 3);
          _pager(tester).prevPage();
        } else {
          await tester.tap(
            find.byKey(const ValueKey(('epub-section-step', -1))),
          );
        }
        await tester.pump();
        await tester.pump();
        expect(tester.widget<NovelReaderOriginalEpub>(original).entry, 2);
        expect(platform.pages.length, greaterThan(webViewsBeforeLeaving));
        platform.pages.last.ready();
        await _settle(tester);
        await _remove(tester);
      },
    );
  }

  testWidgets('mixed EPUB follows chapter end and bookmarks a fixed page', (
    tester,
  ) async {
    final (book, source) = (await tester.runAsync(
      () => _originalBook(mixed: true),
    ))!;
    final platform = _BookWebViewPlatform();
    final previousPlatform = InAppWebViewPlatform.instance;
    InAppWebViewPlatform.instance = platform;
    if (previousPlatform != null) {
      addTearDown(() => InAppWebViewPlatform.instance = previousPlatform);
    }
    await _mount(
      tester,
      repository: repository,
      store: store,
      source: source,
      book: book.id,
      volume: EpubLibrary.volumeId,
      settings: const NovelReaderSettings(epubOriginalLayout: true),
      settle: false,
    );
    for (var i = 0; i < 8 && platform.pages.isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 20));
    }
    final intro = platform.pages.single;
    expect(intro.params.initialSettings!.javaScriptEnabled, isTrue);
    expect(intro.params.initialSettings!.blockNetworkLoads, isTrue);
    intro.ready();
    intro.fake.post(['position', 1, 0.25, true, false]);
    await _settle(tester);
    final next = find.byKey(const ValueKey('epub-original-next-chapter'));
    expect(next, findsOneWidget);
    final original = find.byType(NovelReaderOriginalEpub);
    expect(tester.widget<NovelReaderOriginalEpub>(original).entry, 0);
    await tester.tap(next);
    await tester.pump();
    await tester.pump();
    final fixed = platform.pages.last;
    expect(fixed, isNot(same(intro)));
    expect(fixed.params.initialSettings!.javaScriptEnabled, isFalse);
    fixed.ready();
    await _settle(tester);
    expect(tester.widget<NovelReaderOriginalEpub>(original).entry, 1);
    await tester.tapAt(tester.getCenter(original));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('novel-reader-bookmark')));
    await _settle(tester);
    expect(
      _bookmarks.isBookmarked(
        pathWord: book.id,
        volumeId: EpubLibrary.volumeId,
        entryIndex: 1,
        paragraphIndex: 0,
      ),
      isTrue,
    );
    final previous = find.byKey(const ValueKey('novel-reader-previous'));
    expect(
      tester.getCenter(previous).dx,
      greaterThan(
        tester.getCenter(find.byKey(const ValueKey('novel-reader-next'))).dx,
      ),
    );
    await _remove(tester);
    expect(store.writes.last.entryIndex, 1);
    expect(store.writes.last.paragraphIndex, 0);
  });

  testWidgets(
    'Windows stages a large fixed EPUB page and isolates its URL',
    (tester) async {
      final platform = _BookWebViewPlatform();
      final previousPlatform = InAppWebViewPlatform.instance;
      InAppWebViewPlatform.instance = platform;
      if (previousPlatform != null) {
        addTearDown(() => InAppWebViewPlatform.instance = previousPlatform);
      }

      await tester.runAsync(() async {
        final cache = await Directory.systemTemp.createTemp('kira epub 测试 ');
        addTearDown(() => cache.deleteSync(recursive: true));
        final previousPaths = PathProviderPlatform.instance;
        PathProviderPlatform.instance = _EpubPagePaths(cache);
        addTearDown(() => PathProviderPlatform.instance = previousPaths);
        final (_, source) = await _originalBook(mixed: true, largePage: true);
        final page = source.pages[1];
        expect(page.html.length, greaterThan(2 * 1024 * 1024));
        expect(page.html.contains('data:image/png;base64,'), isTrue);
        final document = NovelReaderDocument(source.content.entries);
        final positions = <NovelReaderLocation>[];
        var errors = 0;

        Future<void> mount(int entry) => tester.pumpWidget(
          wrapWithApp(
            NovelReaderOriginalEpub(
              key: ValueKey(entry),
              entry: entry,
              load: () async => source.pages[entry],
              layout: source.layout,
              target: NovelReaderAnchor(entryIndex: entry),
              document: document,
              padding: EdgeInsets.zero,
              toolbarVisible: false,
              onPosition: (position, {required moved}) {
                expect(moved, isFalse);
                positions.add(position);
              },
              onStep: (_) {},
              onTap: () {},
              onScroll: () {},
              onLink: (_) {},
              onError: () => errors++,
            ),
          ),
        );

        Future<void> waitFor(bool Function() done) async {
          for (var i = 0; i < 200 && !done(); i++) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
            await tester.pump();
          }
          expect(done(), isTrue);
        }

        Future<_BookWebView> currentWebView() async {
          final finder = find.byType(InAppWebView);
          await waitFor(() => finder.evaluate().isNotEmpty);
          final view = tester.widget<InAppWebView>(finder).platform;
          return view as _BookWebView;
        }

        await mount(1);
        final fixed = await currentWebView();
        expect(fixed.params.initialData, isNull);
        expect(fixed.params.initialUrlRequest, isNull);
        fixed.created();
        final url = fixed.fake.requestedUrl!;
        final file = File.fromUri(url.uriValue);
        expect(fixed.params.initialSettings!.javaScriptEnabled, isFalse);
        expect(fixed.params.initialSettings!.allowFileAccess, isFalse);
        expect(fixed.params.initialSettings!.blockNetworkLoads, isTrue);
        expect(fixed.params.initialSettings!.useShouldInterceptRequest, isTrue);
        expect(file.parent.parent.path, cache.path);
        expect(await file.readAsString() == page.html, isTrue);

        Future<NavigationActionPolicy?> navigate(
          WebUri uri, {
          bool mainFrame = true,
        }) => fixed.params.shouldOverrideUrlLoading!(
          fixed.controller,
          NavigationAction(
            request: URLRequest(url: uri),
            isForMainFrame: mainFrame,
          ),
        );
        Future<WebResourceResponse?> request(
          WebUri uri, {
          String method = 'GET',
        }) => fixed.params.shouldInterceptRequest!(
          fixed.controller,
          WebResourceRequest(url: uri, method: method),
        );

        expect(await navigate(url), NavigationActionPolicy.ALLOW);
        expect(
          await navigate(url, mainFrame: false),
          NavigationActionPolicy.CANCEL,
        );
        expect(await request(url), isNull);
        expect((await request(url, method: 'POST'))!.data, isEmpty);
        expect(await request(WebUri('data:image/png;base64,')), isNull);
        for (final denied in [
          WebUri.uri(file.parent.uri.resolve('other.html')),
          WebUri('file://example.invalid/shared/page.html'),
          WebUri('https://example.invalid/page'),
          WebUri.uri(url.replace(query: 'extra=1')),
        ]) {
          expect(await navigate(denied), NavigationActionPolicy.CANCEL);
          expect((await request(denied))!.data, isEmpty);
        }

        fixed.loaded(); // the initial blank document must not advance progress
        expect(positions, isEmpty);
        fixed.loaded(url);
        await tester.pump();
        expect(positions.single.anchor.entryIndex, 1);
        expect(positions.single.anchor.paragraphIndex, 0);

        fixed.params.onReceivedError!(
          fixed.controller,
          WebResourceRequest(url: url, isForMainFrame: true),
          WebResourceError(
            description: 'local page failed',
            type: WebResourceErrorType.UNKNOWN,
          ),
        );
        await waitFor(() => errors == 1 && !file.parent.existsSync());
        expect(find.text('local page failed'), findsOneWidget);
        expect(await navigate(url), NavigationActionPolicy.CANCEL);
        expect((await request(url))!.data, isEmpty);

        await tester.tap(find.text('重试'));
        final retry = await currentWebView();
        retry.created();
        final retryUrl = retry.fake.requestedUrl!;
        final retryFile = File.fromUri(retryUrl.uriValue);
        expect(retryUrl, isNot(url));
        // Turn again before the retried page has finished loading.
        await mount(0);
        final intro = await currentWebView();
        await waitFor(() => !retryFile.parent.existsSync());
        retry.loaded(retryUrl);
        expect(positions, hasLength(1));
        intro.created();
        final introUrl = intro.fake.requestedUrl!;
        final introFile = File.fromUri(introUrl.uriValue);
        intro.loaded(introUrl);
        expect(intro.fake.script, isNotNull);
        await tester.pumpWidget(const SizedBox());
        await waitFor(() => !introFile.parent.existsSync());
        expect(await cache.list().isEmpty, isTrue);
      });
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'EPUB layout toggle preserves old progress when position has no counterpart',
    (tester) async {
      final (book, source) = (await tester.runAsync(
        () => _originalBook(mixed: false),
      ))!;
      final platform = _BookWebViewPlatform();
      final previousPlatform = InAppWebViewPlatform.instance;
      InAppWebViewPlatform.instance = platform;
      // The plugin's setter cannot restore null; each test file has its own isolate.
      if (previousPlatform != null) {
        addTearDown(() => InAppWebViewPlatform.instance = previousPlatform);
      }
      await tester.runAsync(
        () => store.saveProgress(
          NovelReadingProgress(
            pathWord: book.id,
            name: book.title,
            cover: '',
            volumeId: EpubLibrary.volumeId,
            volumeName: book.title,
            chapterName: '序章',
            paragraphIndex: 1,
            updatedAt: DateTime(2026, 11),
          ),
        ),
      );
      await _mount(
        tester,
        repository: repository,
        store: store,
        source: source,
        book: book.id,
        volume: EpubLibrary.volumeId,
        resume: true,
        settings: const NovelReaderSettings(),
      );
      expect(find.byType(NovelReaderViewport), findsOneWidget);
      await _openSettings(tester);
      final toggle = find.byKey(const ValueKey('epub-original-layout'));
      expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
      tester.widget<SwitchListTile>(toggle).onChanged!(true);
      await tester.pump();
      await tester.pump();
      await tester.pump();
      final webView = platform.pages.single;
      webView.ready();
      await tester.pump();
      expect(webView.fake.script, contains(')(1, '));
      webView.fake.post(['position', 0, 0, false, false]);
      await _settle(tester);
      final writeCount = store.writes.length;
      await _remove(tester);
      expect(store.writes.length, writeCount);
      expect((await store.readProgress(book.id))!.paragraphIndex, 1);
    },
  );

  for (final paged in [false, true]) {
    testWidgets('EPUB paints images in body order (paged=$paged)', (
      tester,
    ) async {
      final dir = Directory.systemTemp.createTempSync('kira-epub-reader-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}${Platform.pathSeparator}illustration.png')
        ..writeAsBytesSync(
          base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR4nGNgAAIAAAUAAXpeqz8AAAAASUVORK5CYII=',
          ),
        );
      const chapter = NovelContentEntry(name: 'Chapter', contentType: 1);
      final content = NovelVolumeContent(
        detail: const NovelVolumeDetail(
          book: NovelBook(pathWord: 'book', name: 'Imported book'),
          volume: NovelVolume(
            id: 'v1',
            name: 'Imported book',
            contents: [chapter],
          ),
          toc: [],
        ),
        entries: [
          NovelReaderEntry(
            entryIndex: 0,
            entry: chapter,
            showTitle: false,
            paragraphs: const ['Before image', '', 'After image'],
            richParagraphs: {
              1: NovelReaderRichParagraph(
                imagePath: file.path,
                imageAlt: 'Book illustration',
                imageAspectRatio: 8,
              ),
            },
          ),
        ],
      );
      await _mount(
        tester,
        repository: _Repository({'v1': content}),
        store: store,
        settings: NovelReaderSettings(
          mode: paged ? NovelReaderMode.paged : NovelReaderMode.scroll,
          ignoreBlankParagraphs: true,
        ),
      );
      final illustration = find.byWidgetPredicate(
        (widget) =>
            widget is Image && widget.semanticLabel == 'Book illustration',
      );
      expect(illustration, findsOneWidget);
      final bounds = tester.getRect(illustration);
      expect(
        bounds.top,
        greaterThan(tester.getBottomLeft(find.text('Before image')).dy),
      );
      expect(
        bounds.bottom,
        lessThan(tester.getTopLeft(find.text('After image')).dy),
      );
      expect(tester.takeException(), isNull);
      await _remove(tester);
    });

    testWidgets('EPUB link, return and nested TOC (paged=$paged)', (
      tester,
    ) async {
      final entries = <NovelReaderEntry>[
        NovelReaderEntry(
          entryIndex: 0,
          entry: const NovelContentEntry(name: 'Chapter', contentType: 1),
          showTitle: false,
          paragraphs: [
            'Open footnote',
            ..._texts('body', [32]).single,
          ],
          richParagraphs: const {
            0: NovelReaderRichParagraph(
              runs: [
                NovelReaderTextRun(
                  start: 0,
                  end: 13,
                  target: NovelReaderTarget(entryIndex: 1, paragraphIndex: 1),
                ),
              ],
            ),
          },
        ),
        const NovelReaderEntry(
          entryIndex: 1,
          entry: NovelContentEntry(name: 'Imported book', contentType: 1),
          showTitle: false,
          paragraphs: ['First note', 'Target note'],
        ),
        NovelReaderEntry(
          entryIndex: 2,
          entry: const NovelContentEntry(name: 'Imported book', contentType: 1),
          showTitle: false,
          paragraphs: _texts('nested', [80]).single,
        ),
      ];
      final content = NovelVolumeContent(
        detail: NovelVolumeDetail(
          book: const NovelBook(pathWord: 'book', name: 'Imported book'),
          volume: NovelVolume(
            id: 'v1',
            name: 'Imported book',
            contents: [for (final entry in entries) entry.entry],
          ),
          toc: const [
            NovelReaderTocItem(
              title: 'Chapter',
              target: NovelReaderTarget(entryIndex: 0),
            ),
            NovelReaderTocItem(
              title: 'Nested entry',
              depth: 1,
              target: NovelReaderTarget(entryIndex: 1, paragraphIndex: 1),
            ),
          ],
        ),
        entries: entries,
      );
      await _mount(
        tester,
        repository: _Repository({'v1': content}),
        store: store,
        paged: paged,
      );
      final link = find.text('Open footnote', findRichText: true);
      expect(link, findsOneWidget);
      await tester.tapAt(tester.getTopLeft(link) + const Offset(15, 14));
      await _settle(tester);
      expect(find.text('Target note').hitTestable(), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('epub-return-to-text')));
      await _settle(tester);
      expect(link.hitTestable(), findsOneWidget);
      await _showToolbar(tester);
      await tester.tap(find.byKey(const ValueKey('novel-reader-contents')));
      await _settle(tester);
      final chapterTile = tester.widget<ListTile>(
        find.byKey(const ValueKey('epub-toc-0')),
      );
      final nestedTile = tester.widget<ListTile>(
        find.byKey(const ValueKey('epub-toc-1')),
      );
      expect(
        nestedTile.contentPadding!.horizontal,
        greaterThan(chapterTile.contentPadding!.horizontal),
      );
      await tester.tap(find.text('Nested entry'));
      await _settle(tester);
      expect(find.text('Target note').hitTestable(), findsOneWidget);
      if (paged) {
        // The TOC jump shows the containing page, but its first line may
        // precede the heading. The next page is entirely in the chapter.
        final surface = find.byKey(const ValueKey('novel-page-surface'));
        final bounds = tester.getRect(surface);
        await tester.tapAt(Offset(bounds.right - 20, bounds.center.dy));
        await _settle(tester);
      }
      expect(tester.takeException(), isNull);
      await _remove(tester);
      expect(store.writes.last.chapterName, 'Nested entry');
      if (!paged) {
        expect(store.writes.last.entryIndex, 1);
        expect(store.writes.last.paragraphIndex, 1);
      }
    });
  }

  testWidgets('dragging the sheet curls it and settles on release', (
    tester,
  ) async {
    await _mount(tester, repository: repository, store: store);
    final start = _pagedLocation(tester);
    final surface = find.byKey(const ValueKey('novel-page-surface'));
    // 缓慢拖过约 1/3 视口：松手后落页。
    final gesture = await tester.startGesture(tester.getCenter(surface));
    for (var step = 0; step < 6; step++) {
      await gesture.moveBy(const Offset(-60, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    // 拖动过程中显示卷曲（被翻起的页与露出的页同时在场）。
    expect(find.byType(NovelPageCurl), findsOneWidget);
    await gesture.up();
    await _settle(tester);
    expect(find.byType(NovelPageCurl), findsNothing, reason: '落页后回到静止页');
    expect(_pagedLocation(tester).progress, greaterThan(start.progress));

    // 反向拖回：落回原页，位置与翻页前一致。
    final gestureBack = await tester.startGesture(tester.getCenter(surface));
    for (var step = 0; step < 6; step++) {
      await gestureBack.moveBy(const Offset(60, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gestureBack.up();
    await _settle(tester);
    expect(find.byType(NovelPageCurl), findsNothing);
    expect(_pagedLocation(tester).progress, closeTo(start.progress, 1e-9));
    expect(tester.takeException(), isNull);
    await _remove(tester);
  });

  testWidgets('a short drag does not turn the page', (tester) async {
    await _mount(tester, repository: repository, store: store);
    final start = _pagedLocation(tester);
    // 只拖 40px（不足 1/3 视口）且松手时速度低：回弹不翻页。
    final gesture = await tester.startGesture(const Offset(700, 300));
    await gesture.moveBy(const Offset(-40, 0));
    await tester.pump(const Duration(milliseconds: 200));
    await gesture.up();
    await _settle(tester);
    expect(find.byType(NovelPageCurl), findsNothing);
    expect(_pagedLocation(tester).progress, closeTo(start.progress, 1e-9));
    expect(tester.takeException(), isNull);
    await _remove(tester);
  });

  for (final realistic in [true, false]) {
    for (final instant in [true, false]) {
      testWidgets(
        'paged taps dismiss toolbar before turning realistic=$realistic instant=$instant',
        (tester) async {
          await _mount(
            tester,
            repository: repository,
            store: store,
            settings: NovelReaderSettings(
              mode: NovelReaderMode.paged,
              realisticPageTurn: realistic,
              instantPageTurn: instant,
            ),
          );
          expect(find.byType(NovelReaderPageView), findsOneWidget);
          expect(find.byType(NovelReaderViewport), findsNothing);
          final start = _pagedLocation(tester).progress;
          expect(_toolbarHidden(tester), isTrue);
          await _showToolbar(tester);
          expect(_pagedLocation(tester).progress, closeTo(start, 1e-9));
          expect(_toolbarHidden(tester), isFalse);

          // 工具栏显示时点右侧只收起；再次点击才翻到下一页。
          await tester.tapAt(const Offset(700, 300));
          await _settle(tester);
          expect(_pagedLocation(tester).progress, closeTo(start, 1e-9));
          expect(_toolbarHidden(tester), isTrue);
          await tester.tapAt(const Offset(700, 300));
          await _settle(tester);
          final next = _pagedLocation(tester).progress;
          expect(next, greaterThan(start));

          // 在可回翻的页面唤出工具栏，点左侧同样先收起、不翻页。
          await tester.tapAt(const Offset(400, 300));
          await _settle(tester);
          expect(_toolbarHidden(tester), isFalse);
          expect(_pagedLocation(tester).progress, closeTo(next, 1e-9));
          await tester.tapAt(const Offset(100, 300));
          await _settle(tester);
          expect(_pagedLocation(tester).progress, closeTo(next, 1e-9));
          expect(_toolbarHidden(tester), isTrue);
          await tester.tapAt(const Offset(100, 300));
          await _settle(tester);
          expect(_pagedLocation(tester).progress, closeTo(start, 1e-9));

          // 中间区域只切换工具栏，不改变位置。
          await tester.tapAt(const Offset(400, 300));
          await _settle(tester);
          expect(_toolbarHidden(tester), isFalse);
          await tester.tapAt(const Offset(400, 300));
          await _settle(tester);
          expect(_toolbarHidden(tester), isTrue);
          expect(_pagedLocation(tester).progress, closeTo(start, 1e-9));
          expect(tester.takeException(), isNull);
          await _remove(tester);
        },
      );
    }
  }

  testWidgets('switching scroll to paged keeps the reading position', (
    tester,
  ) async {
    await _mount(tester, repository: repository, store: store, paged: false);
    await _slideTo(tester, 150);
    final before = tester
        .state<NovelReaderViewportState>(find.byType(NovelReaderViewport))
        .currentLocation!;
    expect(before.itemIndex, 150);
    await _openSettings(tester);
    await tester.tap(find.text('翻页'));
    await _settle(tester);
    await _dismissSheet(tester);
    expect(find.byType(NovelReaderPageView), findsOneWidget);
    expect(find.byType(NovelReaderViewport), findsNothing);
    final after = _pagedLocation(tester);
    // 页首段落不晚于切换前的位置，且与旧进度基本连续（误差小于一页）。
    expect(after.itemIndex, lessThanOrEqualTo(before.itemIndex));
    expect(after.progress, closeTo(before.progress, 0.06));
    expect(tester.takeException(), isNull);
    await _remove(tester);
  });

  testWidgets('volume keys turn pages only when paged and enabled', (
    tester,
  ) async {
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      _volumeChannel,
      (call) async {
        calls.add(call.method);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        _volumeChannel,
        null,
      ),
    );
    await _mount(tester, repository: repository, store: store);
    expect(calls, contains('enable'));
    final start = _pagedLocation(tester).progress;
    // 音量- 下一页、音量+ 上一页（与漫画一致）。
    await _pressVolume(tester, 'volumeDown');
    expect(_pagedLocation(tester).progress, greaterThan(start));
    await _pressVolume(tester, 'volumeUp');
    expect(_pagedLocation(tester).progress, closeTo(start, 1e-9));
    // 关掉开关后立即解除拦截，音量键不再翻页。
    await tester.tapAt(const Offset(400, 300));
    await _settle(tester);
    await _openSettings(tester);
    await _tapSheetSwitch(tester, 'novel-volume-key');
    expect(calls.last, 'disable');
    await _dismissSheet(tester);
    final held = _pagedLocation(tester).progress;
    await _pressVolume(tester, 'volumeUp');
    expect(_pagedLocation(tester).progress, closeTo(held, 1e-9));
    expect(tester.takeException(), isNull);
    await _remove(tester);
  });

  testWidgets('scroll mode never intercepts the volume keys', (tester) async {
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      _volumeChannel,
      (call) async {
        calls.add(call.method);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        _volumeChannel,
        null,
      ),
    );
    await _mount(tester, repository: repository, store: store, paged: false);
    expect(calls, isNot(contains('enable')));
    expect(find.byType(NovelReaderViewport), findsOneWidget);
    await _remove(tester);
  });

  testWidgets('turning past the last page opens the next volume', (
    tester,
  ) async {
    repository = _Repository({
      'v1': _volume(entries: 1, paragraphs: 6, next: 'v2'),
      'v2': _volume(id: 'v2', entries: 1, paragraphs: 6),
    });
    await _mount(tester, repository: repository, store: store);
    await _slideTo(tester, 5);
    final last = _pagedLocation(tester).progress;
    await tester.tapAt(const Offset(700, 300));
    await _settle(tester);
    expect(_pagedLocation(tester).progress, closeTo(last, 1e-9));
    expect(
      repository.calls.any((call) => call.startsWith('book/v2/')),
      isFalse,
    );
    expect(_toolbarHidden(tester), isTrue);
    await tester.tapAt(const Offset(700, 300));
    await _settle(tester);
    expect(
      repository.calls.any((call) => call.startsWith('book/v2/')),
      isTrue,
      reason: '末页继续翻页应自动进入下一卷',
    );
    expect(
      find.text('v2 chapter 0'),
      findsWidgets,
      reason: '应显示下一卷的章节名（页面标题与工具栏）',
    );
    expect(tester.takeException(), isNull);
    await _remove(tester);
  });

  testWidgets('paged mode persists the page position while turning', (
    tester,
  ) async {
    await _mount(tester, repository: repository, store: store);
    expect(_toolbarHidden(tester), isTrue);
    await tester.tapAt(const Offset(700, 300));
    await _settle(tester);
    await tester.pump(const Duration(milliseconds: 400));
    await _settle(tester);
    expect(store.writes, isNotEmpty);
    final saved = store.writes.last;
    expect(saved.progress, greaterThan(0));
    final location = _pagedLocation(tester);
    expect(saved.entryIndex, location.anchor.entryIndex);
    expect(saved.paragraphIndex, location.anchor.paragraphIndex);
    await _remove(tester);
  });

  testWidgets('leaving a volume by page turn skips the remaining chapters', (
    tester,
  ) async {
    // 末章只有一段：末页页首仍属于第 1 章。若按「下一章」处理会停在本卷
    // 中间（原地不动），正确行为是直接进入下一卷。
    repository = _Repository({
      'v1': _volume(entryTexts: _texts('v1', [40, 1]), next: 'v2'),
      'v2': _volume(id: 'v2', entries: 1, paragraphs: 6),
    });
    await _mount(tester, repository: repository, store: store);
    await _slideTo(tester, 40);
    expect(
      _pagedLocation(tester).anchor.entryIndex,
      0,
      reason: '前提：末页页首仍属于第 1 章',
    );
    await tester.tapAt(const Offset(400, 300));
    await _settle(tester);
    await tester.tapAt(const Offset(700, 300));
    await _settle(tester);
    expect(
      repository.calls.any((call) => call.startsWith('book/v2/')),
      isTrue,
      reason: '末页继续翻页应进入下一卷，而不是跳回本卷下一章',
    );
    expect(find.text('v2 chapter 0'), findsWidgets);
    expect(tester.takeException(), isNull);
    await _remove(tester);
  });

  testWidgets('turning back past the first page lands on the volume tail', (
    tester,
  ) async {
    repository = _Repository({
      'v1': _volume(entryTexts: _texts('v1', [40, 30]), next: 'v2'),
      'v2': _volume(id: 'v2', entryTexts: _texts('v2', [6]), previous: 'v1'),
    });
    await _mount(tester, repository: repository, store: store, volume: 'v2');
    await _showToolbar(tester);
    final start = _pagedLocation(tester).progress;
    await tester.tapAt(const Offset(100, 300));
    await _settle(tester);
    expect(_pagedLocation(tester).progress, closeTo(start, 1e-9));
    expect(
      repository.calls.any((call) => call.startsWith('book/v1/')),
      isFalse,
    );
    expect(_toolbarHidden(tester), isTrue);
    await tester.tapAt(const Offset(100, 300));
    await _settle(tester);
    expect(
      repository.calls.any((call) => call.startsWith('book/v1/')),
      isTrue,
      reason: '首页继续回翻应加载上一卷',
    );
    // 落在文档末段（最后一页附近），而不是末章开头（第 41/70 段）。
    expect(_pagedLocation(tester).progress, greaterThan(0.9));
    expect(tester.takeException(), isNull);
    await _remove(tester);
  });

  testWidgets('swiping past the last page opens the next volume', (
    tester,
  ) async {
    repository = _Repository({
      'v1': _volume(entries: 1, paragraphs: 60, next: 'v2'),
      'v2': _volume(id: 'v2', entries: 1, paragraphs: 6),
    });
    await _mount(tester, repository: repository, store: store);
    await _slideTo(tester, 59);
    // 末页只有回弹：滑动越界也要按卷界处理（与漫画一致）。
    await tester.drag(
      find.byKey(const ValueKey('novel-page-surface')),
      const Offset(-300, 0),
    );
    await _settle(tester);
    expect(
      repository.calls.any((call) => call.startsWith('book/v2/')),
      isTrue,
      reason: '末页继续滑动应进入下一卷',
    );
    expect(find.text('v2 chapter 0'), findsWidgets);
    expect(tester.takeException(), isNull);
    await _remove(tester);
  });

  testWidgets('pages render without overflowing the viewport', (tester) async {
    // 段距 32 时每页排满后距页底只剩约 12px：若末片段再加一次段距
    // （渲染与分页测量重复计入），Column 会高出页面并报溢出。
    await _mount(
      tester,
      repository: repository,
      store: store,
      settings: const NovelReaderSettings(
        mode: NovelReaderMode.paged,
        paragraphSpacing: 32,
      ),
    );
    expect(_toolbarHidden(tester), isTrue);
    for (var turn = 1; turn <= 6; turn++) {
      await tester.tapAt(const Offset(700, 300));
      await _settle(tester);
      expect(tester.takeException(), isNull, reason: '第 $turn 页渲染溢出');
    }
    await _remove(tester);
  });

  testWidgets(
    'changing animation settings during a turn is safe in the reader',
    (tester) async {
      await _mount(tester, repository: repository, store: store);
      await _openSettings(tester);
      final instantTile = tester.widget<SwitchListTile>(
        find.byKey(const ValueKey('novel-instant-page-turn')),
      );
      final before = _pagedLocation(tester).progress;
      _pager(tester).nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      instantTile.onChanged!(true);
      await _settle(tester);
      expect(_pagedLocation(tester).progress, greaterThan(before));
      expect(find.byType(NovelPageCurl), findsNothing);
      expect(tester.takeException(), isNull);
      await _remove(tester);
    },
  );

  testWidgets('focus mode masks top and bottom bands without blocking taps', (
    tester,
  ) async {
    await _mount(
      tester,
      repository: repository,
      store: store,
      settings: const NovelReaderSettings(
        mode: NovelReaderMode.paged,
        focusModeEnabled: true,
      ),
    );
    final height =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;
    final top = tester.getRect(
      find.byKey(const ValueKey('novel-focus-mask-top')),
    );
    final bottom = tester.getRect(
      find.byKey(const ValueKey('novel-focus-mask-bottom')),
    );
    expect(top.top, closeTo(0, 1));
    expect(top.height, closeTo(height * 0.2, 1));
    expect(bottom.bottom, closeTo(height, 1));
    expect(bottom.height, closeTo(height * (1 - 0.55), 1));
    // 遮罩触摸穿透：被遮区域点按仍能呼出工具栏。
    expect(_toolbarHidden(tester), isTrue);
    await tester.tapAt(const Offset(400, 60));
    await _settle(tester);
    expect(_toolbarHidden(tester), isFalse, reason: '遮罩不应吞掉点按');
    expect(tester.takeException(), isNull);
    await _remove(tester);
  });

  for (final mode in NovelReaderMode.values) {
    for (final position in [0, 3]) {
      for (final keepVisible in [false, true]) {
        testWidgets(
          'focus status layer $mode position $position keep visible $keepVisible',
          (tester) async {
            await tester.runAsync(() async {
              final prefs = await SharedPreferences.getInstance();
              final status = NovelReaderStatusSettings();
              await status.initFromPrefs(prefs);
              await status.setStatusOverlay(true);
              await status.setStatusOverlayPosition(position);
            });
            await _mount(
              tester,
              repository: repository,
              store: store,
              settings: NovelReaderSettings(
                mode: mode,
                focusModeEnabled: true,
                focusKeepStatusVisible: keepVisible,
              ),
            );
            expect(find.byType(ReaderStatusOverlay), findsOneWidget);
            final stack = find.ancestor(
              of: find.byKey(const ValueKey('novel-focus-mask-widget')),
              matching: find.byType(Stack),
            );
            final children = tester.widget<Stack>(stack.first).children;
            final maskAt = children.indexWhere(
              (child) => child.key == const ValueKey('novel-focus-mask-widget'),
            );
            final overlayAt = children.indexWhere(
              (child) => child.key == const ValueKey('novel-status-overlay'),
            );
            expect(maskAt, isNonNegative);
            expect(overlayAt, isNonNegative);
            expect(
              overlayAt,
              keepVisible ? greaterThan(maskAt) : lessThan(maskAt),
            );
            expect(_toolbarHidden(tester), isTrue);
            final band = tester.getRect(
              find.byKey(
                ValueKey(
                  position < 3
                      ? 'novel-focus-mask-top'
                      : 'novel-focus-mask-bottom',
                ),
              ),
            );
            final showToolbar = find.byKey(
              const ValueKey('novel-reader-show-toolbar'),
            );
            expect(band.contains(tester.getCenter(showToolbar)), isTrue);
            await tester.tap(showToolbar);
            await _settle(tester);
            expect(_toolbarHidden(tester), isFalse);
            expect(showToolbar.hitTestable(), findsNothing);
            expect(tester.takeException(), isNull);
            await _remove(tester);
          },
        );
      }
    }
  }

  for (final mode in NovelReaderMode.values) {
    for (final key in [
      'novel-focus-top',
      'novel-focus-bottom',
      'novel-focus-opacity',
    ]) {
      testWidgets('focus preview $mode $key hides and restores both bars', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(375, 850);
        addTearDown(tester.view.reset);
        await _mount(
          tester,
          repository: repository,
          store: store,
          settings: NovelReaderSettings(mode: mode, focusModeEnabled: true),
        );
        await _openSettings(tester);
        final expand = find.byKey(const ValueKey('novel-focus-details-toggle'));
        await tester.ensureVisible(expand);
        await _settle(tester);
        await tester.tap(expand);
        await _settle(tester);
        final slider = find.byKey(ValueKey(key));
        await tester.ensureVisible(slider);
        await _settle(tester);
        final surface = mode == NovelReaderMode.paged
            ? find.byType(NovelReaderPageView)
            : find.byType(NovelReaderViewport);
        final surfaceState = tester.state(surface);
        final surfaceRect = tester.getRect(surface);
        final anchor = mode == NovelReaderMode.paged
            ? _pagedLocation(tester).anchor
            : null;
        final fade = find.byKey(const ValueKey('app-sheet-fade'));
        final systemUiCalls = <MethodCall>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'SystemChrome.setEnabledSystemUIMode') {
              systemUiCalls.add(call);
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );

        final gesture = await tester.startGesture(tester.getCenter(slider));
        await gesture.moveBy(const Offset(30, 0));
        await _settle(tester);
        for (final barKey in ['novel-reader-back', 'novel-reader-settings']) {
          final bar = find.byKey(ValueKey(barKey));
          final slide = tester.widget<AnimatedSlide>(
            find.ancestor(of: bar, matching: find.byType(AnimatedSlide)),
          );
          expect(slide.offset.dy, barKey == 'novel-reader-back' ? -1.05 : 1.05);
          expect(bar.hitTestable(), findsNothing);
        }
        expect(tester.widget<AnimatedOpacity>(fade).opacity, 0);
        final before = tester.widget<Slider>(slider).value;
        await gesture.moveBy(Offset(key == 'novel-focus-top' ? -300 : 300, 0));
        await _settle(tester);
        expect(tester.widget<Slider>(slider).value, isNot(before));
        if (key == 'novel-focus-top') {
          expect(
            tester
                .getSize(find.byKey(const ValueKey('novel-focus-mask-top')))
                .height,
            closeTo(0, 1),
          );
        } else if (key == 'novel-focus-bottom') {
          expect(
            tester
                .getSize(find.byKey(const ValueKey('novel-focus-mask-bottom')))
                .height,
            closeTo(0, 1),
          );
        }
        expect(tester.state(surface), same(surfaceState));
        expect(tester.getRect(surface), surfaceRect);
        if (anchor != null) {
          final current = _pagedLocation(tester).anchor;
          expect(current.entryIndex, anchor.entryIndex);
          expect(current.paragraphIndex, anchor.paragraphIndex);
          expect(current.alignment, closeTo(anchor.alignment, 1e-6));
          expect(current.volumeId, anchor.volumeId);
        }
        expect(systemUiCalls, isEmpty, reason: '拖动预览不能切换系统栏');

        await gesture.up();
        await _settle(tester);
        expect(_toolbarHidden(tester), isFalse);
        expect(tester.widget<AnimatedOpacity>(fade).opacity, 1);
        final bottomSlide = tester.widget<AnimatedSlide>(
          find.ancestor(
            of: find.byKey(const ValueKey('novel-reader-settings')),
            matching: find.byType(AnimatedSlide),
          ),
        );
        expect(bottomSlide.offset, Offset.zero);
        expect(systemUiCalls, isEmpty);
        await tester.binding.handlePopRoute();
        await _settle(tester);
        expect(_toolbarHidden(tester), isFalse);
        expect(tester.takeException(), isNull);
        await _remove(tester);
      });
    }
  }

  testWidgets('closing settings during focus preview restores the toolbar', (
    tester,
  ) async {
    await _mount(
      tester,
      repository: repository,
      store: store,
      settings: const NovelReaderSettings(focusModeEnabled: true),
    );
    await _openSettings(tester);
    final expand = find.byKey(const ValueKey('novel-focus-details-toggle'));
    await tester.ensureVisible(expand);
    await _settle(tester);
    await tester.tap(expand);
    await _settle(tester);
    final slider = find.byKey(const ValueKey('novel-focus-top'));
    await tester.ensureVisible(slider);
    await _settle(tester);
    final control = tester.widget<Slider>(slider);
    control.onChangeStart!(control.value);
    await _settle(tester);
    expect(_toolbarHidden(tester), isTrue);
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(_toolbarHidden(tester), isFalse);
    expect(tester.takeException(), isNull);
    await _remove(tester);
  });

  testWidgets('focus status visibility updates live and persists', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final status = NovelReaderStatusSettings();
      await status.initFromPrefs(await SharedPreferences.getInstance());
      await status.setStatusOverlay(true);
    });
    await _mount(
      tester,
      repository: repository,
      store: store,
      settings: const NovelReaderSettings(
        mode: NovelReaderMode.paged,
        focusModeEnabled: true,
      ),
    );
    final overlayState = tester.state(find.byType(ReaderStatusOverlay));
    final location = _pagedLocation(tester).anchor;
    await _openSettings(tester);
    final expand = find.byKey(const ValueKey('novel-focus-details-toggle'));
    await tester.ensureVisible(expand);
    await _settle(tester);
    await tester.tap(expand);
    await _settle(tester);
    for (final value in [true, false]) {
      final tile = find.byKey(
        const ValueKey('novel-focus-keep-status-visible'),
      );
      await tester.ensureVisible(tile);
      await _settle(tester);
      await tester.tap(tile);
      await _settle(tester);
      expect(tester.widget<SwitchListTile>(tile).value, value);
      final stack = find.ancestor(
        of: find.byKey(const ValueKey('novel-focus-mask-widget')),
        matching: find.byType(Stack),
      );
      final children = tester.widget<Stack>(stack.first).children;
      final maskAt = children.indexWhere(
        (child) => child.key == const ValueKey('novel-focus-mask-widget'),
      );
      final overlayAt = children.indexWhere(
        (child) => child.key == const ValueKey('novel-status-overlay'),
      );
      expect(overlayAt, value ? greaterThan(maskAt) : lessThan(maskAt));
      expect(
        tester.state(find.byType(ReaderStatusOverlay, skipOffstage: false)),
        same(overlayState),
      );
      final current = _pagedLocation(tester).anchor;
      expect(current.entryIndex, location.entryIndex);
      expect(current.paragraphIndex, location.paragraphIndex);
      expect(current.alignment, closeTo(location.alignment, 1e-6));
      expect(current.volumeId, location.volumeId);
      await tester.runAsync(() async {
        expect(
          (await NovelReaderSettings.load()).focusKeepStatusVisible,
          value,
        );
      });
    }
    expect(tester.takeException(), isNull);
    await _remove(tester);
  });

  testWidgets('focus keep status visible does not enable a disabled overlay', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final status = NovelReaderStatusSettings();
      await status.initFromPrefs(await SharedPreferences.getInstance());
      await status.setStatusOverlay(false);
    });
    await _mount(
      tester,
      repository: repository,
      store: store,
      settings: const NovelReaderSettings(
        mode: NovelReaderMode.paged,
        focusModeEnabled: true,
        focusKeepStatusVisible: true,
      ),
    );
    expect(find.byKey(const ValueKey('novel-focus-mask')), findsOneWidget);
    expect(find.byType(ReaderStatusOverlay), findsNothing);
    expect(tester.takeException(), isNull);
    await _remove(tester);
  });

  testWidgets('focus mode is off by default and hides the mask', (
    tester,
  ) async {
    await _mount(tester, repository: repository, store: store);
    expect(find.byKey(const ValueKey('novel-focus-mask')), findsNothing);
    await _remove(tester);
  });

  testWidgets('toolbar button toggles the focus mask and persists it', (
    tester,
  ) async {
    await _mount(tester, repository: repository, store: store);
    expect(find.byKey(const ValueKey('novel-focus-mask')), findsNothing);
    await _showToolbar(tester);
    await tester.tap(find.byKey(const ValueKey('novel-reader-focus-mode')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('novel-focus-mask')), findsOneWidget);
    await tester.runAsync(() async {
      final prefs = await SharedPreferences.getInstance();
      final saved = NovelReaderSettings.fromJson(
        jsonDecode(prefs.getString(NovelReaderSettings.storageKey)!)
            as Map<String, dynamic>,
      );
      expect(saved.focusModeEnabled, isTrue);
    });
    // 再点一次关闭，遮罩消失。
    await tester.tap(find.byKey(const ValueKey('novel-reader-focus-mode')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('novel-focus-mask')), findsNothing);
    expect(tester.takeException(), isNull);
    await _remove(tester);
  });

  testWidgets('long-press opens the paragraph menu without turning the page', (
    tester,
  ) async {
    String? clipboard;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await _mount(tester, repository: repository, store: store);
    final before = _pagedLocation(tester).progress;
    await tester.longPress(find.text('v1 entry 0 paragraph 0'));
    await _settle(tester);
    expect(find.text('复制'), findsOneWidget);
    expect(find.text('书签'), findsOneWidget);
    await tester.tap(find.text('复制'));
    await _settle(tester);
    expect(clipboard, 'v1 entry 0 paragraph 0');
    // 长按不翻页：菜单关闭后仍在同一页。
    expect(_pagedLocation(tester).progress, closeTo(before, 1e-9));
    expect(tester.takeException(), isNull);
    await _remove(tester);
  });

  for (final position in [0, 4]) {
    testWidgets(
      'paged mode reserves inset for status overlay (position $position)',
      (tester) async {
        await tester.runAsync(() async {
          final status = NovelReaderStatusSettings();
          await status.initFromPrefs(await SharedPreferences.getInstance());
          await status.setStatusOverlay(true);
          await status.setStatusOverlayPosition(position);
        });
        await _mount(tester, repository: repository, store: store);
        final overlayRect = tester.getRect(find.byType(ReaderStatusOverlay));
        final pageView = tester.widget<NovelReaderPageView>(
          find.byType(NovelReaderPageView),
        );
        if (position < 3) {
          expect(
            pageView.contentPadding.top,
            greaterThanOrEqualTo(overlayRect.height),
          );
          final firstParagraph = find.text('v1 entry 0 paragraph 0');
          expect(
            tester.getRect(firstParagraph).top,
            greaterThanOrEqualTo(overlayRect.bottom),
          );
        } else {
          expect(
            pageView.contentPadding.bottom,
            greaterThanOrEqualTo(overlayRect.height),
          );
        }
        expect(tester.takeException(), isNull);
        await _remove(tester);
      },
    );
  }

  testWidgets(
    'followAnchor auto-turns to next page without triggering user turn callback',
    (tester) async {
      final longParagraph = List.filled(180, '翻页自动跟随测试文字').join();
      final document = NovelReaderDocument([
        NovelReaderEntry(
          entryIndex: 0,
          entry: const NovelContentEntry(name: '', contentType: 1),
          paragraphs: [longParagraph, '第二段正文'],
        ),
      ]);
      final key = GlobalKey<NovelReaderPageViewState>();
      var userTurns = 0;
      await tester.pumpWidget(
        wrapWithApp(
          NovelReaderPageView(
            key: key,
            document: document,
            settings: const NovelReaderSettings(
              mode: NovelReaderMode.paged,
              instantPageTurn: true,
            ),
            palette: const NovelReaderPalette(Colors.white, Colors.black),
            target: const NovelReaderAnchor(entryIndex: 0),
            highlight: const NovelReaderAnchor(entryIndex: 0),
            ttsHighlight: const NovelReaderAnchor(entryIndex: 0),
            jumpRevision: 0,
            emptyChapterText: '',
            contentPadding: EdgeInsets.zero,
            toolbarVisible: false,
            onPosition: (_) {},
            onTap: () {},
            onPageTurned: () => userTurns++,
          ),
          wrapInScaffold: false,
        ),
      );
      await tester.pumpAndSettle();
      final initialProgress = key.currentState!.currentLocation!.progress;
      expect(initialProgress, 0);
      Finder highlight<T extends CustomPainter>() =>
          find.byWidgetPredicate((w) => w is CustomPaint && w.painter is T);
      expect(highlight<NovelHighlightPainter>(), findsOneWidget);
      expect(highlight<NovelTtsHighlightPainter>(), findsOneWidget);

      // 同一长段落翻到后半段所在页：应自动翻页且不触发 onPageTurned。
      key.currentState!.followAnchor(
        const NovelReaderAnchor(entryIndex: 0),
        charOffset: longParagraph.length - 10,
      );
      await tester.pumpAndSettle();
      expect(
        key.currentState!.currentLocation!.progress,
        greaterThan(initialProgress),
      );
      expect(userTurns, 0);
      // 书签只标段首，朗读高亮覆盖同段的每个分页切片。
      expect(highlight<NovelHighlightPainter>(), findsNothing);
      expect(highlight<NovelTtsHighlightPainter>(), findsOneWidget);

      // 跟随到第二段：应停在包含第二段的页且仍不触发 onPageTurned。
      key.currentState!.followAnchor(
        const NovelReaderAnchor(entryIndex: 0, paragraphIndex: 1),
      );
      await tester.pumpAndSettle();
      expect(find.text('第二段正文'), findsOneWidget);
      expect(userTurns, 0);
    },
  );
}
