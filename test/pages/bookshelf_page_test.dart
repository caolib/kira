import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kira/api/api_client.dart';
import 'package:kira/api/manga/manga_api.dart';
import 'package:kira/api/novel/novel_api.dart';
import 'package:kira/models/api_ordering.dart';
import 'package:kira/models/comic.dart' hide Theme;
import 'package:kira/models/novel.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/pages/bookshelf_page.dart';
import 'package:kira/pages/novel_bookshelf_page.dart';
import 'package:kira/providers/app_providers.dart';
import 'package:kira/providers/epub_providers.dart';
import 'package:kira/providers/novel_providers.dart';
import 'package:kira/providers/repository_providers.dart';
import 'package:kira/repositories/bookshelf_repository.dart';
import 'package:kira/repositories/epub_library.dart';
import 'package:kira/repositories/novel_bookshelf_repository.dart';
import 'package:kira/routing/app_router.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/utils/reading_history.dart';
import 'package:kira/widgets/app_sheet.dart';
import 'package:kira/widgets/bookshelf_filter_button.dart';
import 'package:kira/widgets/comic_card_surface.dart';
import 'package:kira/widgets/ink_heading.dart';
import 'package:kira/widgets/ink_illustration.dart';
import 'package:kira/widgets/ink_sort_button.dart';
import 'package:kira/widgets/load_more_footer.dart';
import 'package:kira/widgets/update_badge.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import '../account_storage_test_support.dart';
import '../novel_api_test.dart' show NovelTestUser;
import '../test_helpers.dart';
import 'search_page_test_support.dart' show installSearchImageCache;

class _User extends NovelTestUser {
  @override
  bool showNovel = true;

  @override
  bool get isLoggedIn => isCopyLoggedIn;

  @override
  bool get isCopyLoggedIn => copyToken?.isNotEmpty == true;

  @override
  SavedCredential? get currentCredential => !isLoggedIn
      ? null
      : SavedCredential(
          username: copyToken!,
          userId: 'id-$copyToken',
          password: '',
          token: token,
          loginSource: 'hotmanga',
        );

  void switchAccount(String name) {
    token = '12345-$name';
    copyToken = name;
  }

  @override
  String bookshelfOrdering = ApiOrdering.datetimeUpdated;

  void changeOrder(String value) {
    bookshelfOrdering = value;
    notifyListeners();
  }
}

class _MangaApi extends Fake implements MangaApi {
  int total = 42;
  int calls = 0;
  final offsets = <int>[];
  final limits = <int>[];
  final pages = <int, List<BookshelfItem>>{};
  Completer<({List<BookshelfItem> list, int total})>? pending;

  @override
  Future<({List<BookshelfItem> list, int total})> getBookshelf({
    int limit = 18,
    int offset = 0,
    String ordering = ApiOrdering.datetimeUpdated,
  }) async {
    calls++;
    offsets.add(offset);
    limits.add(limit);
    if (pending case final request?) return request.future;
    return (
      list:
          pages[offset] ??
          (total == 0
              ? <BookshelfItem>[]
              : <BookshelfItem>[
                  BookshelfItem(
                    comic: Comic(
                      name: '漫画$offset',
                      pathWord: 'comic$offset',
                      cover: '',
                    ),
                  ),
                ]),
      total: total,
    );
  }
}

class _Client extends Fake implements ApiClient {
  _Client(this.manga);

  @override
  final MangaApi manga;
}

class _ComicRepo extends ComicBookshelfRepository {
  _ComicRepo(this.owner);
  final _User owner;
  final _cache = <String?, ComicBookshelfData>{};
  ComicBookshelfData? get cached => _cache[owner.copyToken];
  set cached(ComicBookshelfData data) => _cache[owner.copyToken] = data;
  Completer<ComicBookshelfData?>? pending;

  @override
  Future<ComicBookshelfData?> loadFromCache() =>
      pending?.future ?? Future.value(cached);

  @override
  Future<void> saveToCache(ComicBookshelfData data) async => cached = data;
}

class _NovelApi extends Fake implements NovelApi {
  _NovelApi(this.user);
  final _User user;

  @override
  String get cacheScope => user.copyToken ?? 'guest';
}

class _NovelRepo extends NovelBookshelfRepository {
  _NovelRepo(NovelApi api) : super(api: api);

  int total = 73;
  int calls = 0;
  List<NovelShelfEntry> items = const [
    NovelShelfEntry(
      uuid: 1,
      book: NovelBook(uuid: 'novel', pathWord: 'novel', name: '小说'),
    ),
  ];

  @override
  Future<NovelShelfCache> load({String? ordering}) async {
    calls++;
    return NovelShelfCache(
      items: total == 0 ? [] : items,
      total: total,
      scope: '10040',
      cacheTime: DateTime.now(),
    );
  }

  @override
  Future<NovelShelfCache> forceRefreshApi({String? ordering}) =>
      load(ordering: ordering);

  @override
  Future<NovelPage<NovelShelfEntry>> loadPage({
    required int offset,
    int limit = 18,
    String? ordering,
  }) async =>
      NovelPage(list: const [], total: total, limit: limit, offset: offset);
}

class _LocalLibrary extends EpubLibrary {
  int calls = 0;
  final books = <EpubBook>[];

  @override
  Future<List<EpubBook>> listBooks() async {
    ++calls;
    return List.of(books);
  }

  @override
  Future<File?> coverFile(String id) async => null;

  @override
  Future<void> deleteBook(String id, {bool deleteOriginal = false}) async =>
      books.removeWhere((book) => book.id == id);
}

class _Harness {
  final user = _User()..copyToken = '10040';
  final library = _LocalLibrary();
  final manga = _MangaApi();
  late final comicRepo = _ComicRepo(user);
  late final novelApi = _NovelApi(user);
  late final novelRepo = _NovelRepo(novelApi);

  Future<void> pump(
    WidgetTester tester, {
    bool dark = false,
    bool ink = false,
    bool withRouter = false,
    bool waitForLoad = true,
    bool useStoredCache = false,
  }) async {
    final router = withRouter
        ? GoRouter(
            routes: [
              GoRoute(path: '/', builder: (_, _) => const BookshelfPage()),
              GoRoute(
                path: '/detail/:pathWord',
                name: AppRoutes.comicDetail,
                builder: (_, _) => const Scaffold(body: Text('详情目标')),
              ),
            ],
          )
        : null;
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      router?.dispose();
      novelRepo.dispose();
      user.dispose();
    });
    final theme = ThemeData(
      brightness: dark ? Brightness.dark : Brightness.light,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          userManagerProvider.overrideWithValue(user),
          epubLibraryProvider.overrideWithValue(library),
          apiClientProvider.overrideWithValue(_Client(manga)),
          if (!useStoredCache)
            comicBookshelfRepoProvider.overrideWithValue(comicRepo),
          novelApiProvider.overrideWithValue(novelApi),
          novelShelfRepoProvider.overrideWithValue(novelRepo),
        ],
        child: wrapWithApp(
          Theme(
            data: ink ? InkTheme.apply(theme) : theme,
            child: router == null
                ? const BookshelfPage()
                : Router.withConfig(config: router),
          ),
          wrapInScaffold: false,
        ),
      ),
    );
    if (waitForLoad) await settle(tester);
  }
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

Future<void> refresh(WidgetTester tester) async {
  final pending = tester
      .widget<RefreshIndicator>(find.byType(RefreshIndicator))
      .onRefresh();
  await settle(tester);
  await pending;
}

Finder _filterButton({Finder? scope}) => scope == null
    ? find.byType(BookshelfFilterButton)
    : find.descendant(of: scope, matching: find.byType(BookshelfFilterButton));

Future<void> _toggleFilter(
  WidgetTester tester,
  String label, {
  Finder? scope,
}) async {
  final item = find.widgetWithText(MenuItemButton, label);
  if (item.evaluate().isEmpty) {
    await tester.tap(_filterButton(scope: scope));
    await settle(tester);
  }
  await tester.tap(item);
  await settle(tester);
  await tester.tap(_filterButton(scope: scope));
  await settle(tester);
}

BookshelfItem _item(
  String name, {
  String latest = 'new',
  String? browse = 'old',
}) => BookshelfItem(
  comic: Comic(name: name, pathWord: name, cover: '', lastChapterId: latest),
  lastBrowseId: browse,
);

Future<void> _readChapter(
  WidgetTester tester,
  String name,
  String chapter, {
  String group = ReadingHistory.defaultGroup,
}) async {
  await tester.runAsync(() async {
    await ReadingHistory.save(
      pathWord: name,
      group: group,
      chapterUuid: chapter,
      chapterName: chapter,
    );
    await ReadingHistory.flush();
  });
  await settle(tester);
}

void main() {
  final defaultPrefsStore = SharedPreferencesStorePlatform.instance;
  setUpAll(installSearchImageCache);
  setUp(() async {
    await ReadingHistory.flush();
    SharedPreferences.setMockInitialValues({});
    setupSecureCredentialStoreForTest();
  });
  tearDown(() async {
    await ReadingHistory.flush();
    teardownSecureCredentialStoreForTest();
  });

  for (final ink in [false, true]) {
    testWidgets('${ink ? '漫绘' : '默认'}书架切换漫画和轻小说时封面、角标和书名对齐', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(375, 720);
      addTearDown(tester.view.reset);
      final h = _Harness();
      h.manga.total = 2;
      h.manga.pages[0] = [_item('更新漫画'), _item('待看漫画', browse: null)];
      h.novelRepo.total = 2;
      h.novelRepo.items = const [
        NovelShelfEntry(
          uuid: 1,
          book: NovelBook(
            pathWord: 'updated',
            name: '更新小说',
            lastChapterId: 'new',
            datetimeUpdated: '2099-01-01',
          ),
          lastBrowseId: 'old',
          lastBrowseName: '卷一',
        ),
        NovelShelfEntry(
          uuid: 2,
          book: NovelBook(
            pathWord: 'unread',
            name: '待看小说',
            lastChapterId: 'new',
          ),
        ),
      ];
      await h.pump(tester, ink: ink, dark: ink);
      final covers = find.byType(ComicCardSurface);
      final cover = tester.getRect(covers.first);
      final titleTop = tester.getTopLeft(find.text('更新漫画')).dy;
      final update = tester.getRect(find.byType(UpdateBadge));
      final unread = tester.getRect(find.byType(UnreadBadge));

      await tester.tap(find.text('轻小说'));
      await settle(tester);
      expect(covers, findsNWidgets(2));
      expect(tester.getRect(covers.first), cover);
      expect(tester.getSize(covers.last), cover.size);
      expect(tester.getRect(find.byType(UpdateBadge)), update);
      expect(tester.getRect(find.byType(UnreadBadge)), unread);
      expect(tester.getTopLeft(find.text('更新小说')).dy, titleTop);
      expect(tester.getTopLeft(find.text('待看小说')).dy, titleTop);
      expect(
        tester.getRect(find.text('刚刚')).left,
        tester.getRect(find.text('卷一')).right + 4,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('墨线书架切换章标和计数，漫画同序刷新，筛选与角标正常', (tester) async {
    final h = _Harness();
    h.manga.total = 2;
    h.manga.pages[0] = [_item('更新漫画'), _item('待看漫画', browse: null)];
    await h.pump(tester, ink: true);
    expect(find.widgetWithText(InkStamp, '漫画 (2)'), findsOneWidget);
    expect(find.byType(UpdateBadge), findsOneWidget);
    expect(find.byType(UnreadBadge), findsOneWidget);
    expect(find.byType(InkSortButton), findsOneWidget);
    final sketch = find.byType(InkIllustration);
    expect(tester.getSize(sketch).width, greaterThan(0));
    expect(
      tester.getRect(sketch).right,
      lessThanOrEqualTo(tester.getRect(find.byType(InkSortButton)).left),
    );

    final calls = h.manga.calls;
    await tester.tap(find.byType(InkSortButton));
    await settle(tester);
    expect(find.widgetWithText(InkHeading, '排序方式'), findsOneWidget);
    expect(find.text('按漫画最新章节的更新时间排序'), findsOneWidget);
    await tester.tap(find.text('作品更新时间'));
    await settle(tester);
    expect(find.byType(AppSheet), findsNothing);
    expect(h.manga.calls, calls + 1);

    await _toggleFilter(tester, '未读');
    expect(find.byType(UpdateBadge), findsNothing);
    expect(find.byType(UnreadBadge), findsOneWidget);
    await tester.tap(find.text('轻小说'));
    await settle(tester);
    expect(find.widgetWithText(InkStamp, '轻小说 (73)'), findsOneWidget);
    await tester.tap(find.text('本地'));
    await settle(tester);
    expect(find.widgetWithText(InkStamp, '本地'), findsOneWidget);
    await tester.tap(find.byType(Tab).first);
    await settle(tester);
    expect(find.byType(UnreadBadge), findsOneWidget);
    expect(find.byType(UpdateBadge), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('墨线深色窄屏漫画空架和筛选无匹配使用不同手绘，仅空架有刷新按钮', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 720);
    addTearDown(tester.view.reset);
    final h = _Harness();
    h.manga.total = 0;
    await h.pump(tester, ink: true, dark: true);
    Finder illustration(String state) => find.byWidgetPredicate(
      (widget) =>
          widget is InkIllustration && widget.slot == 'bookshelf.comic.$state',
    );
    expect(tester.getSize(illustration('empty')), const Size(96, 64));
    expect(find.text('书架空空如也'), findsOneWidget);
    expect(find.text('去找点好看的漫画吧'), findsOneWidget);
    await _toggleFilter(tester, '有更新');
    h.manga.total = 1;
    await tester.tap(find.byIcon(AppGlyph.refresh));
    await settle(tester);
    expect(tester.getSize(illustration('filtered')), const Size(80, 48));
    final filtered = find.widgetWithText(SliverFillRemaining, '没有漫画更新');
    expect(tester.widget<SliverFillRemaining>(filtered).hasScrollBody, isFalse);
    expect(find.text('刷新'), findsNothing);
    await _toggleFilter(tester, '有更新');
    expect(find.text('漫画0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('页面使用真实缓存按主账号和排序隔离，切回可离线命中', (tester) async {
    final h = _Harness();
    h.user.switchAccount('10020');
    h.manga.pages[0] = [_item('A更新顺序')];
    await h.pump(tester, useStoredCache: true);
    h.manga.pages[0] = [_item('A阅读顺序')];
    h.user.changeOrder(ApiOrdering.datetimeBrowse);
    await settle(tester);
    expect(find.text('A阅读顺序'), findsOneWidget);
    final repo = ComicBookshelfRepository(user: h.user, api: h.manga);
    expect((await repo.loadFromCache())?.items.single.comic.name, 'A阅读顺序');
    repo.ordering = ApiOrdering.datetimeUpdated;
    expect((await repo.loadFromCache())?.items.single.comic.name, 'A更新顺序');

    // 令牌字段没有变，仍应按稳定账号标识切换。
    h.manga.pages[0] = [_item('B阅读顺序')];
    h.user.copyToken = '10021';
    await settle(tester);
    expect(find.text('B阅读顺序'), findsOneWidget);
    expect(find.text('A阅读顺序'), findsNothing);
    h.user.copyToken = '10020';
    await settle(tester);
    expect(find.text('A阅读顺序'), findsOneWidget);
    expect(h.manga.calls, 3);
  });

  testWidgets('换号立即清空原列表和计数，新账号离线也不显示原收藏', (tester) async {
    final h = _Harness();
    h.manga.pages[0] = [_item('旧账号收藏')];
    await h.pump(tester);
    expect(find.text('旧账号收藏'), findsOneWidget);
    final request = h.manga.pending = Completer();
    h.user.switchAccount('10021');
    await tester.pump();
    await tester.pump();
    expect(find.text('旧账号收藏'), findsNothing);
    expect(find.text('漫画 (42)'), findsNothing);
    request.completeError(StateError('offline'));
    await settle(tester);
    expect(find.text('旧账号收藏'), findsNothing);
    expect(find.textContaining('offline'), findsOneWidget);
    expect(h.comicRepo.cached, isNull);
  });

  testWidgets('原账号的首屏缓存迟到，不覆盖新账号结果', (tester) async {
    final h = _Harness();
    final old = h.comicRepo.pending = Completer();
    await h.pump(tester, waitForLoad: false);
    h.comicRepo.pending = null;
    h.manga.pages[0] = [_item('新账号收藏')];
    h.user.switchAccount('10021');
    await settle(tester);
    old.complete(
      ComicBookshelfData(
        items: [_item('旧账号缓存')],
        total: 7,
        cacheTime: DateTime.now(),
      ),
    );
    await settle(tester);
    expect(find.text('旧账号缓存'), findsNothing);
    expect(find.text('新账号收藏'), findsOneWidget);
    expect(h.manga.calls, 1);
  });

  testWidgets('退出登录后未完成的手动刷新不能重新填入列表或写缓存', (tester) async {
    final h = _Harness();
    await h.pump(tester);
    final old = h.manga.pending = Completer();
    final loading = tester
        .widget<RefreshIndicator>(find.byType(RefreshIndicator))
        .onRefresh();
    h.user.copyToken = null;
    old.complete((list: [_item('退出前的收藏')], total: 3));
    await settle(tester);
    await loading;
    expect(find.text('退出前的收藏'), findsNothing);
    expect(find.text('漫画 (3)'), findsNothing);
    expect(h.comicRepo.cached, isNull);
  });

  for (final detail in [false, true]) {
    testWidgets('换号后忽略迟到的${detail ? '详情刷新' : '分页'}', (tester) async {
      final h = _Harness();
      await h.pump(tester, withRouter: detail);
      final old = h.manga.pending = Completer();
      if (detail) {
        await tester.tap(find.text('漫画0'));
        await settle(tester);
        GoRouter.of(tester.element(find.text('详情目标'))).pop();
        await settle(tester);
      } else {
        tester.widget<LoadMoreFooter>(find.byType(LoadMoreFooter)).onPressed();
      }
      expect(h.manga.calls, 2);
      h.manga.pending = null;
      h.manga.pages[0] = [_item('新账号收藏')];
      h.user.switchAccount('10021');
      await tester.pump();
      await tester.pump();
      old.complete((list: [_item('旧账号迟到')], total: 7));
      await settle(tester);
      expect(find.text('旧账号迟到'), findsNothing);
      expect(find.text('新账号收藏'), findsOneWidget);
      expect(find.text('漫画 (42)'), findsOneWidget);
      expect(h.comicRepo.cached?.items.single.comic.name, '新账号收藏');
    });
  }

  testWidgets('缓存书架跨分组按累计已读清除标签，其余使用远端兜底', (tester) async {
    await _readChapter(tester, '已读最新', 'new');
    await _readChapter(tester, '已读最新', 'old', group: 'extra');
    final h = _Harness();
    h.comicRepo.cached = ComicBookshelfData(
      items: [
        _item('已读最新'),
        _item('未读最新'),
        _item('远端已读', browse: 'new'),
        _item('没有浏览记录', browse: null),
      ],
      total: 4,
      cacheTime: DateTime.now(),
    );
    await h.pump(tester);
    expect(find.byType(UpdateBadge), findsOneWidget);
    expect(find.byType(UnreadBadge), findsOneWidget);
    expect(h.manga.calls, 0);
    expect(h.comicRepo.cached!.items.first.lastBrowseId, 'old');

    await _toggleFilter(tester, '有更新');
    expect(find.text('未读最新'), findsOneWidget);
    expect(find.text('已读最新'), findsNothing);
    expect(find.text('远端已读'), findsNothing);
    expect(find.text('没有浏览记录'), findsNothing);

    await _toggleFilter(tester, '未读');
    expect(find.text('未读最新'), findsOneWidget);
    expect(find.text('没有浏览记录'), findsOneWidget);
    expect(find.text('已读最新'), findsNothing);
    expect(find.text('远端已读'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('读过最新再回看不误标，清除记录恢复远端判定且不联网', (tester) async {
    final h = _Harness();
    h.manga.total = 1;
    h.manga.pages[0] = [_item('漫画')];
    await h.pump(tester);
    expect(find.byType(UpdateBadge), findsOneWidget);

    await _readChapter(tester, '漫画', 'new');
    expect(find.byType(UpdateBadge), findsNothing);
    await _readChapter(tester, '漫画', 'old');
    expect(find.byType(UpdateBadge), findsNothing);
    await _toggleFilter(tester, '有更新');
    expect(find.text('没有漫画更新'), findsOneWidget);

    await tester.runAsync(() => ReadingHistory.removeProgress('漫画'));
    await settle(tester);
    expect(find.byType(UpdateBadge), findsOneWidget);
    expect(find.text('漫画'), findsOneWidget);
    expect(h.manga.calls, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('分页也按本地已读纠正，真正新增最新章仍显示更新', (tester) async {
    await _readChapter(tester, '第二页', 'new');
    final h = _Harness();
    h.manga.total = 2;
    h.manga.pages[0] = [_item('第一页')];
    h.manga.pages[1] = [_item('第二页')];
    await h.pump(tester);
    tester.widget<LoadMoreFooter>(find.byType(LoadMoreFooter)).onPressed();
    await settle(tester);
    expect(find.byType(UpdateBadge), findsOneWidget);
    await _toggleFilter(tester, '有更新');
    expect(find.text('第二页'), findsNothing);

    h.manga.total = 1;
    h.manga.pages[0] = [_item('第二页', latest: 'newer')];
    await refresh(tester);
    expect(find.text('第二页'), findsOneWidget);
    expect(find.byType(UpdateBadge), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('详情返回后不把回看的续读位置或远端缓存改成最新章', (tester) async {
    final h = _Harness();
    h.manga.total = 1;
    h.manga.pages[0] = [_item('漫画', browse: 'server-old')];
    await h.pump(tester, withRouter: true);
    await tester.tap(find.text('漫画'));
    await settle(tester);
    expect(find.text('详情目标'), findsOneWidget);
    await _readChapter(tester, '漫画', 'new');
    await _readChapter(tester, '漫画', 'old');
    GoRouter.of(tester.element(find.text('详情目标'))).pop();
    await settle(tester);
    expect(find.byType(UpdateBadge), findsNothing);
    final record = await tester.runAsync(
      () => ReadingHistory.get('漫画', group: ReadingHistory.defaultGroup),
    );
    expect(record?.chapterUuid, 'old');
    expect(h.comicRepo.cached!.items.single.lastBrowseId, 'server-old');
    expect(tester.takeException(), isNull);
  });

  testWidgets('本地是独立书架标签，未登录或隐藏轻小说时也保留', (tester) async {
    tester.view.physicalSize = const Size(320, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final h = _Harness()..user.copyToken = null;
    await h.pump(tester);
    expect(find.byTooltip('本地书库'), findsNothing);
    expect(find.text('还没有导入 EPUB'), findsNothing);
    expect(find.text('本地 (0)'), findsNothing);
    // 进入书架即读出本地作品数，但不挂载未访问的本地网格。
    expect(h.library.calls, 1);

    await tester.tap(find.text('本地'));
    await settle(tester);
    expect(find.text('还没有导入 EPUB'), findsOneWidget);
    expect(find.text('导入 EPUB'), findsOneWidget);
    expect(h.library.calls, 1);

    await tester.tap(find.widgetWithText(Tab, '轻小说'));
    await settle(tester);
    expect(find.text('还没有导入 EPUB'), findsNothing);
    await tester.tap(find.text('本地'));
    await settle(tester);
    expect(find.text('还没有导入 EPUB'), findsOneWidget);
    expect(h.library.calls, 1);

    h.user
      ..showNovel = false
      ..copyToken = null;
    await settle(tester);
    expect(find.widgetWithText(Tab, '轻小说'), findsNothing);
    expect(
      find.byKey(const ValueKey('local_bookshelf_section_novel')),
      findsOneWidget,
    );
    expect(find.text('还没有导入 EPUB'), findsOneWidget);
    expect(h.library.calls, 1);
    expect(h.manga.calls, 0);
    expect(h.novelRepo.calls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('本地标签统计作品而非卷，并在批量删除后更新', (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final h = _Harness()..user.copyToken = null;
    h.library.books.addAll(const [
      EpubBook(id: 'one', title: '示例作品 8'),
      EpubBook(id: 'two', title: '示例作品 12'),
      EpubBook(id: 'three', title: '独立作品'),
    ]);
    await h.pump(tester);
    expect(find.text('本地 (2)'), findsOneWidget);
    expect(find.text('本地 (3)'), findsNothing);
    expect(find.text('独立作品'), findsNothing);
    await tester.tap(find.text('本地 (2)'));
    await settle(tester);
    expect(find.text('示例作品'), findsOneWidget);
    expect(find.text('2 卷'), findsNothing);
    expect(h.library.calls, 1);

    expect(find.text('多选'), findsNothing);
    final fab = find.widgetWithText(FloatingActionButton, '导入 EPUB');
    expect(fab.hitTestable(), findsOneWidget);
    final rect = tester.getRect(fab);
    expect(rect.right, closeTo(375 - 16, 1));
    expect(rect.bottom, closeTo(812 - 16, 1));
    await tester.longPress(find.text('示例作品'));
    await settle(tester);
    expect(fab, findsNothing);
    expect(find.text('已选 1 部'), findsOneWidget);
    await tester.tap(find.byTooltip('删除'));
    await settle(tester);
    await tester.tap(find.text('删除'));
    await settle(tester);
    expect(h.library.books.map((book) => book.id), ['three']);
    expect(find.text('本地 (1)'), findsOneWidget);
    expect(find.text('独立作品'), findsOneWidget);
    expect(find.text('2 卷'), findsNothing);
    expect(h.library.calls, 2);
  });

  testWidgets('本地书架滚动后仍可进入和退出多选', (tester) async {
    tester.view.physicalSize = const Size(375, 667);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final h = _Harness()..user.copyToken = null;
    for (var i = 0; i < 24; i++) {
      h.library.books.add(EpubBook(id: 'local-$i', title: '独立作品-$i'));
    }
    await h.pump(tester);
    await tester.tap(find.text('本地 (24)'));
    await settle(tester);

    final first = find.text('独立作品-0');
    final position = Scrollable.of(tester.element(first)).position;
    await tester.drag(first, const Offset(0, -480));
    await settle(tester);
    expect(position.pixels, greaterThan(0));
    expect(
      find.widgetWithText(FloatingActionButton, '导入 EPUB').hitTestable(),
      findsOneWidget,
    );
    final card = find.textContaining('独立作品-').hitTestable().first;
    await tester.longPress(card);
    await settle(tester);
    expect(find.text('已选 1 部'), findsOneWidget);
    await tester.tap(find.byTooltip('全选').hitTestable());
    await settle(tester);
    expect(find.text('已选 24 部'), findsOneWidget);
    await tester.tap(find.byTooltip('取消').hitTestable());
    await settle(tester);
    expect(find.text('已选 24 部'), findsNothing);
    expect(h.library.books, hasLength(24));
    expect(tester.takeException(), isNull);
  });

  testWidgets('未筛选显示总数，开启筛选显示筛出数/总数，保留懒加载', (tester) async {
    final h = _Harness();
    h.manga.pages[0] = [
      _item('有更新作品'),
      _item('未读作品', browse: null),
      _item('已追平作品', browse: 'new'),
    ];
    await h.pump(tester);
    expect(find.text('漫画 (42)'), findsOneWidget);
    expect(find.text('轻小说'), findsOneWidget);
    expect(h.novelRepo.calls, 0);

    await _toggleFilter(tester, '有更新');
    expect(find.text('漫画 (1/42)'), findsOneWidget);

    await _toggleFilter(tester, '未读');
    expect(find.text('漫画 (2/42)'), findsOneWidget);

    await _readChapter(tester, '有更新作品', 'new');
    expect(find.text('漫画 (1/42)'), findsOneWidget);

    await _toggleFilter(tester, '有更新');
    await _toggleFilter(tester, '未读');
    expect(find.text('漫画 (42)'), findsOneWidget);

    h.novelRepo.items = [
      ...h.novelRepo.items,
      const NovelShelfEntry(
        uuid: 2,
        book: NovelBook(pathWord: 'unread', name: '未读小说', lastChapterId: 'new'),
      ),
    ];
    await tester.tap(find.text('轻小说'));
    await settle(tester);
    expect(find.text('轻小说 (73)'), findsOneWidget);
    expect(find.text('漫画 (42)'), findsOneWidget);
    expect(h.novelRepo.calls, 1);

    final novel = find.byType(NovelBookshelfPage);
    await _toggleFilter(tester, '有更新', scope: novel);
    expect(find.text('轻小说 (0/73)'), findsOneWidget);
    await _toggleFilter(tester, '未读', scope: novel);
    expect(find.text('轻小说 (1/73)'), findsOneWidget);
    expect(find.text('未读小说'), findsOneWidget);

    await tester.tap(find.text('漫画 (42)'));
    await settle(tester);
    expect(h.manga.calls, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('空收藏不显示数量，刷新后同步新增及清空', (tester) async {
    final h = _Harness();
    h.manga.total = 0;
    h.novelRepo.total = 0;
    await h.pump(tester);
    expect(find.text('漫画'), findsOneWidget);
    expect(find.text('漫画 (0)'), findsNothing);

    h.manga.total = 9;
    await refresh(tester);
    expect(find.text('漫画 (9)'), findsOneWidget);
    h.manga.total = 0;
    await refresh(tester);
    expect(find.text('漫画'), findsOneWidget);
    // 顶部刷新提示与居中的轻小说标签重叠，等提示退出再点标签。
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);

    await tester.tap(find.text('轻小说'));
    await settle(tester);
    expect(find.text('轻小说 (0)'), findsNothing);
    h.novelRepo.total = 8;
    await refresh(tester);
    expect(find.text('轻小说 (8)'), findsOneWidget);
    h.novelRepo.total = 0;
    await refresh(tester);
    expect(find.text('轻小说'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('小说收藏失效通知更新标签，窄屏深色与横屏保持可用', (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final h = _Harness();
    h.manga.total = 12345;
    h.novelRepo.total = 23456;
    await h.pump(tester, dark: true);
    await tester.tap(find.text('轻小说'));
    await settle(tester);
    expect(find.text('漫画 (12345)'), findsOneWidget);
    expect(find.text('轻小说 (23456)'), findsOneWidget);

    tester.view.physicalSize = const Size(812, 375);
    await settle(tester);
    expect(tester.takeException(), isNull);

    h.novelRepo.total = 0;
    final pending = h.novelRepo.invalidateCache();
    await settle(tester);
    await pending;
    expect(find.text('轻小说'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('缓存总数回填标签，分页与退出登录同步更新', (tester) async {
    final h = _Harness();
    h.comicRepo.cached = ComicBookshelfData(
      items: [
        BookshelfItem(
          comic: Comic(name: '缓存漫画', pathWord: 'cached', cover: ''),
        ),
      ],
      total: 64,
      cacheTime: DateTime.now(),
    );
    await h.pump(tester);
    expect(find.text('漫画 (64)'), findsOneWidget);
    expect(h.manga.calls, 0);

    h.manga.total = 65;
    tester.widget<LoadMoreFooter>(find.byType(LoadMoreFooter)).onPressed();
    await settle(tester);
    expect(find.text('漫画 (65)'), findsOneWidget);

    await tester.tap(find.text('轻小说'));
    await settle(tester);
    h.novelRepo.total = 74;
    tester.widget<LoadMoreFooter>(find.byType(LoadMoreFooter)).onPressed();
    await settle(tester);
    expect(find.text('轻小说 (74)'), findsOneWidget);

    h.user.copyToken = null;
    await settle(tester);
    expect(find.text('漫画'), findsOneWidget);
    expect(find.text('轻小说'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('书架筛选偏好', () {
    const legacy = 'flutter.bookshelf_show_update_only';
    const update = 'flutter.local_bookshelf_show_update_only';
    const unread = 'flutter.local_bookshelf_show_unread';
    const novelUpdate = 'flutter.local_novel_bookshelf_show_update_only';
    const novelUnread = 'flutter.local_novel_bookshelf_show_unread';
    late AccountPreferencesPlatform platform;

    setUp(() {
      // 外层 setMockInitialValues 替换了平台实现，切回通道以观察实际写入。
      SharedPreferencesStorePlatform.instance = defaultPrefsStore;
      platform = AccountPreferencesPlatform()..install();
    });
    tearDown(() => platform.dispose());

    Iterable<(String, Object?)> writes() => platform.operations
        .where((op) => op.key.contains('bookshelf_show_'))
        .map((op) => (op.key, op.value));

    testWidgets('漫画先迁移再删旧键并补未读；保存首项返回 false 仍按序写完', (tester) async {
      platform.values[legacy] = true;
      final h = _Harness();
      await h.pump(tester);
      expect(writes(), [(update, true), (legacy, null), (unread, true)]);
      final filter = tester.widget<BookshelfFilterButton>(_filterButton());
      expect(filter.showUpdateOnly && filter.showUnread, isTrue);

      platform.operations.clear();
      platform.failKey = 'local_bookshelf_show_update_only';
      platform.failValue = false;
      filter.onUpdateOnlyChanged(false);
      filter.onUpdateOnlyChanged(false);
      await settle(tester);
      expect(writes(), [(update, false), (unread, true), (legacy, null)]);
      expect(
        tester.widget<BookshelfFilterButton>(_filterButton()).showUpdateOnly,
        isFalse,
      );
      expect(h.manga.calls, 1);

      await tester.pumpWidget(const SizedBox());
      SharedPreferences.resetStatic();
      platform.operations.clear();
      await _Harness().pump(tester);
      expect(
        tester.widget<BookshelfFilterButton>(_filterButton()).showUpdateOnly,
        isTrue,
      );
      expect(writes(), isEmpty);
    });

    testWidgets('漫画显式关闭优先于旧键，仅清理旧键，不补未读', (tester) async {
      platform.values.addAll({legacy: true, update: false});
      await _Harness().pump(tester);
      expect(writes(), [(legacy, null)]);
      final filter = tester.widget<BookshelfFilterButton>(_filterButton());
      expect(filter.showUpdateOnly || filter.showUnread, isFalse);
    });

    testWidgets('小说补未读未完成时抢先修改，迟到的迁移不覆盖选择也不清漫画旧键', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      platform.values.addAll({legacy: true, novelUpdate: true});
      SharedPreferences.resetStatic();
      final gate = Completer<void>();
      platform.beforeWrite = (key, _) async {
        if (key == novelUnread) {
          platform.beforeWrite = null;
          await gate.future;
        }
      };
      await tester.tap(find.text('轻小说'));
      await settle(tester);
      expect(writes(), [(novelUnread, true)]);
      final button = _filterButton(scope: find.byType(NovelBookshelfPage));
      final filter = tester.widget<BookshelfFilterButton>(button);
      expect(filter.showUpdateOnly || filter.showUnread, isFalse);
      filter.onUnreadChanged(true);
      filter.onUnreadChanged(true);
      await settle(tester);
      gate.complete();
      await settle(tester);
      expect(writes(), [
        (novelUnread, true),
        (novelUpdate, false),
        (novelUnread, true),
      ]);
      expect(platform.values[legacy], isTrue);
      final edited = tester.widget<BookshelfFilterButton>(button);
      expect(edited.showUpdateOnly, isFalse);
      expect(edited.showUnread, isTrue);
      expect(find.text('轻小说 (0/73)'), findsOneWidget);
      expect(h.novelRepo.calls, 1);
    });
  });

  testWidgets('未读筛选、角标转化、空状态文案及旧版自动双勾迁移', (tester) async {
    SharedPreferences.setMockInitialValues({
      'local_bookshelf_show_update_only': true,
    });
    final h = _Harness();
    h.manga.total = 2;
    h.manga.pages[0] = [
      _item('新收藏', browse: null),
      _item('已追平', browse: 'new'),
    ];
    await h.pump(tester);

    // 旧版开启过「有更新」时自动顺带勾上「未读」，新收藏不再被过滤掉。
    final filter = tester.widget<BookshelfFilterButton>(
      find.byType(BookshelfFilterButton),
    );
    expect(filter.showUpdateOnly, isTrue);
    expect(filter.showUnread, isTrue);
    expect(find.text('新收藏'), findsOneWidget);
    expect(find.text('已追平'), findsNothing);
    expect(find.byType(UnreadBadge), findsOneWidget);
    expect(find.byType(UpdateBadge), findsNothing);

    // 本机读过旧章后（云端仍无记录），从「未读」转为「有更新」。
    await _readChapter(tester, '新收藏', 'old');
    expect(find.byType(UnreadBadge), findsNothing);
    expect(find.byType(UpdateBadge), findsOneWidget);

    // 读完最新章后，双勾下显示组合空状态文案。
    await _readChapter(tester, '新收藏', 'new');
    expect(find.text('漫画 (0/2)'), findsOneWidget);
    expect(find.text('没有有更新或未读的漫画'), findsOneWidget);

    // 只保留「未读」时显示未读空状态文案。
    await _toggleFilter(tester, '有更新');
    expect(find.text('没有未读漫画'), findsOneWidget);

    // 切换为只勾「有更新」后重建页面，不会再次自动勾上「未读」。
    await _toggleFilter(tester, '未读');
    await _toggleFilter(tester, '有更新');
    expect(find.text('没有漫画更新'), findsOneWidget);

    final rebuilt = _Harness();
    rebuilt.manga.total = 1;
    rebuilt.manga.pages[0] = [_item('新收藏2', browse: null)];
    await rebuilt.pump(tester);
    final rebuiltFilter = tester.widget<BookshelfFilterButton>(
      find.byType(BookshelfFilterButton),
    );
    expect(rebuiltFilter.showUpdateOnly, isTrue);
    expect(rebuiltFilter.showUnread, isFalse);
    expect(find.text('没有漫画更新'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('筛选菜单勾选即时生效且保持打开', (tester) async {
    final h = _Harness();
    h.manga.pages[0] = [
      _item('有更新作品'),
      _item('未读作品', browse: null),
      _item('已追平作品', browse: 'new'),
    ];
    await h.pump(tester);
    await tester.tap(find.byType(BookshelfFilterButton));
    await settle(tester);
    expect(find.byType(MenuItemButton), findsNWidgets(3));
    expect(find.text('筛选'), findsNothing);

    Finder countText(String value) => find.descendant(
      of: find.byType(BookshelfFilterButton),
      matching: find.text(value),
    );

    await tester.tap(find.widgetWithText(MenuItemButton, '有更新'));
    await settle(tester);
    expect(find.byType(MenuItemButton), findsNWidgets(3));
    expect(countText('1'), findsOneWidget);
    expect(find.text('有更新作品'), findsOneWidget);
    expect(find.text('已追平作品'), findsNothing);

    await tester.tap(find.widgetWithText(MenuItemButton, '未读'));
    await settle(tester);
    expect(find.byType(MenuItemButton), findsNWidgets(3));
    expect(countText('2'), findsOneWidget);
    expect(find.text('未读作品'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('local_bookshelf_show_update_only'), isTrue);
    expect(prefs.getBool('local_bookshelf_show_unread'), isTrue);

    await tester.tap(find.byType(BookshelfFilterButton));
    await settle(tester);
    expect(find.byType(MenuItemButton), findsNothing);
  });

  testWidgets('刷新设置弹层修改页数、有效期与仅手动刷新', (tester) async {
    final h = _Harness();
    await h.pump(tester);
    await tester.tap(find.byType(BookshelfFilterButton));
    await settle(tester);
    await tester.tap(find.widgetWithText(MenuItemButton, '刷新设置'));
    await settle(tester);
    expect(find.text('仅手动刷新'), findsOneWidget);

    await tester.tap(find.text('3 页'));
    await settle(tester);
    expect(h.user.bookshelfRefreshPages, 3);

    await tester.enterText(find.byType(TextField), '90');
    await settle(tester);
    expect(h.user.bookshelfCacheTtlMinutes, 90);

    await tester.tap(find.text('小时'));
    await settle(tester);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '1.5',
    );
    await tester.enterText(find.byType(TextField), '2');
    await settle(tester);
    expect(h.user.bookshelfCacheTtlMinutes, 120);

    // 低于最小值的输入不落盘，失焦后恢复上一个有效值。
    await tester.enterText(find.byType(TextField), '0.1');
    await settle(tester);
    expect(h.user.bookshelfCacheTtlMinutes, 120);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '2',
    );

    await tester.tap(find.byType(SwitchListTile));
    await settle(tester);
    expect(h.user.bookshelfManualRefresh, isTrue);
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
  });

  testWidgets('刷新页数按页串行预取并在总数不足时停止', (tester) async {
    final h = _Harness();
    h.user.bookshelfRefreshPages = 3;
    h.manga.total = 30;
    h.manga.pages[0] = [for (var i = 0; i < 12; i++) _item('第一页$i')];
    h.manga.pages[12] = [for (var i = 0; i < 12; i++) _item('第二页$i')];
    h.manga.pages[24] = [for (var i = 0; i < 6; i++) _item('第三页$i')];
    await h.pump(tester);
    await tester.pump(const Duration(milliseconds: 350));
    await settle(tester);
    await tester.pump(const Duration(milliseconds: 350));
    await settle(tester);
    expect(h.manga.calls, 3);
    expect(h.manga.offsets, [0, 12, 24]);
    expect(find.byType(LoadMoreFooter), findsNothing);

    await tester.pumpWidget(const SizedBox());
    final small = _Harness();
    small.user.bookshelfRefreshPages = 3;
    small.manga.total = 12;
    small.manga.pages[0] = [for (var i = 0; i < 12; i++) _item('只有一页$i')];
    await small.pump(tester);
    await tester.pump(const Duration(milliseconds: 350));
    await settle(tester);
    expect(small.manga.calls, 1);
    expect(small.manga.offsets, [0]);
  });

  testWidgets('完整刷新缓存去重结果，详情返回按展示数刷新但缓存原始列表', (tester) async {
    final h = _Harness();
    h.manga.total = 5;
    h.manga.pages[0] = [_item('甲'), _item('乙'), _item('乙')];
    await h.pump(tester, withRouter: true);
    expect(h.comicRepo.cached!.items.map((e) => e.comic.name), ['甲', '乙']);
    expect(find.text('乙'), findsOneWidget);
    expect(find.text('加载更多（3/5）'), findsOneWidget);

    await tester.tap(find.text('甲'));
    await settle(tester);
    h.manga.pages[0] = [_item('丙'), _item('丙')];
    GoRouter.of(tester.element(find.text('详情目标'))).pop();
    await settle(tester);
    expect(h.manga.offsets, [0, 0]);
    expect(h.manga.limits.last, 2);
    expect(find.text('丙'), findsOneWidget);
    expect(h.comicRepo.cached!.items.map((e) => e.comic.name), ['丙', '丙']);
    expect(find.text('加载更多（2/5）'), findsOneWidget);
  });

  testWidgets('书架分页空页终止且去重不改变服务端偏移', (tester) async {
    final h = _Harness();
    h.manga.total = 4;
    h.manga.pages[0] = [_item('第一页')];
    h.manga.pages[1] = [_item('第一页'), _item('第二页')];
    h.manga.pages[3] = [];
    await h.pump(tester);

    tester.widget<LoadMoreFooter>(find.byType(LoadMoreFooter)).onPressed();
    await settle(tester);
    expect(h.manga.offsets, [0, 1]);
    expect(find.text('第一页'), findsOneWidget);
    expect(find.text('第二页'), findsOneWidget);

    tester.widget<LoadMoreFooter>(find.byType(LoadMoreFooter)).onPressed();
    await settle(tester);
    expect(h.manga.offsets, [0, 1, 3]);
    expect(find.byType(LoadMoreFooter), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('仅手动刷新跳过自动与详情返回刷新，只同步本地已读', (tester) async {
    final h = _Harness();
    h.user.bookshelfManualRefresh = true;
    h.comicRepo.cached = ComicBookshelfData(
      items: [_item('漫画', browse: 'server-old')],
      total: 1,
      cacheTime: DateTime.now().subtract(const Duration(minutes: 16)),
    );
    await h.pump(tester, withRouter: true);
    expect(h.manga.calls, 0);
    expect(find.text('漫画'), findsOneWidget);

    // 有效期降到 15 分钟后缓存已过期，但仅手动刷新不回前台联网。
    h.user.bookshelfCacheTtlMinutes = 15;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
    expect(h.manga.calls, 0);

    // 详情返回只同步本地已读，不联网刷新。
    await tester.tap(find.text('漫画'));
    await settle(tester);
    await _readChapter(tester, '漫画', 'new');
    GoRouter.of(tester.element(find.text('详情目标'))).pop();
    await settle(tester);
    expect(h.manga.calls, 0);
    expect(find.byType(UpdateBadge), findsNothing);

    // 手动刷新仍可用。
    await refresh(tester);
    expect(h.manga.calls, 1);
  });

  testWidgets('自定义缓存有效期决定缓存是否可用', (tester) async {
    final h = _Harness();
    h.user.bookshelfCacheTtlMinutes = 15;
    h.comicRepo.cached = ComicBookshelfData(
      items: [_item('旧缓存')],
      total: 1,
      cacheTime: DateTime.now().subtract(const Duration(minutes: 16)),
    );
    h.manga.total = 1;
    h.manga.pages[0] = [_item('新数据')];
    await h.pump(tester);
    expect(h.manga.calls, 1);
    expect(find.text('新数据'), findsOneWidget);
    expect(find.text('旧缓存'), findsNothing);
  });
}
