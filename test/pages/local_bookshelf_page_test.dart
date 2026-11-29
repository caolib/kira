import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kira/models/comic.dart' hide Theme;
import 'package:kira/models/novel.dart';
import 'package:kira/models/novel_volume_snapshot.dart';
import 'package:kira/pages/bookshelf_page.dart';
import 'package:kira/pages/epub_library_page.dart';
import 'package:kira/pages/local_bookshelf_page.dart';
import 'package:kira/pages/local_comics_page.dart';
import 'package:kira/pages/local_novels_page.dart';
import 'package:kira/providers/app_providers.dart';
import 'package:kira/providers/epub_providers.dart';
import 'package:kira/providers/local_bookshelf_providers.dart';
import 'package:kira/providers/novel_providers.dart';
import 'package:kira/repositories/epub_library.dart';
import 'package:kira/routing/app_router.dart';
import 'package:kira/utils/download_manager.dart';
import 'package:kira/utils/local_bookshelf_state.dart';
import 'package:kira/utils/novel_download_manager.dart';
import 'package:kira/utils/novel_download_store.dart';
import 'package:kira/widgets/local_content_list_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../novel_api_test.dart' show NovelTestUser;
import '../test_helpers.dart';

class _User extends NovelTestUser {
  @override
  bool showNovel = true;

  @override
  bool get isLoggedIn => false;

  @override
  bool get isCopyLoggedIn => false;
}

class _LinkSupport extends EpubLinkedSourceAccess {
  const _LinkSupport();

  @override
  bool get supported => true;

  @override
  Future<List<EpubFileSelection>> pick(String title) async => const [
    (name: '已选文件.epub', path: '已选文件.epub', ticket: null),
  ];
}

class _Epubs extends EpubLibrary {
  _Epubs() : super(linkedSources: const _LinkSupport());

  final books = [
    EpubBook(id: 'epub-${'1' * 64}', title: '同名作品 1'),
    EpubBook(id: 'epub-${'2' * 64}', title: '同名作品 2'),
  ];

  @override
  Future<List<EpubBook>> listBooks() async => List.of(books);

  @override
  Future<File?> coverFile(String id) async => null;
}

class _FailingState extends LocalBookshelfState {
  bool fail = true;

  @override
  Future<void> saveCollapsed(Set<LocalBookshelfSection> collapsed) {
    if (fail) throw StateError('磁盘写入失败');
    return super.saveCollapsed(collapsed);
  }
}

class _PendingState extends LocalBookshelfState {
  late Completer<void> pendingWrite;

  @override
  Future<void> saveCollapsed(Set<LocalBookshelfSection> collapsed) async {
    pendingWrite = Completer<void>();
    await pendingWrite.future;
    await super.saveCollapsed(collapsed);
  }
}

class _Fixture {
  _Fixture(this.root);

  final Directory root;
  final epubs = _Epubs();
  late final comicRoot = Directory('${root.path}/comics');
  late final novelRoot = Directory('${root.path}/novels');
  late final comics = DownloadManager.forTesting(rootDirectory: comicRoot);
  late final store = NovelDownloadStore.forTesting(rootDirectory: novelRoot);
  late final novels = NovelDownloadManager.forTesting(
    store: store,
    snapshotLoader: (path, id, {required cancelToken}) async =>
        throw StateError('unexpected network request'),
    imageLoader: (url, {required cancelToken}) async =>
        throw StateError('unexpected image request'),
    identityProvider: () => const NovelDownloadIdentity(host: 'copy.invalid'),
    protectedRoots: () async => [],
    defaultRoot: () async => novelRoot.path,
  );

  Future<void> seed(WidgetTester tester) async {
    addTearDown(() {
      comics.dispose();
      novels.dispose();
    });
    await tester.runAsync(() async {
      await comicRoot.create(recursive: true);
      await File('${comicRoot.path}/manifest.json').writeAsString(
        jsonEncode({
          'version': 1,
          'comics': {
            'comic': {
              for (final id in ['one', 'two'])
                id: DownloadedChapterSummary(
                  chapterUuid: id,
                  chapterName: id,
                  pageCount: 1,
                  savedAt: DateTime.utc(2026, 11),
                ).toJson(),
            },
          },
        }),
      );
      final directory = Directory('${comicRoot.path}/comic');
      await directory.create();
      await File('${directory.path}/comic.json').writeAsString(
        jsonEncode(
          LocalComicInfo(
            comic: Comic(name: '同名作品', pathWord: 'comic', cover: ''),
            coverPath: null,
            updatedAt: DateTime.utc(2026, 11),
          ).toJson(),
        ),
      );
      await comics.init();
      await store.init();
      const book = NovelBook(pathWord: 'book', name: '同名作品');
      const volumes = [
        NovelVolume(id: 'v1', name: '第一卷', bookPathWord: 'book'),
        NovelVolume(id: 'v2', name: '第二卷', bookPathWord: 'book'),
        NovelVolume(id: 'v3', name: '未下载卷', bookPathWord: 'book'),
      ];
      for (final volume in volumes.take(2)) {
        await store.saveSnapshot(
          book: book,
          volumes: volumes,
          snapshot: NovelVolumeSnapshot(
            detail: NovelVolumeDetail(
              book: book,
              volume: NovelVolume(
                id: volume.id,
                name: volume.name,
                bookPathWord: 'book',
                txtAddr: 'https://cdn.invalid/${volume.id}.txt',
                txtEncoding: 'utf-8',
                contents: const [
                  NovelContentEntry(name: '正文', contentType: 1, endLines: 4),
                ],
              ),
            ),
            text: '\n${volume.name}正文\n\n结尾\n',
          ),
        );
      }
      await novels.init();
    });
  }
}

Future<GoRouter> _pump(
  WidgetTester tester,
  _Fixture fixture, {
  bool showNovel = true,
  String? downloadPanel,
  bool dark = false,
  double textScale = 1,
  bool reducedMotion = false,
  LocalBookshelfState? localState,
}) async {
  final user = _User()..showNovel = showNovel;
  Widget bookshelf() => const BookshelfPage(initialTab: BookshelfTab.local);
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => downloadPanel == null
            ? bookshelf()
            : Scaffold(
                body: Row(
                  children: [
                    Expanded(child: bookshelf()),
                    Expanded(
                      child: HeroMode(
                        enabled: false,
                        child: KeyedSubtree(
                          key: const ValueKey('download_source_panel'),
                          child: downloadPanel == 'comic'
                              ? LocalComicsPage(
                                  embedded: true,
                                  downloads: fixture.comics,
                                )
                              : const LocalNovelsPage(embedded: true),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
      ),
      for (final (name, path) in [
        (AppRoutes.localComicDetail, '/local-comic/:pathWord'),
        (AppRoutes.localNovelDetail, '/local-novel/:pathWord'),
        (AppRoutes.epubSeries, '/epub/:bookId'),
      ])
        GoRoute(
          name: name,
          path: path,
          builder: (_, state) => Scaffold(
            body: Text('$name:${state.pathParameters.values.single}'),
          ),
        ),
    ],
  );
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    router.dispose();
    user.dispose();
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        userManagerProvider.overrideWithValue(user),
        comicDownloadManagerProvider.overrideWithValue(fixture.comics),
        novelDownloadManagerProvider.overrideWithValue(fixture.novels),
        epubLibraryProvider.overrideWithValue(fixture.epubs),
        if (localState != null)
          localBookshelfStateProvider.overrideWithValue(localState),
      ],
      child: wrapWithApp(
        Router.withConfig(config: router),
        wrapInScaffold: false,
        theme: dark ? ThemeData.dark() : null,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: reducedMotion,
          ),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

Finder _header(String label) => find.byKey(
  ValueKey(
    'local_bookshelf_section_${switch (label) {
      '漫画' => 'comic',
      '轻小说' => 'novel',
      _ => 'imported',
    }}',
  ),
);

bool _expanded(WidgetTester tester, String label) =>
    tester.widget<Semantics>(_header(label)).properties.expanded == true;

Future<void> _toggle(WidgetTester tester, String label) async {
  final header = _header(label);
  await tester.ensureVisible(header);
  await tester.pumpAndSettle();
  await tester.tap(header);
  await tester.pumpAndSettle();
}

Future<void> _openSection(WidgetTester tester, String label) async {
  if (!_expanded(tester, label)) await _toggle(tester, label);
}

Finder _source(Type type, {bool skipOffstage = true}) => find.descendant(
  of: find.byType(LocalBookshelfPage),
  matching: type == EpubLibraryPage
      ? find.byKey(
          const ValueKey('local_bookshelf_imported_content'),
          skipOffstage: skipOffstage,
        )
      : find.byType(type, skipOffstage: skipOffstage),
  skipOffstage: skipOffstage,
);

Finder _book(Type type) =>
    find.descendant(of: _source(type), matching: find.text('同名作品'));

Future<void> _tapBook(WidgetTester tester, Type type) async {
  final book = _book(type);
  await tester.ensureVisible(book);
  await tester.pumpAndSettle();
  await tester.tap(book);
  await tester.pumpAndSettle();
}

void main() {
  late Directory root;
  setUp(() async {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({});
    root = await Directory.systemTemp.createTemp('local-bookshelf-');
  });
  tearDown(() async {
    teardownSecureCredentialStoreForTest();
    await root.delete(recursive: true);
  });

  testWidgets('三类来源可独立展开，共用滚动区域，不显示下载位置并沿用原详情', (tester) async {
    final fixture = _Fixture(root);
    await fixture.seed(tester);
    final router = await _pump(tester, fixture);
    expect(find.text('本地 (3)'), findsOneWidget);
    expect(find.text('本地导入'), findsOneWidget);
    expect(find.byType(FilterChip), findsNothing);
    await _openSection(tester, '漫画');
    expect(find.text('已下载 2 章'), findsOneWidget);
    await _tapBook(tester, LocalComicsPage);
    expect(find.text('${AppRoutes.localComicDetail}:comic'), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    await _openSection(tester, '轻小说');
    expect(find.text('已下载 2 卷'), findsOneWidget);
    expect(find.text('未下载卷'), findsNothing);
    await _tapBook(tester, LocalNovelsPage);
    expect(find.text('${AppRoutes.localNovelDetail}:book'), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    // Earlier headers may be outside the sliver cache after opening a later
    // card. Scroll back before inspecting their rendered semantics.
    final scrollable = find.descendant(
      of: find.byType(LocalBookshelfPage),
      matching: find.byType(Scrollable),
    );
    tester.state<ScrollableState>(scrollable).position.jumpTo(0);
    await tester.pumpAndSettle();
    expect(_expanded(tester, '漫画'), isTrue);
    expect(_expanded(tester, '轻小说'), isTrue);
    expect(scrollable, findsOneWidget);
    expect(find.text('打开下载位置'), findsNothing);
    final position = tester.state<ScrollableState>(scrollable).position;
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(_expanded(tester, '本地导入'), isTrue);
    expect(find.text('打开下载位置'), findsNothing);
    await _tapBook(tester, EpubLibraryPage);
    expect(
      find.text('${AppRoutes.epubSeries}:${fixture.epubs.books.first.id}'),
      findsOneWidget,
    );
    expect(fixture.comics.localComicCount, 1);
    expect(fixture.novels.localNovels, hasLength(1));
  });

  testWidgets('隐藏在线轻小说仍可展开下载小说，窄屏大字与减少动画、横屏不溢出', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 812);
    addTearDown(tester.view.reset);
    final fixture = _Fixture(root);
    await fixture.seed(tester);
    await _pump(
      tester,
      fixture,
      showNovel: false,
      dark: true,
      textScale: 2,
      reducedMotion: true,
    );
    expect(find.widgetWithText(Tab, '轻小说'), findsNothing);
    await _openSection(tester, '漫画');
    await _openSection(tester, '轻小说');
    expect(find.text('已下载 2 卷'), findsOneWidget);
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(840, 420);
    await tester.pumpAndSettle();
    expect(find.byType(LocalBookshelfPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('各区块折叠互不影响，重建页面仍恢复本机状态', (tester) async {
    final fixture = _Fixture(root);
    await fixture.seed(tester);
    await _pump(tester, fixture);
    await _openSection(tester, '漫画');
    await _toggle(tester, '本地导入');
    expect(_expanded(tester, '漫画'), isTrue);
    expect(_expanded(tester, '轻小说'), isFalse);
    expect(_expanded(tester, '本地导入'), isFalse);
    await tester.pumpWidget(const SizedBox());
    await _pump(tester, fixture);
    expect(_expanded(tester, '漫画'), isTrue);
    expect(_expanded(tester, '轻小说'), isFalse);
    expect(_expanded(tester, '本地导入'), isFalse);
    expect(_book(LocalComicsPage), findsOneWidget);
    expect(_source(LocalNovelsPage), findsNothing);
    expect(_source(EpubLibraryPage), findsNothing);
    final fab = find.widgetWithText(FloatingActionButton, '导入 EPUB');
    await tester.tap(fab);
    await tester.pumpAndSettle();
    expect(find.text('导入方式'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_expanded(tester, '本地导入'), isFalse);
    await _openSection(tester, '本地导入');
    expect(_book(EpubLibraryPage), findsOneWidget);
  });

  testWidgets('收起和展开期间等待写入，分区标题不缩高或上下跳动', (tester) async {
    final fixture = _Fixture(root);
    await fixture.seed(tester);
    final state = _PendingState();
    await _pump(tester, fixture, localState: state);
    final headers = ['漫画', '轻小说', '本地导入'].map(_header).toList();
    List<Rect> headerRects() => headers.map(tester.getRect).toList();
    final original = headerRects();

    for (final expanded in [false, true]) {
      await tester.tap(headers.last);
      await tester.pump();
      expect(_expanded(tester, '本地导入'), expanded);
      expect(headerRects(), original);
      for (final header in headers) {
        expect(tester.widget<Semantics>(header).properties.enabled, isFalse);
      }
      await tester.pump(const Duration(milliseconds: 80));
      expect(headerRects(), original);

      state.pendingWrite.complete();
      await tester.pumpAndSettle();
      expect(headerRects(), original);
    }
  });

  testWidgets('收起导入区保留多选，不显示隐藏操作也不拦截返回', (tester) async {
    final fixture = _Fixture(root);
    await fixture.seed(tester);
    await _pump(tester, fixture);
    expect(find.text('多选'), findsNothing);
    await tester.longPress(_book(EpubLibraryPage));
    await tester.pumpAndSettle();
    expect(find.text('已选 1 部').hitTestable(), findsOneWidget);
    await _toggle(tester, '本地导入');
    expect(find.text('已选 1 部').hitTestable(), findsNothing);
    final pop = tester.widget<PopScope<Object?>>(
      find.descendant(
        of: _source(EpubLibraryPage, skipOffstage: false),
        matching: find.byType(PopScope<Object?>, skipOffstage: false),
        skipOffstage: false,
      ),
    );
    expect(pop.canPop, isTrue);
    await _openSection(tester, '本地导入');
    expect(find.text('已选 1 部').hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('取消'));
    await tester.pumpAndSettle();
    expect(find.text('已选 1 部'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('折叠写入失败显示真实原因并还原界面，随后可以重试', (tester) async {
    final fixture = _Fixture(root);
    await fixture.seed(tester);
    final state = _FailingState();
    await _pump(tester, fixture, localState: state);
    await _toggle(tester, '漫画');
    expect(_expanded(tester, '漫画'), isFalse);
    expect(find.textContaining('磁盘写入失败'), findsOneWidget);
    state.fail = false;
    await _openSection(tester, '漫画');
    expect(_expanded(tester, '漫画'), isTrue);
    expect(await LocalBookshelfState().readCollapsed(), {
      LocalBookshelfSection.novel,
    });
    expect(tester.takeException(), isNull);
  });

  for (final (source, label) in [('comic', '漫画'), ('novel', '轻小说')]) {
    testWidgets('$label复用下载列表，任一入口删除同步另一个入口与总数', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1000, 720);
      addTearDown(tester.view.reset);
      final fixture = _Fixture(root);
      await fixture.seed(tester);
      await _pump(tester, fixture, downloadPanel: source);
      await _openSection(tester, label);
      final sourceType = source == 'comic' ? LocalComicsPage : LocalNovelsPage;
      expect(_book(sourceType), findsOneWidget);
      final existingList = tester.widget<LocalContentListPage>(
        find.descendant(
          of: find.byKey(const ValueKey('download_source_panel')),
          matching: find.byType(LocalContentListPage),
        ),
      );
      await tester.runAsync(
        () => existingList.deleteLocalItems({
          source == 'comic' ? 'comic' : 'book',
        }),
      );
      await tester.pumpAndSettle();
      expect(_book(sourceType), findsNothing);
      expect(_book(EpubLibraryPage), findsOneWidget);
      expect(find.text('本地 (2)'), findsOneWidget);
      expect(fixture.epubs.books, hasLength(2));
      expect(
        source == 'comic'
            ? fixture.novels.localNovels.length
            : fixture.comics.localComicCount,
        1,
      );
    });
  }
}
