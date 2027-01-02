import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kira/api/api_client.dart';
import 'package:kira/api/network/network_api.dart';
import 'package:kira/api/novel/novel_api.dart';
import 'package:kira/api/user/user_api.dart';
import 'package:kira/main.dart';
import 'package:kira/models/chapter.dart';
import 'package:kira/models/comic.dart' hide Theme;
import 'package:kira/models/novel.dart';
import 'package:kira/models/theme_settings.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/pages/appearance_page.dart';
import 'package:kira/pages/comic_detail_page.dart';
import 'package:kira/pages/general_page.dart';
import 'package:kira/pages/novel_detail_page.dart';
import 'package:kira/pages/novel_reader/novel_reader_viewport.dart';
import 'package:kira/pages/novel_reader_page.dart';
import 'package:kira/pages/reader_page.dart';
import 'package:kira/pages/search_page.dart';
import 'package:kira/pages/settings_search_page.dart';
import 'package:kira/providers/novel_providers.dart';
import 'package:kira/repositories/novel_repository.dart';
import 'package:kira/routing/app_router.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/utils/bookmark_store.dart';
import 'package:kira/utils/font_manager.dart';
import 'package:kira/utils/reading_history.dart';
import 'package:kira/widgets/ink_heading.dart';
import 'package:kira/widgets/select_tile.dart';
import 'package:material_color_utilities/palettes/tonal_palette.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pages/search_page_test_support.dart';
import 'test_helpers.dart';

class _Manga extends ControlledMangaApi {
  @override
  Future<Comic> getComicDetail(String pathWord) async => Comic(
    pathWord: pathWord,
    name: '测试作品',
    cover: '',
    groups: {'default': ComicGroup(pathWord: 'default', name: '正篇', count: 1)},
  );

  @override
  Future<Map<String, dynamic>> getComicQuery(String pathWord) async => {};

  @override
  Future<({List<Chapter> list, int total})> getChapterList(
    String pathWord, {
    String group = 'default',
    int limit = 100,
    int offset = 0,
  }) async => (list: [Chapter(uuid: 'one', index: 0, name: '第一话')], total: 1);

  @override
  Future<ChapterDetail> getChapterDetail(
    String pathWord,
    String chapterUuid, {
    bool forceRefresh = false,
  }) async => ChapterDetail(
    uuid: chapterUuid,
    index: 0,
    name: '第一话',
    contents: [File('assets/ic_launcher.png').absolute.path],
    isDownloaded: true,
  );
}

class _Novel extends Fake implements NovelApi {
  @override
  bool get hasCopyToken => false;
  @override
  String get cacheScope => 'guest';
  @override
  Future<NovelQuery> getQuery(String pathWord) async => const NovelQuery();
}

class _Books extends Fake implements NovelRepository {
  static const book = NovelBook(pathWord: 'book', name: '小说');
  static const chapter = NovelContentEntry(name: '第一章', contentType: 1);
  static const volume = NovelVolume(id: 'v1', name: '第一卷', contents: [chapter]);

  @override
  Future<NovelDetail?> loadDetailFromCache(String pathWord) async => null;
  @override
  Future<List<NovelVolume>?> loadVolumesFromCache(String pathWord) async =>
      null;
  @override
  Future<NovelDetail> loadDetail(
    String pathWord, {
    bool refresh = false,
  }) async => const NovelDetail(book: book);
  @override
  Future<List<NovelVolume>> loadVolumes(
    String pathWord, {
    bool refresh = false,
  }) async => [volume];
  @override
  Future<NovelVolumeDetail> loadVolumeDetail(
    String pathWord,
    String id, {
    bool refresh = false,
  }) async => const NovelVolumeDetail(book: book, volume: volume);
  @override
  Future<NovelVolumeContent> loadVolumeContent(
    String pathWord,
    String id, {
    bool refresh = false,
  }) async => NovelVolumeContent(
    detail: await loadVolumeDetail(pathWord, id),
    entries: const [
      NovelReaderEntry(entryIndex: 0, entry: chapter, paragraphs: ['测试正文']),
    ],
  );
}

class _OfflineClient extends SearchTestApiClient {
  _OfflineClient(this.base) : super(_Manga());
  final ApiClient base;
  final _novel = _Novel();
  @override
  NetworkApi get network => base.network;
  @override
  NovelApi get novel => _novel;
  @override
  UserApi get user => base.user;
}

MaterialApp _app(WidgetTester tester) =>
    tester.widget<MaterialApp>(find.byType(MaterialApp));

Future<void> _mountApp(WidgetTester tester) async {
  // 从离线页面进入真实应用，保留生产路由、主题通知和系统明暗模式监听。
  final dispatcher = tester.binding.platformDispatcher;
  dispatcher.defaultRouteNameTestValue = '/general';
  addTearDown(dispatcher.clearDefaultRouteNameTestValue);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [novelRepositoryProvider.overrideWithValue(_Books())],
      child: const KiraApp(),
    ),
  );
  await tester.pumpAndSettle();
  dispatcher.clearDefaultRouteNameTestValue();
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late ThemeSettings settings;
  const dynamicColor = MethodChannel('io.material.plugins/dynamic_color');

  setUp(() {
    setupSecureCredentialStoreForTest();
    setupConnectivityForTest();
    settings = ThemeSettings();
    SharedPreferences.setMockInitialValues({});
    settings.resetPrefsCache();
  });

  tearDown(() {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(dynamicColor, null);
    teardownSecureCredentialStoreForTest();
  });

  group('跨页面风格切换', () {
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    late Directory temp;
    late ApiClient original;
    late _OfflineClient api;

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'disclaimer_accepted': true,
        'startup_notice_state_v1': 'hidden',
        'auto_check_update': false,
        'remote_notice_enabled': false,
      });
      original = ApiClient();
      temp = await Directory.systemTemp.createTemp('kira-ink-');
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        paths,
        (_) async => temp.path,
      );
      installSearchImageCache();
      BookmarkStore().debugReset();
      await UserManager().init();
      await FontManager().listDownloadedFonts();
      api = _OfflineClient(original);
      ApiClient.setTestInstance(api);
    });
    tearDown(() async {
      ApiClient.setTestInstance(original);
      await ReadingHistory.flush();
      BookmarkStore().debugReset();
      binding.defaultBinaryMessenger.setMockMethodCallHandler(paths, null);
      await temp.delete(recursive: true);
    });

    testWidgets('外观 → 搜索 → 漫画和小说详情及阅读 → 返回并恢复默认', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 900);
      addTearDown(tester.view.reset);
      await settings.setReduceMotion(true);
      await _mountApp(tester);
      final router = GoRouter.of(tester.element(find.byType(GeneralPage)));
      final originalScheme = _app(tester).theme!.colorScheme;
      Future<void> selectStyle(String label) async {
        if (settings.interfaceStyle == InterfaceStyle.standard) {
          await tester.tap(find.byType(SelectTile<InterfaceStyle>));
          await tester.pumpAndSettle();
        } else {
          expect(find.byType(SelectTile<InterfaceStyle>), findsNothing);
          expect(find.byType(SegmentedButton<ThemeMode>), findsOneWidget);
        }
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
      }

      void expectInk(Type page) {
        expect(InkTheme.maybeOf(tester.element(find.byType(page))), isNotNull);
      }

      unawaited(router.pushNamed<void>(AppRoutes.appearance));
      await tester.pumpAndSettle();
      await selectStyle('漫绘');
      expectInk(AppearancePage);
      unawaited(router.pushNamed<void>(AppRoutes.search));
      await pumpSearchFrames(tester);
      await tester.pumpAndSettle();
      expectInk(SearchPage);
      await tester.tap(find.text('测试热搜'));
      await tester.pump();
      api.manga.searches.single.succeed(['测试作品']);
      await pumpSearchFrames(tester);
      await tester.tap(find.text('测试作品'));
      await pumpSearchFrames(tester);
      await tester.pumpAndSettle();
      expectInk(ComicDetailPage);
      final chapter = find.text('第一话').last;
      await tester.ensureVisible(chapter);
      await tester.pumpAndSettle();
      await tester.tap(chapter);
      await pumpSearchFrames(tester);
      await tester.pumpAndSettle();
      final reader = tester.element(find.byType(ReaderPage));
      expect(InkTheme.maybeOf(reader), isNull);
      expect(Theme.of(reader).colorScheme, originalScheme);
      for (final page in [ComicDetailPage, SearchPage]) {
        router.pop();
        await pumpSearchFrames(tester);
        await tester.pumpAndSettle();
        expectInk(page);
      }
      unawaited(
        router.pushNamed<void>(
          AppRoutes.novelDetail,
          pathParameters: {'pathWord': _Books.book.pathWord},
        ),
      );
      await tester.pumpAndSettle();
      expectInk(NovelDetailPage);
      for (final key in ['novel-volume-v1', 'novel-chapter-v1-0-0']) {
        final target = find.byKey(ValueKey(key));
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }
      final novel = tester.element(find.byType(NovelReaderPage));
      expect(InkTheme.maybeOf(novel), isNull);
      expect(Theme.of(novel).colorScheme, originalScheme);
      expect(
        InkTheme.maybeOf(tester.element(find.byType(NovelReaderViewport))),
        isNull,
      );
      for (final page in [NovelDetailPage, SearchPage, AppearancePage]) {
        router.pop();
        await tester.pumpAndSettle();
        expectInk(page);
      }
      await selectStyle('默认');
      expect(_app(tester).theme!.colorScheme, originalScheme);
      expect(
        InkTheme.maybeOf(tester.element(find.byType(AppearancePage))),
        isNull,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  testWidgets('切换风格保留导航栈、明暗主题、字体、封面亮度和减动效', (tester) async {
    await UserManager().init();
    await settings.setThemeColor('bright_blue');
    await settings.setThemeVariant(DynamicSchemeVariant.rainbow);
    await settings.setCardShadowElevation(3);
    await settings.setAppFontFamily('TestFamily');
    await settings.setDefaultFontSize(16);
    await settings.setDarkModeCoverBrightness(.65);
    await settings.setAmoledDark(true);
    await settings.setReduceMotion(true);
    await _mountApp(tester);
    final app = _app(tester);
    final router = GoRouter.of(tester.element(find.byType(GeneralPage)));
    final light = app.theme!;
    final dark = app.darkTheme!;
    expect(dark.colorScheme.surface, Colors.black);
    expect(light.extension<InkTheme>(), isNull);
    unawaited(router.pushNamed<void>(AppRoutes.settingsSearch));
    await tester.pumpAndSettle();

    final searchPage = find.byType(SettingsSearchPage);
    final searchState = tester.state(searchPage);
    await settings.setInterfaceStyle(InterfaceStyle.ink);
    await tester.pumpAndSettle();
    expect(tester.state(searchPage), same(searchState));
    expect(_app(tester).routerConfig, same(router));
    expect(_app(tester).themeMode, ThemeMode.system);
    for (final base in [light, dark]) {
      final current = base.brightness == Brightness.light
          ? _app(tester).theme!
          : _app(tester).darkTheme!;
      final original = current.extension<InkTheme>()!.original;
      expect(original.extension<InkTheme>(), isNull);
      expect(original.colorScheme, base.colorScheme);
      expect(original.cardTheme.elevation, 3);
      expect(current.textTheme.bodyMedium!.fontFamily, 'TestFamily');
    }
    final dispatcher = tester.binding.platformDispatcher;
    addTearDown(dispatcher.clearPlatformBrightnessTestValue);
    for (final brightness in [Brightness.dark, Brightness.light]) {
      dispatcher.platformBrightnessTestValue = brightness;
      await tester.pumpAndSettle();
      final context = tester.element(searchPage);
      final ink = InkTheme.maybeOf(context)!;
      expect(Theme.of(context).brightness, brightness);
      expect(
        ink.paper,
        brightness == Brightness.dark ? const Color(0xFF171717) : Colors.white,
      );
      expect(MediaQuery.textScalerOf(context).scale(14), 16);
      expect(MediaQuery.disableAnimationsOf(context), isTrue);
      expect(settings.darkModeCoverBrightness, .65);
    }
    router.pop();
    await tester.pumpAndSettle();
    final general = find.byType(GeneralPage);
    expect(InkTheme.maybeOf(tester.element(general)), isNotNull);
    await settings.setInterfaceStyle(InterfaceStyle.standard);
    await tester.pumpAndSettle();
    expect(InkTheme.maybeOf(tester.element(general)), isNull);
    expect(_app(tester).theme!.colorScheme, light.colorScheme);
    expect(_app(tester).darkTheme!.colorScheme, dark.colorScheme);
    expect(_app(tester).darkTheme!.cardTheme.elevation, 3);
    expect(settings.themeVariant, DynamicSchemeVariant.rainbow);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    '已保存墨线可与动态取色共存，回切后恢复系统调色板',
    (tester) async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('interface_style', 'ink');
      await prefs.setBool('use_dynamic_color', true);
      await prefs.setString('theme_variant', 'monochrome');
      await UserManager().init();
      const accent = Color(0xFF1268B2);
      binding.defaultBinaryMessenger.setMockMethodCallHandler(dynamicColor, (
        call,
      ) async {
        expect(call.method, 'getCorePalette');
        return List<int>.filled(TonalPalette.commonSize * 5, accent.toARGB32());
      });
      await _mountApp(tester);
      final inkTheme = _app(tester).theme!;
      expect(inkTheme.colorScheme.primary, isNot(accent));
      expect(
        inkTheme.extension<InkTheme>()!.original.colorScheme.primary,
        accent,
      );
      await settings.setInterfaceStyle(InterfaceStyle.standard);
      await tester.pumpAndSettle();
      expect(_app(tester).theme!.colorScheme.primary, accent);
      expect(settings.useDynamicColor, isTrue);
      expect(settings.themeVariant, DynamicSchemeVariant.monochrome);
      await settings.setUseDynamicColor(false);
      await tester.pumpAndSettle();
      final normal = _app(tester).theme!;
      expect(normal.extension<InkTheme>(), isNull);
      expect(normal.colorScheme.primary, isNot(accent));
      await tester.pumpWidget(const SizedBox.shrink());

      await tester.pumpWidget(
        wrapWithApp(
          const InkHeading(title: '分区', slot: 'integration.heading', seed: 14),
          theme: inkTheme,
        ),
      );
      expect(find.byType(InkStamp), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
