import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kira/api/api_client.dart';
import 'package:kira/api/manga/manga_api.dart';
import 'package:kira/api/novel/novel_api.dart';
import 'package:kira/models/chapter.dart';
import 'package:kira/models/novel.dart';
import 'package:kira/models/novel_reader_rich.dart';
import 'package:kira/models/novel_reader_settings.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/pages/disclaimer_page.dart';
import 'package:kira/pages/novel_reader/novel_reader_contents_sheet.dart';
import 'package:kira/pages/novel_reader/novel_reader_epub_contents.dart';
import 'package:kira/pages/novel_reader/novel_reader_illustrations.dart';
import 'package:kira/pages/novel_reader/novel_reader_settings_sheet.dart';
import 'package:kira/pages/novel_reader/novel_reader_viewport.dart';
import 'package:kira/pages/novel_reader/novel_tts_settings_sheet.dart';
import 'package:kira/pages/novel_reader_page.dart';
import 'package:kira/pages/reader/reader_image_viewer.dart';
import 'package:kira/pages/reader_page.dart';
import 'package:kira/providers/epub_providers.dart';
import 'package:kira/providers/novel_providers.dart';
import 'package:kira/repositories/epub_library.dart';
import 'package:kira/repositories/novel_repository.dart';
import 'package:kira/routing/app_router.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/theme/novel_reader_theme.dart';
import 'package:kira/theme/reader_chrome.dart';
import 'package:kira/utils/bookmark_store.dart';
import 'package:kira/utils/reading_history.dart';
import 'package:kira/widgets/app_sheet.dart';
import 'package:kira/widgets/ink_heading.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

class _Api extends Fake implements ApiClient {
  @override
  final manga = _Manga();
  @override
  final novel = _Novel();
}

class _Novel extends Fake implements NovelApi {
  @override
  bool get hasCopyToken => false;
}

class _Manga extends Fake implements MangaApi {
  @override
  Future<ChapterDetail> getChapterDetail(
    String pathWord,
    String chapterUuid, {
    bool forceRefresh = false,
  }) async => ChapterDetail(
    uuid: chapterUuid,
    name: '第一话',
    index: 0,
    contents: [File('assets/ic_launcher.png').absolute.path],
    isDownloaded: true,
  );
}

const _chapter = NovelContentEntry(name: '第一章', contentType: 1);
const _volume = NovelVolume(
  id: 'book',
  name: '第一卷',
  contents: [
    _chapter,
    NovelContentEntry(name: '插图', contentType: 2, content: 'image'),
  ],
);
NovelVolumeContent _content(String path) => NovelVolumeContent(
  detail: NovelVolumeDetail(
    book: NovelBook(pathWord: path, name: '小说'),
    volume: _volume,
    toc: EpubLibrary.isBookId(path)
        ? const [
            NovelReaderTocItem(
              title: 'EPUB 目录',
              target: NovelReaderTarget(entryIndex: 0),
            ),
          ]
        : null,
  ),
  entries: const [
    NovelReaderEntry(entryIndex: 0, entry: _chapter, paragraphs: ['测试正文']),
  ],
);

class _Repository extends Fake implements NovelRepository {
  @override
  Future<List<NovelVolume>> loadVolumes(
    String pathWord, {
    bool refresh = false,
  }) async => [_volume];

  @override
  Future<NovelVolumeContent> loadVolumeContent(
    String pathWord,
    String volumeId, {
    bool refresh = false,
  }) async => _content(pathWord);
}

class _Epub extends Fake implements EpubNovelReaderSource {
  // 保持插图在加载中，验证开关设置不依赖图片解码或网络。
  @override
  Future<List<int>> loadImageBytes(
    String pathWord,
    String volumeId,
    String url,
  ) => Completer<List<int>>().future;

  @override
  bool get localOnly => true;

  @override
  Future<List<NovelVolume>> loadVolumes(String pathWord) async => [_volume];

  @override
  Future<NovelVolumeContent> loadContent(
    String pathWord,
    String volumeId, {
    bool refresh = false,
    bool cachedOnly = false,
  }) async => _content(pathWord);

  @override
  Future<EpubOriginalLayout?> loadOriginalLayout(
    String id, {
    required bool allowLegacy,
  }) async => null;
}

final _base = ThemeData(
  colorScheme: ColorScheme.fromSeed(
    seedColor: Colors.teal,
    brightness: Brightness.dark,
  ),
  fontFamily: 'KiraTest',
);

Future<GoRouter> _pumpRouter(WidgetTester tester, {ThemeData? theme}) async {
  // 选用无需联网的普通页面作为入口，保留生产路由与页面的上下文层级。
  final dispatcher = tester.binding.platformDispatcher;
  dispatcher.defaultRouteNameTestValue = '/disclaimer';
  final router = createAppRouter();
  final appTheme = theme ?? InkTheme.apply(_base);
  dispatcher.clearDefaultRouteNameTestValue();
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        novelRepositoryProvider.overrideWithValue(_Repository()),
        epubReaderSourceProvider.overrideWithValue(_Epub()),
      ],
      child: wrapWithApp(
        Router.withConfig(config: router),
        theme: appTheme,
        wrapInScaffold: false,
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(
    InkTheme.maybeOf(tester.element(find.byType(DisclaimerPage))),
    appTheme.extension<InkTheme>(),
  );
  return router;
}

void _expectInkPanel(WidgetTester tester, Finder content) {
  final context = tester.element(content);
  final ink = InkTheme.maybeOf(context)!;
  expect(ink.original.colorScheme, _base.colorScheme);
  expect(Theme.of(context).colorScheme.surface, ink.paper);
  expect(DefaultSelectionStyle.of(context).cursorColor, ink.ink);
  expect(
    find.descendant(
      of: find.byType(AppSheetHeader).last,
      matching: find.byType(InkHeading),
    ),
    findsOneWidget,
  );
}

void _expectTablerIcons(WidgetTester tester, Finder scope) {
  final icons = tester
      .widgetList<Icon>(find.descendant(of: scope, matching: find.byType(Icon)))
      .map((icon) => icon.icon)
      .whereType<IconData>();
  expect(icons, isNotEmpty);
  expect(icons.map((icon) => icon.fontFamily), everyElement('KiraTabler'));
}

void _expectOriginal(WidgetTester tester, Finder finder) {
  final context = tester.element(finder);
  expect(InkTheme.maybeOf(context), isNull);
  expect(Theme.of(context).colorScheme, _base.colorScheme);
  expect(Theme.of(context).textTheme.bodyMedium!.fontFamily, 'KiraTest');
  expect(
    DefaultSelectionStyle.of(context).cursorColor,
    _base.colorScheme.primary,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory directory;
  late ApiClient original;

  setUp(() async {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({});
    BookmarkStore().debugReset();
    original = ApiClient();
    ApiClient.setTestInstance(_Api());
    UserManager().reader.resetPrefsCache();
    await UserManager().init();
    directory = await Directory.systemTemp.createTemp('kira-ink-reader-');
    messenger.setMockMethodCallHandler(
      pathProvider,
      (_) async => directory.path,
    );
  });

  tearDown(() async {
    await ReadingHistory.flush();
    BookmarkStore().debugReset();
    ApiClient.setTestInstance(original);
    messenger.setMockMethodCallHandler(pathProvider, null);
    await directory.delete(recursive: true);
    teardownSecureCredentialStoreForTest();
  });

  testWidgets('漫画正文和工具栏保持原色，阅读设置和返回后的浏览页使用墨线', (tester) async {
    final router = await _pumpRouter(tester);
    unawaited(
      router.pushNamed<void>(
        AppRoutes.reader,
        pathParameters: {'pathWord': 'comic', 'chapterUuid': 'first'},
        extra: const ReaderExtra(chapterName: '第一话', group: 'default'),
      ),
    );
    // 下载目录初始化和本地图片解码需要真实 I/O，单独推进测试时钟会一直停在加载动画。
    final settings = find.byTooltip('阅读设置');
    for (var frame = 0; frame < 20; frame++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      if (settings.evaluate().isNotEmpty) break;
    }
    expect(settings, findsOneWidget);
    await tester.pumpAndSettle();
    _expectOriginal(tester, find.byType(ReaderPage));
    _expectTablerIcons(tester, find.byType(ReaderPage));
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
      ReaderChrome.surface,
    );
    _expectOriginal(tester, settings);
    await tester.tapAt(tester.getCenter(find.byType(Scaffold)));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(settings);
    await tester.pumpAndSettle();
    _expectInkPanel(tester, find.byType(AppSheet));
    _expectInkPanel(tester, find.byKey(const ValueKey('reader-mode-card')));
    _expectOriginal(tester, settings);
    router.pop();
    await tester.pumpAndSettle();
    router.pop();
    await tester.pumpAndSettle();
    expect(
      InkTheme.maybeOf(tester.element(find.byType(DisclaimerPage))),
      isNotNull,
    );
  });

  for (final epub in [false, true]) {
    testWidgets('${epub ? "EPUB" : "小说"}正文保留配色，目录、阅读设置和二级面板使用墨线', (
      tester,
    ) async {
      final router = await _pumpRouter(tester);
      final path = epub ? 'epub-${'a' * 64}' : 'novel';
      unawaited(
        router.pushNamed<void>(
          AppRoutes.novelReader,
          pathParameters: {'pathWord': path, 'volumeId': _volume.id},
        ),
      );
      await tester.pumpAndSettle();
      final page = find.byType(NovelReaderPage);
      _expectOriginal(tester, page);
      _expectTablerIcons(tester, page);
      final reader = tester.widget<NovelReaderPage>(page);
      expect(reader.resume, epub);
      expect(reader.noDetailBelow, epub);
      expect(reader.source is EpubNovelReaderSource, epub);
      final viewport = find.byType(NovelReaderViewport);
      final body = tester.element(viewport);
      final palette = NovelReaderPalette.resolve(
        const NovelReaderSettings(),
        MediaQuery.platformBrightnessOf(body),
      );
      expect(InkTheme.maybeOf(body), isNull);
      expect(Theme.of(body).colorScheme, palette.applyTo(_base).colorScheme);
      await tester.tap(viewport);
      await tester.pumpAndSettle();
      final contents = find.byKey(const ValueKey('novel-reader-contents'));
      expect(InkTheme.maybeOf(tester.element(contents)), isNull);
      await tester.tap(contents);
      await tester.pumpAndSettle();
      _expectInkPanel(
        tester,
        find.byType(epub ? NovelReaderEpubContents : NovelReaderContentsSheet),
      );
      router.pop();
      await tester.pumpAndSettle();
      if (epub) {
        // 插图加载指示器会持续播放，只推进弹层的进出动画。
        Future<void> pumpTransition() async {
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          await tester.pump();
        }

        await tester.tap(
          find.byKey(const ValueKey('novel-reader-illustrations')),
        );
        await pumpTransition();
        _expectOriginal(tester, find.byType(NovelReaderIllustrations));
        await tester.tap(
          find.byKey(const ValueKey('novel-illustrations-settings')),
        );
        await pumpTransition();
        _expectInkPanel(
          tester,
          find.byKey(const ValueKey('novel-illustrations-mode')),
        );
        await tester.tap(find.byKey(const ValueKey('app-sheet-close')));
        await pumpTransition();
        await tester.tap(
          find.byKey(const ValueKey('novel-illustrations-back')),
        );
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byKey(const ValueKey('novel-reader-settings')));
      await tester.pumpAndSettle();
      _expectInkPanel(tester, find.byType(NovelReaderSettingsSheet));
      _expectTablerIcons(tester, find.byType(NovelReaderSettingsSheet));
      await tester.tap(
        find.byKey(const ValueKey('novel-theme-settings-entry')),
      );
      await tester.pumpAndSettle();
      _expectInkPanel(
        tester,
        find.byKey(const ValueKey('novel-theme-settings-sheet')),
      );
      await tester.tap(find.byKey(const ValueKey('novel-theme-settings-back')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('novel-tts-settings-entry')));
      await tester.pumpAndSettle();
      _expectInkPanel(tester, find.byType(NovelTtsSettingsSheet));
      expect(InkTheme.maybeOf(body), isNull);
      expect(Theme.of(body).colorScheme, palette.applyTo(_base).colorScheme);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('独立看图路由保留原主题，查看器设置使用墨线', (tester) async {
    await _pumpRouter(tester);
    final context = tester.element(find.byType(DisclaimerPage));
    unawaited(
      Navigator.of(context).push(
        ReaderImageViewer(
          imageBytes: File('assets/ic_launcher.png').readAsBytesSync(),
          pageNumber: 1,
          pageCount: 1,
        ).asRoute(),
      ),
    );
    await tester.pumpAndSettle();
    _expectOriginal(tester, find.byType(ReaderImageViewer));
    await tester.tap(find.byIcon(AppGlyph.gear));
    await tester.pumpAndSettle();
    _expectInkPanel(tester, find.byType(AppSheet));
    _expectOriginal(tester, find.byType(ReaderImageViewer));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('浅色墨线下段落书签菜单使用墨色，工具栏仍保留原有高亮', (tester) async {
    final theme = InkTheme.apply(ThemeData.light());
    final router = await _pumpRouter(tester, theme: theme);
    unawaited(
      router.pushNamed<void>(
        AppRoutes.novelReader,
        pathParameters: {'pathWord': 'novel', 'volumeId': _volume.id},
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(NovelReaderViewport));
    await tester.pumpAndSettle();
    final button = find.byKey(const ValueKey('novel-reader-bookmark'));
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(tester.widget<IconButton>(button).color, Colors.amberAccent);
    await tester.tap(find.byType(NovelReaderViewport));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('测试正文'), warnIfMissed: false);
    await tester.pumpAndSettle();
    final menu = find.text('书签');
    final ink = InkTheme.maybeOf(tester.element(menu))!;
    expect(ink.paper, Colors.white);
    expect(
      tester.widget<Icon>(find.byIcon(AppGlyph.bookmarkFilled).last).color,
      ink.ink,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('默认主题从阅读器打开设置不添加墨线标题或改动配色', (tester) async {
    final router = await _pumpRouter(tester, theme: _base);
    unawaited(
      router.pushNamed<void>(
        AppRoutes.novelReader,
        pathParameters: {'pathWord': 'novel', 'volumeId': _volume.id},
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(NovelReaderViewport));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('novel-reader-settings')));
    await tester.pumpAndSettle();
    _expectOriginal(tester, find.byType(NovelReaderSettingsSheet));
    _expectTablerIcons(tester, find.byType(NovelReaderSettingsSheet));
    expect(find.byType(InkHeading), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
