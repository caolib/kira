import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kira/api/api_client.dart';
import 'package:kira/api/manga/manga_api.dart';
import 'package:kira/api/user/user_api.dart';
import 'package:kira/models/chapter.dart';
import 'package:kira/models/comic.dart' hide Theme;
import 'package:kira/models/reader_settings.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/pages/comic_detail_page.dart';
import 'package:kira/repositories/comic_detail_repository.dart';
import 'package:kira/routing/app_router.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/utils/app_storage.dart';
import 'package:kira/utils/bookmark_store.dart';
import 'package:kira/utils/download_manager.dart';
import 'package:kira/utils/reading_history.dart';
import 'package:kira/widgets/app_loading_indicator.dart';
import 'package:kira/widgets/app_sheet.dart';
import 'package:kira/widgets/book_brief.dart';
import 'package:kira/widgets/comic_group_selector.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../test_helpers.dart';
import '../search_page_test_support.dart' show installSearchImageCache;
import 'metadata_test_support.dart';

const _pathWord = 'test-comic';
const _downloadedPathWord = 'downloaded-test-comic';
const _timeline = '更新时间线';
const _enable = '开启自动定位上次阅读章节';
const _backToTop = '回到顶部';

class _Paths extends PathProviderPlatform {
  _Paths(this.path);

  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

class _Manga extends Fake implements MangaApi {
  _Manga({this.total = 200, this.hasGroup = true, this.brief});

  int total;
  final bool hasGroup;
  final String? brief;
  final offsets = <int>[];
  Completer<void>? delayNextPage;

  @override
  Future<Comic> getComicDetail(String pathWord) async => Comic(
    pathWord: pathWord,
    name: '测试漫画',
    cover: '',
    brief: brief,
    groups: hasGroup
        ? {'default': ComicGroup(pathWord: 'default', count: total, name: '默认')}
        : null,
  );

  @override
  Future<Map<String, dynamic>> getComicQuery(String pathWord) async => {};

  @override
  Future<({List<Chapter> list, int total})> getChapterList(
    String pathWord, {
    String group = 'default',
    int limit = 100,
    int offset = 0,
  }) async {
    offsets.add(offset);
    final delay = delayNextPage;
    delayNextPage = null;
    if (delay != null) await delay.future;
    return (
      list: [
        for (var i = offset; i < total && i < offset + limit; i++) chapter(i),
      ],
      total: total,
    );
  }

  Chapter chapter(int i) => Chapter(
    uuid: 'chapter-$i',
    index: i,
    name: '章节 $i',
    next: i + 1 < total ? 'chapter-${i + 1}' : null,
  );
}

class _TaggedManga extends _Manga {
  _TaggedManga({this.nextName = '第二话'}) : super(total: 2);

  final String nextName;

  @override
  Future<Comic> getComicDetail(String pathWord) async =>
      taggedComic(pathWord, region: '123');

  @override
  Chapter chapter(int i) => i == 1
      ? Chapter(uuid: 'chapter-1', index: 1, name: nextName)
      : super.chapter(i);
}

class _TimelineManga extends _Manga {
  _TimelineManga({this.latestId, this.latest, this.status}) : super(total: 203);

  final String? latestId;
  final Map<String, dynamic>? latest;
  final String? status;
  int details = 0;
  int queries = 0;

  @override
  Future<Comic> getComicDetail(String pathWord) async {
    details++;
    return (await super.getComicDetail(pathWord)).copyWith(
      status: status == null ? null : {'display': status},
      lastChapterId: latestId,
      lastChapter: latest,
      lastChapterName: '章节 202',
    );
  }

  @override
  Future<Map<String, dynamic>> getComicQuery(String pathWord) async {
    queries++;
    return {};
  }

  @override
  Chapter chapter(int i) => Chapter(
    uuid: 'chapter-$i',
    index: i,
    name: '章节 $i',
    datetimeCreated: '2022-0${i ~/ 100 + 1}-${i % 100 == 0 ? '01' : '08'}',
  );
}

class _GroupedManga extends _Manga {
  final requests = <(String, int)>[];
  final pending = <String, Completer<Chapter>>{};

  @override
  Future<Comic> getComicDetail(String pathWord) async => Comic(
    pathWord: pathWord,
    name: '分组测试',
    cover: '',
    groups: {
      'default': ComicGroup(pathWord: 'default', count: 1, name: '正篇'),
      'extra': ComicGroup(pathWord: 'extra', count: 1, name: '番外'),
      'short': ComicGroup(pathWord: 'short', count: 101, name: '短篇'),
    },
  );

  @override
  Future<({List<Chapter> list, int total})> getChapterList(
    String pathWord, {
    String group = 'default',
    int limit = 100,
    int offset = 0,
  }) async {
    requests.add((group, offset));
    final chapter = group == 'default'
        ? Chapter(uuid: 'main', index: 0, name: '正篇第一话')
        : await (pending[group] = Completer<Chapter>()).future;
    return (list: [chapter], total: group == 'short' ? 101 : 1);
  }
}

class _CollectManga extends _Manga {
  _CollectManga() : super(total: 1);

  final queries = <Completer<Map<String, dynamic>>>[];
  final toggles = <Completer<void>>[];

  @override
  Future<Comic> getComicDetail(String pathWord) async =>
      (await super.getComicDetail(pathWord)).copyWith(uuid: 'comic-id');

  @override
  Future<Map<String, dynamic>> getComicQuery(String pathWord) {
    final query = Completer<Map<String, dynamic>>();
    queries.add(query);
    return query.future;
  }

  @override
  Future<void> toggleCollect(String comicId, {required bool collect}) {
    final toggle = Completer<void>();
    toggles.add(toggle);
    return toggle.future;
  }
}

class _PrefetchManga extends _GroupedManga {
  final nextPages = <Completer<String>>[];

  @override
  Future<({List<Chapter> list, int total})> getChapterList(
    String pathWord, {
    String group = 'default',
    int limit = 100,
    int offset = 0,
  }) async {
    if (group != 'short' || offset != 100) {
      return super.getChapterList(
        pathWord,
        group: group,
        limit: limit,
        offset: offset,
      );
    }
    final name = Completer<String>();
    nextPages.add(name);
    return (
      list: [Chapter(uuid: 'next', index: 100, name: await name.future)],
      total: 101,
    );
  }
}

class _User extends Fake implements UserApi {
  @override
  void clearAuthState() {}
}

class _Client extends Fake implements ApiClient {
  _Client(this.manga);

  @override
  final MangaApi manga;

  @override
  final UserApi user = _User();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ApiClient originalApi;
  final settings = ReaderSettings();

  setUpAll(() async {
    final originalPaths = PathProviderPlatform.instance;
    final directory = await Directory.systemTemp.createTemp('chapter-locate-');
    addTearDown(() async {
      PathProviderPlatform.instance = originalPaths;
      await directory.delete(recursive: true);
    });
    PathProviderPlatform.instance = _Paths(directory.path);
    SharedPreferences.setMockInitialValues({});
    final downloads = await DownloadManager.resolveRootDirectory(
      customPath: null,
      defaultParentPath: directory.path,
    );
    await downloads.create(recursive: true);
    await File('${downloads.path}/manifest.json').writeAsString(
      jsonEncode({
        'comics': {
          _downloadedPathWord: {
            'chapter-0': DownloadedChapterSummary(
              chapterUuid: 'chapter-0',
              chapterName: '章节 0',
              pageCount: 1,
              savedAt: DateTime.utc(2026),
            ).toJson(),
          },
        },
      }),
    );
    await DownloadManager().init();
    installSearchImageCache();
  });

  setUp(() async {
    setupSecureCredentialStoreForTest();
    originalApi = ApiClient();
    SharedPreferences.setMockInitialValues({});
    await settings.initFromPrefs(await SharedPreferences.getInstance());
  });

  tearDown(() {
    ApiClient.setTestInstance(originalApi);
    settings.resetPrefsCache();
    teardownSecureCredentialStoreForTest();
  });

  Future<void> readChapter(int index, {int listPage = 0}) =>
      ReadingHistory.save(
        pathWord: _pathWord,
        chapterUuid: 'chapter-$index',
        chapterName: '章节 $index',
        chapterListPage: listPage,
      );

  Finder card(int index) => find.widgetWithText(ChapterCard, '章节 $index');

  void expectHighlight(WidgetTester tester, int index) {
    final item = card(index);
    expect(item.hitTestable(), findsOneWidget);
    final chapter = tester.widget<ChapterCard>(item);
    expect(chapter.isLastRead, isTrue);
    expect(chapter.isLocateHighlighted, isTrue);
  }

  void screen(WidgetTester tester, Size size) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Future<void> openDetail(
    WidgetTester tester,
    _Manga manga, {
    bool reduceMotion = false,
    bool settle = true,
    double textScale = 1,
    Brightness brightness = Brightness.light,
    Widget child = const ComicDetailPage(pathWord: _pathWord),
  }) async {
    ApiClient.setTestInstance(_Client(manga));
    await tester.pumpWidget(
      wrapWithApp(
        child,
        wrapInScaffold: false,
        theme: ThemeData(brightness: brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: reduceMotion,
            textScaler: TextScaler.linear(textScale),
          ),
          child: child!,
        ),
      ),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
  }

  final calendar = find.widgetWithIcon(FilledButton, AppGlyph.calendar);

  Future<void> openTimeline(WidgetTester tester) async {
    await tester.tap(
      find.byTooltip(_timeline),
      kind: tester.view.physicalSize.aspectRatio > 1
          ? PointerDeviceKind.mouse
          : PointerDeviceKind.touch,
    );
    await tester.pumpAndSettle();
  }

  Future<void> closeTimeline(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('app-sheet-close')));
    await tester.pumpAndSettle();
  }

  for (final size in [const Size(375, 667), const Size(840, 420)]) {
    for (final brightness in Brightness.values) {
      for (final total in [100, 200]) {
        testWidgets('章节按钮保持 10 间距与未高亮描边（$size，$brightness，$total 章）', (
          tester,
        ) async {
          screen(tester, size);
          await openDetail(
            tester,
            _Manga(total: total),
            brightness: brightness,
          );

          final sortButton = find.widgetWithIcon(
            FilledButton,
            AppGlyph.ascending,
          );
          final locateButton = find.widgetWithIcon(
            FilledButton,
            AppGlyph.locateOff,
          );
          final cs = Theme.of(tester.element(sortButton)).colorScheme;

          Finder surface(Finder button) =>
              find.descendant(of: button, matching: find.byType(Material));

          Rect visibleRect(Finder button) => tester.getRect(surface(button));

          void expectButton(Finder button, {bool active = false}) {
            expect(tester.getSize(button), const Size(48, 48));
            expect(visibleRect(button).size, const Size(38, 38));
            final material = tester.widget<Material>(surface(button));
            final shape = material.shape! as RoundedRectangleBorder;
            expect(
              shape.side,
              active
                  ? BorderSide.none
                  : BorderSide(color: cs.outlineVariant, width: 0.5),
            );
            if (!active) {
              expect(material.color, cs.surfaceContainerHigh);
            }
          }

          expectButton(calendar);
          expectButton(sortButton);
          expectButton(locateButton);
          expect(
            visibleRect(sortButton).left - visibleRect(calendar).right,
            10,
          );
          expect(
            visibleRect(locateButton).left - visibleRect(sortButton).right,
            10,
          );

          if (total > 100) {
            final firstPage = find.widgetWithText(FilledButton, '1');
            final secondPage = find.widgetWithText(FilledButton, '2');
            expectButton(firstPage, active: true);
            expectButton(secondPage);
            expect(
              tester.widget<Material>(surface(firstPage)).color,
              cs.primary,
            );
            expect(
              visibleRect(secondPage).left - visibleRect(firstPage).right,
              10,
            );
          }

          await settings.setAutoLocateLastReadChapter(true);
          await tester.pumpAndSettle();
          final activeLocateButton = find.widgetWithIcon(
            FilledButton,
            AppGlyph.locate,
          );
          expectButton(activeLocateButton, active: true);
          expect(
            tester.widget<Material>(surface(activeLocateButton)).color,
            cs.primaryContainer,
          );

          // 按钮背景外的透明区域仍可点击，不因紧凑布局缩小触控目标。
          await tester.tapAt(
            tester.getTopLeft(sortButton) + const Offset(1, 24),
          );
          await tester.pumpAndSettle();
          expect(
            find.widgetWithIcon(FilledButton, AppGlyph.descending),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  testWidgets('漫画详情只添加书签组，空组直接取消，有页码书签时先确认', (tester) async {
    final store = BookmarkStore()..debugReset();
    addTearDown(store.debugReset);
    await openDetail(tester, _Manga(total: 1), reduceMotion: true);
    final button = find.byKey(const ValueKey('comic_detail_bookmark'));
    Future<void> tapBookmark() async {
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    expect(tester.widget<IconButton>(button).tooltip, '添加书签');
    await tapBookmark();
    expect(store.groups.single.pathWord, _pathWord);
    expect(store.groups.single.comicName, '测试漫画');
    expect(store.bookmarks, isEmpty);
    expect(find.text('已添加书签'), findsOneWidget);
    expect(tester.widget<IconButton>(button).tooltip, '取消书签');
    await tapBookmark();
    expect(find.byType(AlertDialog), findsNothing);
    expect(store.groups, isEmpty);
    expect(find.text('已取消书签'), findsOneWidget);

    await store.toggle(
      pathWord: _pathWord,
      comicName: '测试漫画',
      chapterUuid: 'chapter-0',
      chapterName: '章节 0',
      page: 3,
    );
    await tester.pumpAndSettle();
    expect(tester.widget<IconButton>(button).tooltip, '取消书签');
    await tapBookmark();
    expect(find.text('该作品有 1 条书签，取消书签会一并删除。'), findsOneWidget);
    expect(store.bookmarks.single.page, 3);
    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await tester.pumpAndSettle();
    expect(store.groups, isEmpty);
    expect(store.bookmarks, isEmpty);
    expect(tester.widget<IconButton>(button).tooltip, '添加书签');
  });

  testWidgets('在线详情标签保留作者筛选、作品跳转、名称回退和缺失路径提示', (tester) async {
    screen(tester, const Size(480, 920));
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const ComicDetailPage(pathWord: _pathWord),
        ),
        rankingTestRoute,
      ],
    );
    addTearDown(router.dispose);
    await openDetail(
      tester,
      _TaggedManga(),
      child: Router.withConfig(config: router),
    );
    await checkComicTags(tester, router);
  });

  const ten = '123456789👩‍💻';
  for (final (page, total, name, label, nextName, nextLabel) in [
    (7, 10, ' ', '7/10', '第二话', null),
    (8, 10, ' $ten尾 ', '$ten... · 8/10', '', '下一话'),
    (9, 10, '', '9/10', ' ', ''),
    (1, 1, ' $ten ', ten, ' $ten尾 ', '$ten...'),
  ]) {
    testWidgets('在线续读 $page/$total 按字符簇截断，满八成显示下一话且仅原始空名回退', (tester) async {
      screen(tester, const Size(480, 920));
      await ReadingHistory.save(
        pathWord: _pathWord,
        chapterUuid: 'chapter-0',
        chapterName: name,
        page: page,
        totalPage: total,
      );
      await openDetail(tester, _TaggedManga(nextName: nextName));
      Finder action(String key) => find.byKey(ValueKey('comic_${key}_action'));
      expect(
        find.descendant(of: action('continue'), matching: find.text(label)),
        findsOneWidget,
      );
      if (nextLabel == null) {
        expect(action('next'), findsNothing);
      } else {
        expect(
          find.descendant(of: action('next'), matching: find.text(nextLabel)),
          findsOneWidget,
        );
      }
    });
  }

  testWidgets('漫画简介复用正文切换，竖屏三行与横屏默认展开策略不变', (tester) async {
    screen(tester, const Size(375, 667));
    final brief = '用于验证漫画详情简介的三行折叠和点按展开。' * 12;
    await openDetail(tester, _Manga(total: 1, brief: brief));
    expect(find.byType(BookBrief), findsOneWidget);
    expect(tester.widget<Text>(find.text(brief)).maxLines, 3);
    await tester.tap(find.text(brief));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.text(brief)).maxLines, isNull);
    await tester.tapAt(
      tester.getTopLeft(find.text(brief)) + const Offset(5, 5),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.text(brief)).maxLines, 3);
    tester.view.physicalSize = const Size(840, 420);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.text(brief)).maxLines, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('首次目录失败展示实际原因；重试只重新请求目录，成功后恢复章节', (tester) async {
    screen(tester, const Size(375, 800));
    final request = Completer<void>();
    final manga = _Manga(total: 1)..delayNextPage = request;
    await openDetail(tester, manga, settle: false);
    expect(manga.delayNextPage, isNull);
    request.completeError(StateError('章节目录服务不可用'));
    await tester.pumpAndSettle();
    expect(find.textContaining('章节目录服务不可用'), findsOneWidget);
    expect(find.byType(ChapterCard), findsNothing);
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(manga.offsets, [0, 0]);
    expect(card(0), findsOneWidget);
    expect(find.text('重试'), findsNothing);
  });

  testWidgets('空目录有提示，重试不复用空页', (tester) async {
    final manga = _Manga(total: 0);
    await openDetail(tester, manga);
    expect(find.text('暂无章节'), findsOneWidget);
    manga.total = 1;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(manga.offsets, [0, 0]);
    expect(card(0), findsOneWidget);
  });

  for (final failure in [false, true]) {
    testWidgets('缓存先定位，刷新${failure ? '失败' : '完成'}不抢回用户滚动位置', (tester) async {
      screen(tester, const Size(375, 667));
      final manga = _Manga(total: 100);
      await openDetail(tester, manga);
      await tester.pumpWidget(const SizedBox());
      await readChapter(90);
      await settings.setAutoLocateLastReadChapter(true);
      final request = manga.delayNextPage = Completer<void>();
      await openDetail(tester, manga, reduceMotion: true, settle: false);
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(manga.offsets, [0, 0]);
      expect(request.isCompleted, isFalse);
      expectHighlight(tester, 90);
      await tester.pump(const Duration(seconds: 2));
      await tester.tap(find.byTooltip(_backToTop));
      await tester.pumpAndSettle();
      expect(card(0).hitTestable(), findsOneWidget);
      if (failure) {
        request.completeError(StateError('刷新目录失败'));
      } else {
        request.complete();
      }
      await tester.pumpAndSettle();
      expect(card(0).hitTestable(), findsOneWidget);
      expect(card(90).hitTestable(), findsNothing);
      expect(find.text('重试'), findsNothing);
    });
  }

  testWidgets('刷新先于定位回调返回时，同一页仍按章节定位；快照不含目标时定位到新页', (tester) async {
    screen(tester, const Size(375, 667));
    final manga = _Manga(total: 100);
    await openDetail(tester, manga);
    await settings.setAutoLocateLastReadChapter(true);
    for (final index in [90, 190]) {
      await tester.pumpWidget(const SizedBox());
      await readChapter(index, listPage: index ~/ 100);
      if (index == 190) {
        manga.total = 200;
        final repo = ComicDetailRepository(_pathWord);
        final snapshot = (await repo.loadFromCache())!;
        await repo.saveToCache(
          ComicDetailData(
            comic: await manga.getComicDetail(_pathWord),
            chapters: snapshot.chapters,
            selectedGroup: 'default',
            chapterPage: 0,
            chapterTotal: 200,
            isCollected: false,
          ),
        );
      }
      await openDetail(tester, manga, reduceMotion: true);
      expectHighlight(tester, index);
    }
  });

  testWidgets('默认关闭，开启后按当前倒序定位离屏章节，高亮 1.5 秒', (tester) async {
    screen(tester, const Size(375, 667));
    final manga = _Manga(total: 100);
    await readChapter(2);
    await openDetail(tester, manga);
    expect(find.byTooltip(_enable), findsOneWidget);
    expect(tester.widget<ChapterCard>(card(2)).isLocateHighlighted, isFalse);

    await tester.tap(find.byTooltip('正序（旧→新）'));
    await tester.pumpAndSettle();
    expect(card(2), findsNothing);
    await tester.tap(find.byTooltip(_enable));
    await tester.pump();
    await tester.pumpAndSettle(const Duration(milliseconds: 16));

    expect(settings.autoLocateLastReadChapter, isTrue);
    expectHighlight(tester, 2);
    expect(manga.offsets, [0]);
    await tester.pump(const Duration(seconds: 1));
    expectHighlight(tester, 2);
    await tester.pump(const Duration(milliseconds: 500));
    final chapter = tester.widget<ChapterCard>(card(2));
    expect(chapter.isLocateHighlighted, isFalse);
    expect(chapter.isLastRead, isTrue);
  });

  testWidgets('定位移出吸顶栏遮挡，目标已完整可见时不重置滚动位置', (tester) async {
    screen(tester, const Size(375, 667));
    final manga = _Manga(total: 100);
    await readChapter(0);
    await openDetail(tester, manga, reduceMotion: true);
    final position = Scrollable.of(tester.element(card(0))).position;
    final view = find.byType(CustomScrollView);
    // 首行仍在视口内，但被吸顶工具栏完全盖住。
    position.jumpTo(tester.getTopLeft(card(0)).dy - tester.getTopLeft(view).dy);
    await tester.pumpAndSettle();
    expect(card(0).hitTestable(), findsNothing);
    await tester.tap(find.byTooltip(_enable));
    await tester.pumpAndSettle();
    expectHighlight(tester, 0);

    await tester.tap(find.widgetWithIcon(FilledButton, AppGlyph.locate));
    await tester.pumpAndSettle();
    position.jumpTo(60);
    await tester.pumpAndSettle();
    expect(card(0).hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip(_enable));
    await tester.pumpAndSettle();
    expectHighlight(tester, 0);
    expect(position.pixels, 60);
    expect(manga.offsets, [0]);
  });

  testWidgets('进入横屏详情，仅滚动右侧章节栏并保留历史分页', (tester) async {
    screen(tester, const Size(640, 360));
    final manga = _Manga();
    await settings.setAutoLocateLastReadChapter(true);
    await readChapter(199, listPage: 1);
    await openDetail(
      tester,
      manga,
      reduceMotion: true,
      brightness: Brightness.dark,
    );

    expectHighlight(tester, 199);
    final scrollables = tester
        .stateList<ScrollableState>(find.byType(Scrollable))
        .where((state) => state.position.axis == Axis.vertical)
        .toList();
    expect(scrollables, hasLength(2));
    expect(scrollables.first.position.pixels, 0);
    expect(scrollables.last.position.pixels, greaterThan(0));
    expect(find.byTooltip(_backToTop), findsNothing);
    expect(manga.offsets, [100]);
  });

  String selectedGroup(WidgetTester tester) => tester
      .widget<ComicGroupSelector>(find.byType(ComicGroupSelector))
      .selected;

  testWidgets('点击立即选中新组，失败保留错误和重试，主动切回后阅读下载仍属于正篇', (tester) async {
    screen(tester, const Size(480, 920));
    final manga = _GroupedManga();
    await ReadingHistory.save(
      pathWord: _pathWord,
      chapterUuid: 'main',
      chapterName: '正篇第一话',
    );
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const ComicDetailPage(pathWord: _pathWord),
        ),
        GoRoute(
          path: '/reader/:pathWord/:chapterUuid',
          name: AppRoutes.reader,
          builder: (context, state) {
            final extra = state.extra;
            return TextButton(
              onPressed: () => context.pop(),
              child: Text(
                '${state.pathParameters['chapterUuid']}/${extra is ReaderExtra ? extra.group : null}',
              ),
            );
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    await openDetail(tester, manga, child: Router.withConfig(config: router));
    await tester.tap(find.text('番外(1)'));
    await tester.pump();
    expect(selectedGroup(tester), 'extra');
    expect(find.byType(AppLoadingIndicator), findsOneWidget);
    expect(find.byType(ChapterCard), findsNothing);
    expect(find.textContaining('正篇第一话'), findsNothing);
    expect(tester.widget<FilledButton>(calendar).onPressed, isNull);
    manga.pending['extra']!.completeError(StateError('番外请求失败'));
    await tester.pumpAndSettle();
    expect(selectedGroup(tester), 'extra');
    expect(find.byType(AppLoadingIndicator), findsNothing);
    expect(find.textContaining('番外请求失败'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
    expect(find.byType(ChapterCard), findsNothing);
    expect(find.textContaining('正篇第一话'), findsNothing);
    expect(tester.widget<FilledButton>(calendar).onPressed, isNull);
    await tester.tap(find.text('正篇(1)'));
    await tester.pumpAndSettle();
    expect(selectedGroup(tester), 'default');
    expect(find.textContaining('番外请求失败'), findsNothing);
    final main = find.widgetWithText(ChapterCard, '正篇第一话');
    expect(tester.widget<ChapterCard>(main).isLastRead, isTrue);
    await tester.tap(main);
    await tester.pumpAndSettle();
    await tester.tap(find.text('main/default'));
    await tester.pumpAndSettle();

    await tester.longPress(main);
    await tester.pumpAndSettle();
    final enqueue = tester
        .widget<FilledButton>(find.widgetWithText(FilledButton, '下载1话'))
        .onPressed!;
    // 队列准备和清理需要真实临时目录 I/O，暂停后仅核对入队快照。
    await tester.runAsync(() async {
      final downloads = DownloadManager()..pauseDownloads();
      try {
        enqueue();
        await Future<void>.delayed(Duration.zero);
        final prefs = await SharedPreferences.getInstance();
        final state = jsonDecode(prefs.getString('download_queue_state_v1')!);
        final task = DownloadManager.decodeQueueTaskJson(state['tasks'].single);
        expect(task?.group, 'default');
        expect(task?.chapter.uuid, 'main');
      } finally {
        await downloads.deleteQueuedChapter(_pathWord, 'main');
        downloads.resumeDownloads();
      }
    });
    await tester.pumpAndSettle();
  });

  testWidgets('切组加载中不重复请求，失败在当前组重试并恢复操作', (tester) async {
    screen(tester, const Size(480, 920));
    final manga = _GroupedManga();
    await openDetail(tester, manga);
    final extra = find.text('番外(1)');
    await tester.tap(extra);
    await tester.pump();
    await tester.tap(extra);
    await tester.pump();
    expect(manga.requests, [('default', 0), ('extra', 0)]);
    expect(selectedGroup(tester), 'extra');
    expect(find.byType(AppLoadingIndicator), findsOneWidget);
    manga.pending['extra']!.completeError(StateError('番外请求失败'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '下载'))
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('重试'));
    await tester.pump();
    expect(selectedGroup(tester), 'extra');
    expect(find.textContaining('番外请求失败'), findsNothing);
    expect(find.byType(AppLoadingIndicator), findsOneWidget);
    expect(manga.requests, [('default', 0), ('extra', 0), ('extra', 0)]);
    manga.pending['extra']!.complete(Chapter(uuid: 'e', index: 0, name: '番外篇'));
    await tester.pumpAndSettle();
    expect(selectedGroup(tester), 'extra');
    expect(find.widgetWithText(ChapterCard, '番外篇'), findsOneWidget);
    expect(tester.widget<FilledButton>(calendar).onPressed, isNotNull);
  });

  testWidgets('请求番外时点回原组取消切换，不重新定位到历史页', (tester) async {
    screen(tester, const Size(480, 920));
    final manga = _GroupedManga();
    await openDetail(tester, manga);
    await tester.tap(find.text('短篇(101)'));
    await tester.pump();
    manga.pending['short']!.complete(
      Chapter(uuid: 's1', index: 0, name: '短篇第一话'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '2'));
    await tester.pump();
    manga.pending['short']!.complete(
      Chapter(uuid: 's101', index: 100, name: '短篇末话'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('番外(1)'));
    await tester.pump();
    expect(selectedGroup(tester), 'extra');
    expect(find.widgetWithText(FilledButton, '2'), findsNothing);
    await tester.tap(find.text('短篇(101)'));
    await tester.pump();
    manga.pending['extra']!.complete(Chapter(uuid: 'e', index: 0, name: '番外篇'));
    await tester.pumpAndSettle();
    expect(selectedGroup(tester), 'short');
    expect(find.widgetWithText(ChapterCard, '短篇末话'), findsOneWidget);
  });

  for (final fail in [false, true]) {
    testWidgets('快速切组只应用最后一组及其历史页，忽略迟到的${fail ? '失败' : '成功'}', (tester) async {
      screen(tester, const Size(480, 920));
      final manga = _GroupedManga();
      await ReadingHistory.save(
        pathWord: _pathWord,
        group: 'short',
        chapterUuid: 's101',
        chapterName: '短篇末话',
        chapterListPage: 1,
      );
      await openDetail(tester, manga);
      await tester.tap(find.text('番外(1)'));
      await tester.pump();
      await tester.tap(find.text('短篇(101)'));
      await tester.pump();
      expect(manga.requests, [('default', 0), ('extra', 0), ('short', 100)]);
      manga.pending['short']!.complete(
        Chapter(uuid: 's101', index: 100, name: '短篇末话'),
      );
      await tester.pumpAndSettle();
      expect(selectedGroup(tester), 'short');
      if (fail) {
        manga.pending['extra']!.completeError(StateError('过期的番外错误'));
      } else {
        manga.pending['extra']!.complete(
          Chapter(uuid: 'e', index: 0, name: '番外篇'),
        );
      }
      await tester.pumpAndSettle();
      expect(selectedGroup(tester), 'short');
      expect(
        tester.widget<ChapterCard>(find.byType(ChapterCard)).isLastRead,
        isTrue,
      );
      expect(find.widgetWithText(ChapterCard, '短篇末话'), findsOneWidget);
      expect(find.textContaining('过期的番外错误'), findsNothing);
    });
  }

  Future<void> refresh(WidgetTester tester) async {
    unawaited(
      tester
          .widget<RefreshIndicator>(find.byType(RefreshIndicator))
          .onRefresh(),
    );
    await tester.pump();
  }

  Future<void> goToPage(WidgetTester tester, int page) async {
    await tester.tap(find.widgetWithText(FilledButton, '$page'));
    await tester.pumpAndSettle();
  }

  testWidgets('下拉只强刷详情和眼前的历史页，不跳到阅读进度或清空其他页', (tester) async {
    screen(tester, const Size(480, 920));
    final manga = _TimelineManga();
    await readChapter(201, listPage: 2);
    await openDetail(tester, manga);
    await goToPage(tester, 2);
    await goToPage(tester, 1);
    expect(manga.offsets, [200, 100, 0]);
    await refresh(tester);
    await tester.pumpAndSettle();
    expect(card(0), findsOneWidget);
    expect(manga.details, 2);
    expect(manga.offsets, [200, 100, 0, 0]);
    await goToPage(tester, 2);
    await goToPage(tester, 3);
    expect(manga.offsets, [200, 100, 0, 0]);
    await tester.pumpWidget(const SizedBox());
    await openDetail(tester, manga);
    expect(manga.details, 2);
    expect(manga.offsets, [200, 100, 0, 0, 200]);
  });

  testWidgets('末页查到第 301 话后翻回历史页不会丢掉第 4 页，缩减时下拉回退到可用末页', (tester) async {
    screen(tester, const Size(480, 920));
    final manga = _Manga(total: 300);
    await openDetail(tester, manga);
    manga.total = 301;
    await goToPage(tester, 3);
    await goToPage(tester, 1);
    expect(find.text('默认(301)'), findsOneWidget);
    await goToPage(tester, 4);
    expect(card(300), findsOneWidget);
    manga.total = 190;
    await refresh(tester);
    await tester.pumpAndSettle();
    expect(card(100), findsOneWidget);
    expect(find.widgetWithText(FilledButton, '3'), findsNothing);
    await goToPage(tester, 1);
    expect(manga.offsets, [0, 200, 300, 100, 0]);
  });

  testWidgets('重进、翻页和收藏查询不续期，详情过期后仍复用历史页', (tester) async {
    screen(tester, const Size(480, 920));
    final manga = _TimelineManga();
    await openDetail(tester, manga);
    final repo = ComicDetailRepository(_pathWord);
    final key = AppStorage.cache.fullKey(repo.cacheKey);
    final snapshot = (await repo.loadFromCache())!.toJson();
    await AppStorage.cache.put(
      repo.cacheKey,
      snapshot,
      ttl: const Duration(hours: 1),
    );
    final before = await AppStorage.preferences.getJson(key);
    await goToPage(tester, 2);
    await tester.pumpWidget(const SizedBox());
    await openDetail(tester, manga);
    expect(card(0), findsOneWidget);
    expect(manga.details, 1);
    expect(manga.queries, 2);
    expect(manga.offsets, [0, 100]);
    final after = await AppStorage.preferences.getJson(key);
    expect(
      after[AppPersistentCache.expiresAtKey],
      before[AppPersistentCache.expiresAtKey],
    );
    await AppStorage.cache.put(
      repo.cacheKey,
      snapshot,
      ttl: const Duration(seconds: -1),
    );
    await goToPage(tester, 2);
    expect(await repo.loadFromCache(), isNull);
    await tester.pumpWidget(const SizedBox());
    await openDetail(tester, manga);
    expect(manga.details, 2);
    expect(manga.offsets, [0, 100]);
    expect(card(0), findsOneWidget);
  });

  testWidgets('读到历史页最后一话时重进和下拉不偷拉末页，保留下一话入口', (tester) async {
    screen(tester, const Size(480, 920));
    final manga = _Manga(total: 250);
    await openDetail(tester, manga);
    await goToPage(tester, 2);
    await tester.pumpWidget(const SizedBox());
    await ReadingHistory.save(
      pathWord: _pathWord,
      chapterUuid: 'chapter-199',
      chapterName: '章节 199',
      chapterListPage: 1,
      page: 10,
      totalPage: 10,
    );
    await openDetail(tester, manga);
    expect(manga.offsets, [0, 100]);
    expect(find.byKey(const ValueKey('comic_next_action')), findsOneWidget);
    await refresh(tester);
    await tester.pumpAndSettle();
    expect(manga.offsets, [0, 100, 100]);
    expect(find.byKey(const ValueKey('comic_next_action')), findsOneWidget);
    await goToPage(tester, 3);
    expect(manga.offsets, [0, 100, 100, 200]);
  });

  FilledButton collectButton(WidgetTester tester) =>
      tester.widget<FilledButton>(
        find.ancestor(
          of: find.byIcon(AppGlyph.heart),
          matching: find.byWidgetPredicate((w) => w is FilledButton),
        ),
      );

  testWidgets('旧收藏查询不能覆盖刷新后的手动收藏或回写缓存', (tester) async {
    screen(tester, const Size(480, 920));
    final manga = _CollectManga();
    await openDetail(tester, manga);
    await refresh(tester);
    expect(manga.queries, hasLength(2));
    manga.queries.last.complete({});
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(AppGlyph.heart));
    await tester.pump();
    manga.toggles.single.complete();
    await tester.pumpAndSettle();
    final repo = ComicDetailRepository(_pathWord);
    expect((await repo.loadFromCache())?.isCollected, isTrue);
    await repo.invalidateCache();

    manga.queries.first.complete({});
    await tester.pumpAndSettle();
    expect(find.byIcon(AppGlyph.heartFilled), findsOneWidget);
    expect(await repo.loadFromCache(), isNull);
  });

  testWidgets('旧收藏查询失败不提前启用按钮或结束新刷新', (tester) async {
    screen(tester, const Size(480, 920));
    final manga = _CollectManga();
    await openDetail(tester, manga);
    manga.queries.single.complete({});
    await tester.pumpAndSettle();
    await refresh(tester);
    await refresh(tester);
    expect(manga.queries, hasLength(3));
    manga.queries[1].completeError(StateError('旧查询失败'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(collectButton(tester).onPressed, isNull);
    expect(
      find.byKey(const ValueKey('comic_detail_refreshing')),
      findsOneWidget,
    );
    manga.queries.last.completeError(StateError('新查询失败'));
    await tester.pumpAndSettle();
    expect(collectButton(tester).onPressed, isNotNull);
    expect(find.byKey(const ValueKey('comic_detail_refreshing')), findsNothing);
  });

  testWidgets('旧刷新被目录请求阻塞时，恢复后不再发起过期收藏查询', (tester) async {
    screen(tester, const Size(480, 920));
    final manga = _CollectManga();
    await openDetail(tester, manga);
    manga.queries.single.complete({});
    await tester.pumpAndSettle();
    final delayed = manga.delayNextPage = Completer<void>();
    await refresh(tester);
    expect(manga.delayNextPage, isNull);
    expect(tester.widget<FilledButton>(calendar).onPressed, isNull);
    await refresh(tester);
    expect(tester.widget<FilledButton>(calendar).onPressed, isNotNull);
    manga.queries.last.complete({'collect': 1});
    await tester.pumpAndSettle();
    final count = manga.queries.length;
    delayed.complete();
    await tester.pump();
    expect(manga.queries, hasLength(count));
    expect(find.byIcon(AppGlyph.heartFilled), findsOneWidget);
  });

  testWidgets('收藏提交期间刷新不以旧服务端值覆盖本次操作', (tester) async {
    screen(tester, const Size(480, 920));
    final manga = _CollectManga();
    await openDetail(tester, manga);
    manga.queries.single.complete({});
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(AppGlyph.heart));
    await tester.pump();
    await refresh(tester);
    if (!manga.queries.last.isCompleted) manga.queries.last.complete({});
    await tester.pump();
    expect(find.byIcon(AppGlyph.heartFilled), findsOneWidget);
    expect(
      (await ComicDetailRepository(_pathWord).loadFromCache())?.isCollected,
      isFalse,
      reason: '目录刷新不能把尚未确认的收藏写进缓存',
    );
    manga.toggles.single.complete();
    await tester.pumpAndSettle();
    expect(find.byIcon(AppGlyph.heartFilled), findsOneWidget);
    expect(
      (await ComicDetailRepository(_pathWord).loadFromCache())?.isCollected,
      isTrue,
    );
  });

  Future<void> login(String id) => UserManager().saveLogin(
    token: '12345-$id',
    userId: id,
    username: id,
    nickname: id,
    avatar: '',
    loginSource: 'hotmanga',
    fillOnlyIfEmpty: false,
  );

  testWidgets('详情缓存只向原账号展示已确认的收藏，换号后查询失败也不沿用', (tester) async {
    screen(tester, const Size(480, 920));
    final manga = _CollectManga();
    await UserManager().init();
    await login('a');
    await openDetail(tester, manga);
    manga.queries.single.complete({'collect': 1});
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());

    await openDetail(tester, manga, settle: false);
    expect(find.byIcon(AppGlyph.heartFilled), findsOneWidget);
    manga.queries.last.complete({'collect': 1});
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());

    await login('b');
    await openDetail(tester, manga, settle: false);
    expect(find.byIcon(AppGlyph.heartFilled), findsNothing);
    expect(collectButton(tester).onPressed, isNull);
    manga.queries.last.completeError(StateError('新账号查询失败'));
    await tester.pumpAndSettle();
    expect(collectButton(tester).onPressed, isNotNull);
    expect(manga.queries, hasLength(3));
  });

  testWidgets('收藏刷新中切号，刷新标记由新账号查询收尾', (tester) async {
    screen(tester, const Size(480, 920));
    final manga = _CollectManga();
    await UserManager().init();
    await login('a');
    await openDetail(tester, manga);
    manga.queries.single.complete({});
    await tester.pumpAndSettle();
    await refresh(tester);
    await login('b');
    await tester.pump();
    expect(manga.queries, hasLength(3));
    manga.queries.last.complete({'collect': 1});
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('comic_detail_refreshing')), findsNothing);
    manga.queries[1].complete({});
    await tester.pumpAndSettle();
    expect(find.byIcon(AppGlyph.heartFilled), findsOneWidget);
  });

  testWidgets('切换漫画账号重新查询收藏，旧账号失败不能回滚新收藏', (tester) async {
    screen(tester, const Size(480, 920));
    final manga = _CollectManga();
    await UserManager().init();
    await login('a');
    await openDetail(tester, manga);
    manga.queries.single.complete({});
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(AppGlyph.heart));
    await tester.pump();
    await login('b');
    await tester.pump();
    expect(manga.queries, hasLength(2));
    expect(collectButton(tester).onPressed, isNull);
    manga.queries.last.complete({'collect': 1});
    await tester.pumpAndSettle();
    manga.toggles.single.completeError(StateError('旧账号收藏失败'));
    await tester.pumpAndSettle();
    expect(find.byIcon(AppGlyph.heartFilled), findsOneWidget);
    expect(
      (await ComicDetailRepository(_pathWord).loadFromCache())?.isCollected,
      isTrue,
    );
  });

  for (final fail in [false, true]) {
    testWidgets('切组再切回同 UUID 时旧预取${fail ? '失败' : '成功'}不影响下一话和分页缓存', (
      tester,
    ) async {
      screen(tester, const Size(480, 920));
      final manga = _PrefetchManga();
      await ReadingHistory.save(
        pathWord: _pathWord,
        group: 'short',
        chapterUuid: 'current',
        chapterName: '短篇第一百话',
        page: 10,
        totalPage: 10,
      );
      await openDetail(tester, manga);
      await tester.tap(find.text('短篇(101)'));
      await tester.pump();
      manga.pending['short']!.complete(
        Chapter(uuid: 'current', index: 99, name: '短篇第一百话', next: 'next'),
      );
      await tester.pumpAndSettle();
      expect(manga.nextPages, hasLength(1));
      await tester.tap(find.text('正篇(1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('短篇(101)'));
      await tester.pumpAndSettle();
      expect(manga.nextPages, hasLength(2));
      manga.nextPages.last.complete('新预取');
      await tester.pumpAndSettle();
      expect(find.text('新预取'), findsOneWidget);
      if (fail) {
        manga.nextPages.first.completeError(StateError('过期的预取失败'));
      } else {
        manga.nextPages.first.complete('旧预取');
      }
      await tester.pumpAndSettle();
      expect(find.text('新预取'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, '2'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ChapterCard, '新预取'), findsOneWidget);
      expect(manga.nextPages, hasLength(2));
    });
  }

  testWidgets('从阅读器返回定位当前页，跨页则不滚动、不请求', (tester) async {
    screen(tester, const Size(375, 667));
    final manga = _Manga();
    await settings.setAutoLocateLastReadChapter(true);
    await readChapter(0);
    var nextRead = 90;
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const ComicDetailPage(pathWord: _pathWord),
        ),
        GoRoute(
          path: '/reader/:pathWord/:chapterUuid',
          name: AppRoutes.reader,
          builder: (context, _) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () {
                  readChapter(nextRead, listPage: nextRead ~/ 100);
                  context.pop();
                },
                child: const Text('返回详情'),
              ),
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await openDetail(tester, manga, child: Router.withConfig(config: router));

    await tester.tap(card(0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('返回详情'));
    await tester.pumpAndSettle();
    expectHighlight(tester, 90);
    expect(manga.offsets, [0]);

    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    final before = position.pixels;
    nextRead = 101;
    await tester.tap(card(90));
    await tester.pumpAndSettle();
    await tester.tap(find.text('返回详情'));
    await tester.pumpAndSettle();
    expect(position.pixels, before);
    expect(card(101), findsNothing);
    expect(tester.widget<ChapterCard>(card(90)).isLocateHighlighted, isFalse);
    expect(manga.offsets, [0]);
  });

  testWidgets('竖屏拖动章节即收起封面简介，章节工具栏吸顶且不自动翻页', (tester) async {
    screen(tester, const Size(375, 667));
    const brief = '测试漫画简介';
    final manga = _Manga(brief: brief);
    await openDetail(tester, manga);

    final view = find.byType(CustomScrollView);
    expect(view, findsOneWidget);
    final groups = find.byType(ComicGroupSelector);
    expect(tester.getSize(groups).width, tester.getSize(view).width - 32);
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    final scrollbar = tester.widget<RawScrollbar>(find.byType(RawScrollbar));
    expect(scrollbar.thumbVisibility, isNot(true));
    expect(scrollbar.thickness, 3);
    final controls = find.byTooltip(_enable);
    final initialControlsTop = tester.getTopLeft(controls).dy;
    final initialBriefTop = tester.getTopLeft(find.text(brief)).dy;

    await tester.timedDrag(
      card(0),
      const Offset(0, -65),
      const Duration(milliseconds: 400),
    );
    await tester.pumpAndSettle();
    expect(position.pixels, greaterThan(0));
    expect(tester.getTopLeft(find.text(brief)).dy, lessThan(initialBriefTop));
    expect(tester.getTopLeft(controls).dy, lessThan(initialControlsTop));
    expect(manga.offsets, [0]);

    await tester.timedDrag(
      card(2),
      const Offset(0, -460),
      const Duration(milliseconds: 500),
    );
    await tester.pumpAndSettle();
    expect(find.text(brief).hitTestable(), findsNothing);
    expect(controls.hitTestable(), findsOneWidget);
    expect(card(0).hitTestable(), findsNothing);
    expect(manga.offsets, [0]);
    final pinnedTop = tester.getTopLeft(controls).dy;

    await tester.tap(find.widgetWithText(FilledButton, '2'));
    await tester.pumpAndSettle();
    expect(card(100).hitTestable(), findsOneWidget);
    expect(tester.getTopLeft(controls).dy, closeTo(pinnedTop, 0.01));
    expect(manga.offsets, [0, 100]);
  });

  for (final mouseWheel in [false, true]) {
    testWidgets('反向${mouseWheel ? '滚轮' : '拖动'}时漫画信息不提前显示', (tester) async {
      screen(tester, const Size(375, 667));
      const brief = '测试漫画简介';
      final manga = _Manga(brief: brief);
      await openDetail(tester, manga);
      final view = find.byType(CustomScrollView);
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      position.jumpTo(550);
      await tester.pumpAndSettle();
      final synopsis = find.text(brief);
      expect(synopsis.hitTestable(), findsNothing);

      final start = tester.getCenter(view) + const Offset(0, 80);
      if (mouseWheel) {
        await tester.sendEventToBinding(
          PointerScrollEvent(
            position: start,
            scrollDelta: const Offset(0, -60),
          ),
        );
      } else {
        final drag = await tester.startGesture(start);
        await drag.moveBy(const Offset(0, 30));
        await drag.moveBy(const Offset(0, 55));
        await tester.pump();
        expect(synopsis.hitTestable(), findsNothing);
        await drag.up();
      }
      await tester.pumpAndSettle();
      expect(position.pixels, inExclusiveRange(300, 550));
      expect(synopsis.hitTestable(), findsNothing);

      position.jumpTo(0);
      await tester.pumpAndSettle();
      expect(synopsis.hitTestable(), findsOneWidget);
      expect(manga.offsets, [0]);
    });
  }

  for (final reduceMotion in [false, true]) {
    testWidgets('封面简介滚出后可回顶（减少动画：$reduceMotion）', (tester) async {
      screen(tester, const Size(375, 667));
      const brief = '测试漫画简介';
      final manga = _Manga(brief: brief);
      await openDetail(tester, manga, reduceMotion: reduceMotion);

      final backToTop = find.byTooltip(_backToTop);
      final synopsis = find.text(brief);
      final view = find.byType(CustomScrollView);
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      final infoEnd =
          tester.getBottomLeft(synopsis).dy - tester.getTopLeft(view).dy;
      expect(backToTop, findsNothing);

      position.jumpTo(infoEnd - 8);
      await tester.pumpAndSettle();
      expect(backToTop, findsNothing);

      position.jumpTo(infoEnd + 300);
      await tester.pumpAndSettle();
      expect(synopsis.hitTestable(), findsNothing);
      expect(backToTop.hitTestable(), findsOneWidget);
      expect(find.byTooltip('下载中心'), findsNothing);

      await tester.tap(backToTop);
      if (reduceMotion) {
        expect(position.pixels, position.minScrollExtent);
      }
      await tester.pumpAndSettle();
      expect(position.pixels, position.minScrollExtent);
      expect(synopsis.hitTestable(), findsOneWidget);
      expect(backToTop, findsNothing);
      expect(manga.offsets, [0]);
    });
  }

  testWidgets('已有下载时标题栏可打开下载中心，底部不再显示下载入口', (tester) async {
    screen(tester, const Size(375, 667));
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) =>
              const ComicDetailPage(pathWord: _downloadedPathWord),
        ),
        GoRoute(
          path: '/download-center',
          name: AppRoutes.downloadCenter,
          builder: (_, _) => const Scaffold(body: Text('下载中心测试页')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await openDetail(
      tester,
      _Manga(),
      child: Router.withConfig(config: router),
    );

    final downloads = find.byTooltip('下载中心');
    expect(downloads, findsOneWidget);
    expect(
      find.ancestor(of: downloads, matching: find.byType(AppBar)),
      findsOneWidget,
    );
    expect(find.byType(FloatingActionButton), findsNothing);
    await tester.tap(downloads);
    await tester.pumpAndSettle();
    expect(find.text('下载中心测试页'), findsOneWidget);
  });

  testWidgets('无分组单页保留时间线、排序和定位，短目录不产生额外滚动', (tester) async {
    screen(tester, const Size(375, 667));
    await openDetail(tester, _Manga(total: 1, hasGroup: false));
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position;
    expect(position.maxScrollExtent, 0);
    expect(tester.getSize(card(0)).height, chapterTileExtent(1));
    expect(find.byTooltip(_backToTop), findsNothing);
    expect(find.byTooltip('正序（旧→新）').hitTestable(), findsOneWidget);
    expect(find.byTooltip(_enable).hitTestable(), findsOneWidget);
    await openTimeline(tester);
    expect(find.text('章节 0'), findsWidgets);
    expect(find.text('日期暂不可用'), findsOneWidget);
    expect(find.text('日期未知'), findsOneWidget);
    await closeTimeline(tester);
    expect(position.maxScrollExtent, 0);
  });

  testWidgets('时间线按自动定位的历史页统计，翻页和倒序不串数据、不请求、不改变目录位置', (tester) async {
    screen(tester, const Size(375, 812));
    final manga = _TimelineManga(latestId: 'chapter-202');
    await settings.setAutoLocateLastReadChapter(true);
    await readChapter(175, listPage: 1);
    await openDetail(tester, manga);
    expectHighlight(tester, 175);
    final position = Scrollable.of(tester.element(card(175))).position;
    final before = position.pixels;
    expect(before, greaterThan(0));
    await openTimeline(tester);
    expect(find.text('章节 100 – 章节 199，共 100 话'), findsOneWidget);
    expect(find.text('2022-02-01 – 2022-02-08，历经 7 天'), findsOneWidget);
    expect(find.text('至今'), findsNothing);
    expect(find.text('0.07 天/话'), findsOneWidget);
    expect(find.textContaining(RegExp(r'已 \d+ 天未更新')), findsNothing);
    expect(find.byKey(const ValueKey('timeline-bar-2022-02-01')), findsNothing);
    expect(find.text('全部记录'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('章节 100'),
      180,
      scrollable: find
          .descendant(
            of: find.byType(AppSheet),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Scrollable &&
                  widget.axisDirection == AxisDirection.down,
            ),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.text('章节 100').hitTestable(), findsOneWidget);
    await closeTimeline(tester);
    expect(position.pixels, before);
    expect(card(175).hitTestable(), findsOneWidget);
    expect(manga.offsets, [100]);

    await tester.tap(find.widgetWithText(FilledButton, '3'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('正序（旧→新）'));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(card(202)).dx,
      lessThan(tester.getTopLeft(card(201)).dx),
    );
    await openTimeline(tester);
    expect(find.text('章节 200 – 章节 202，共 3 话'), findsOneWidget);
    expect(find.text('2022-03-01 – 2022-03-08，历经 7 天'), findsOneWidget);
    expect(find.text('至今'), findsOneWidget);
    expect(find.text('3.5 天/话'), findsOneWidget);
    expect(find.textContaining(RegExp(r'已 \d+ 天未更新')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('timeline-bar-2022-03-08')));
    await tester.pumpAndSettle();
    final day = find.byKey(const ValueKey('timeline-day-2022-03-08'));
    double top(int i) => tester
        .getTopLeft(find.descendant(of: day, matching: find.text('章节 $i')))
        .dy;
    expect(top(201), lessThan(top(202)));
    await closeTimeline(tester);
    expect(find.byIcon(AppGlyph.descending), findsOneWidget);
    expect(card(202).hitTestable(), findsOneWidget);
    expect(manga.offsets, [100, 200]);
    expect(manga.details, 1);
    expect(manga.queries, 1);
  });

  testWidgets('完结漫画显示末话日期，隐藏已等待天数、至今柱和下一话预计', (tester) async {
    screen(tester, const Size(375, 812));
    await readChapter(202, listPage: 2);
    final manga = _TimelineManga(latestId: 'chapter-202', status: '已完結');
    await openDetail(tester, manga);
    await openTimeline(tester);
    expect(find.text('已完结于 2022-03-08'), findsOneWidget);
    expect(find.textContaining('未更新'), findsNothing);
    expect(find.text('至今'), findsNothing);
    expect(find.textContaining('预计'), findsNothing);
    expect(manga.offsets, [200]);
  });

  for (final (source, id, nested, verified) in [
    ('仅同名和阅读记录', null, null, false),
    ('详情 UUID', null, {'uuid': 'chapter-202'}, true),
    ('详情 ID', null, {'id': 'chapter-202'}, true),
    ('详情 ID 冲突', 'chapter-202', {'uuid': 'chapter-100'}, false),
  ]) {
    testWidgets('末页时间线仅在最新章身份明确时展示距今天数：$source', (tester) async {
      screen(tester, const Size(375, 812));
      await readChapter(202, listPage: 2);
      final manga = _TimelineManga(latestId: id, latest: nested);
      await openDetail(tester, manga);
      await openTimeline(tester);
      expect(find.text('章节 200 – 章节 202，共 3 话'), findsOneWidget);
      expect(find.text('至今'), verified ? findsOneWidget : findsNothing);
      expect(
        find.textContaining('预计'),
        verified ? findsOneWidget : findsNothing,
      );
      expect(
        find.textContaining(RegExp(r'已 \d+ 天未更新')),
        verified ? findsOneWidget : findsNothing,
      );
      expect(manga.offsets, [200]);
    });
  }

  testWidgets('无分页时操作区仅在分组放不下时换行，变宽后重新同行', (tester) async {
    screen(tester, const Size(430, 900));
    final manga = _GroupedManga();
    await openDetail(tester, manga);
    final groups = find.byType(ComicGroupSelector);
    final locate = find.widgetWithIcon(FilledButton, AppGlyph.locateOff);
    final sort = find.widgetWithIcon(FilledButton, AppGlyph.ascending);
    final groupRect = tester.getRect(groups);
    expect(groupRect.width, 430 - 32);
    final shortLabel = find.widgetWithText(TextButton, '正篇(1)');
    final longLabel = find.widgetWithText(TextButton, '短篇(101)');
    expect(
      tester.getSize(longLabel).width,
      greaterThan(tester.getSize(shortLabel).width),
    );
    expect(tester.getSize(longLabel).height, tester.getSize(shortLabel).height);
    expect(groupRect.bottom, lessThanOrEqualTo(tester.getTopLeft(calendar).dy));
    expect(tester.getTopRight(locate).dx, groupRect.right);
    expect(tester.getCenter(calendar).dy, tester.getCenter(sort).dy);
    expect(tester.getCenter(calendar).dy, tester.getCenter(locate).dy);
    for (final label in ['正篇(1)', '番外(1)', '短篇(101)']) {
      expect(find.text(label).hitTestable(), findsOneWidget);
    }

    tester.view.physicalSize = const Size(760, 900);
    await tester.pumpAndSettle();
    expect(tester.getCenter(groups).dy, tester.getCenter(calendar).dy);
    expect(
      tester.getTopRight(groups).dx,
      lessThan(tester.getTopLeft(calendar).dx),
    );
    expect(tester.getTopRight(locate).dx, 760 - 16);
    expect(manga.requests, [('default', 0)]);
    expect(tester.takeException(), isNull);
  });

  for (final size in [const Size(320, 700), const Size(640, 360)]) {
    testWidgets('双倍字号分组可横滑，切组与翻页期间时间线禁用（$size）', (tester) async {
      screen(tester, size);
      final manga = _GroupedManga();
      await openDetail(tester, manga, textScale: 2, reduceMotion: true);
      final left = tester.getTopLeft(calendar);
      final strip = find.byKey(const PageStorageKey('comic-groups-$_pathWord'));
      expect(tester.getBottomLeft(strip).dy, lessThanOrEqualTo(left.dy));
      expect(
        tester.getSize(strip).width,
        tester.getSize(find.byType(CustomScrollView).last).width - 32,
      );
      final short = find.text('短篇(101)');
      expect(short.hitTestable(), findsNothing);
      await tester.drag(find.text('正篇(1)'), const Offset(-600, 0));
      await tester.pumpAndSettle();
      expect(short.hitTestable(), findsOneWidget);
      expect(tester.getTopLeft(calendar), left);
      expect(calendar.hitTestable(), findsOneWidget);
      expect(find.byTooltip('正序（旧→新）').hitTestable(), findsOneWidget);
      expect(find.byTooltip(_enable).hitTestable(), findsOneWidget);
      await tester.tap(short);
      await tester.pump();
      expect(tester.widget<FilledButton>(calendar).onPressed, isNull);
      manga.pending['short']!.complete(
        Chapter(
          uuid: 's1',
          index: 0,
          name: '短篇第一话',
          datetimeCreated: '2022-04-01',
        ),
      );
      await tester.pumpAndSettle();
      await openTimeline(tester);
      expect(find.textContaining('2022-04-01'), findsOneWidget);
      await closeTimeline(tester);
      await tester.tap(find.widgetWithText(FilledButton, '2'));
      await tester.pump();
      expect(tester.widget<FilledButton>(calendar).onPressed, isNull);
      manga.pending['short']!.complete(
        Chapter(
          uuid: 's101',
          index: 100,
          name: '短篇末话',
          datetimeCreated: '2022-04-08',
        ),
      );
      await tester.pumpAndSettle();
      await openTimeline(tester);
      expect(find.textContaining('2022-04-08'), findsOneWidget);
      expect(find.textContaining('2022-04-01'), findsNothing);
      await closeTimeline(tester);
      expect(selectedGroup(tester), 'short');
      expect(short.hitTestable(), findsOneWidget);
      expect(manga.requests, [('default', 0), ('short', 0), ('short', 100)]);
      expect(tester.takeException(), isNull);
    });
  }
}
