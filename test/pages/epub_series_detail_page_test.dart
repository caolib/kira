import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kira/models/novel.dart';
import 'package:kira/models/novel_reader_rich.dart';
import 'package:kira/models/novel_reading_progress.dart';
import 'package:kira/models/reader_settings.dart';
import 'package:kira/pages/comic_detail_page.dart' show ChapterCard;
import 'package:kira/pages/epub_series_detail_page.dart';
import 'package:kira/providers/epub_providers.dart';
import 'package:kira/providers/novel_providers.dart';
import 'package:kira/repositories/epub_grouping_store.dart';
import 'package:kira/repositories/epub_library.dart';
import 'package:kira/routing/app_router.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/utils/novel_bookmark_store.dart';
import 'package:kira/utils/novel_reading_store.dart';
import 'package:kira/widgets/app_loading_indicator.dart';
import 'package:kira/widgets/book_brief.dart';
import 'package:kira/widgets/comic_info_chips.dart';
import 'package:kira/widgets/epub_cover.dart';
import 'package:kira/widgets/local_novel_detail_layout.dart';
import 'package:kira/widgets/novel_volume_catalog.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

final _first = EpubBook(id: 'epub-${'1' * 64}', title: '示例作品 2');
final _second = EpubBook(
  id: 'epub-${'2' * 64}',
  title: '示例作品 10',
  author: '作者甲',
);
final _special = EpubBook(id: 'epub-${'a' * 64}', title: '示例作品 SS');

class _Library extends EpubLibrary {
  _Library(this.books);

  final List<EpubBook> books;
  final deleted = <String>[];
  final deleteOriginals = <String, bool>{};
  final deleteFailures = <String>{};
  final details = <String, NovelVolumeDetail>{};
  final detailCalls = <String>[];
  final detailGates = <String, Completer<void>>{};
  final detailErrors = <String, Object>{};
  final imageCalls = <(String, String, String)>[];
  int contentCalls = 0;

  @override
  Future<List<EpubBook>> listBooks() async => List.of(books);

  @override
  Future<File?> coverFile(String id) async => null;

  @override
  Future<void> deleteBook(String id, {bool deleteOriginal = false}) async {
    if (deleteFailures.contains(id)) throw const EpubException(EpubError.io);
    deleted.add(id);
    deleteOriginals[id] = deleteOriginal;
    books.removeWhere((book) => book.id == id);
  }
}

class _RetryLibrary extends _Library {
  _RetryLibrary() : super([_first]);

  final retry = Completer<void>();
  int listCalls = 0;

  @override
  Future<List<EpubBook>> listBooks() async {
    listCalls++;
    if (listCalls == 1) throw const EpubException(EpubError.io);
    await retry.future;
    return super.listBooks();
  }
}

class _Source extends EpubNovelReaderSource {
  const _Source(this.local) : super(local);

  final _Library local;

  @override
  Future<NovelVolumeDetail> loadVolumeDetail(
    String pathWord,
    String volumeId,
  ) async {
    expect(volumeId, EpubLibrary.volumeId);
    local.detailCalls.add(pathWord);
    if (local.detailGates[pathWord] case final gate?) await gate.future;
    if (local.detailErrors[pathWord] case final error?) throw error;
    return local.details[pathWord] ??
        _catalogDetail(local.books.singleWhere((book) => book.id == pathWord));
  }

  @override
  Future<NovelVolumeContent?> loadContent(
    String pathWord,
    String volumeId, {
    bool refresh = false,
    bool cachedOnly = false,
  }) async {
    local.contentCalls++;
    throw StateError('详情目录不应读取正文');
  }

  @override
  Future<List<int>> loadImageBytes(
    String pathWord,
    String volumeId,
    String url,
  ) async {
    local.imageCalls.add((pathWord, volumeId, url));
    return [1, 2, 3];
  }
}

class _Bookmarks extends NovelBookmarkStore {
  _Bookmarks() : super.forTesting(prefs: SharedPreferences.getInstance());

  Completer<void>? addGate;
  Object? addError;
  int addCalls = 0;

  @override
  Future<void> addGroups(Iterable<NovelBookmarkGroup> entries) async {
    addCalls++;
    if (addGate case final gate?) await gate.future;
    if (addError case final error?) throw error;
    await super.addGroups(entries);
  }
}

NovelReadingProgress _bookmarkPosition(EpubBook book) => NovelReadingProgress(
  pathWord: book.id,
  name: book.title,
  cover: '',
  volumeId: EpubLibrary.volumeId,
  volumeName: book.title,
  chapterName: '第一章',
  updatedAt: DateTime.utc(2026, 11),
);

Future<void> _saveProgress(
  EpubBook book,
  int day,
  double progress, {
  String chapterName = '第一章',
  int entryIndex = 0,
  int paragraphIndex = 0,
}) => NovelReadingStore().saveProgress(
  NovelReadingProgress(
    pathWord: book.id,
    name: book.title,
    cover: '',
    volumeId: EpubLibrary.volumeId,
    volumeName: book.title,
    chapterName: chapterName,
    updatedAt: DateTime.utc(2026, 11, day),
    progress: progress,
    entryIndex: entryIndex,
    paragraphIndex: paragraphIndex,
  ),
);

NovelVolumeDetail _historyIndex(EpubBook book) => NovelVolumeDetail(
  book: NovelBook(pathWord: book.id, name: book.title),
  volume: NovelVolume(
    id: EpubLibrary.volumeId,
    name: book.title,
    contents: [NovelContentEntry(name: book.title, contentType: 1)],
  ),
  toc: [
    NovelReaderTocItem(
      title: book.title,
      target: const NovelReaderTarget(entryIndex: 0),
    ),
    const NovelReaderTocItem(
      title: '第一章',
      target: NovelReaderTarget(entryIndex: 0, paragraphIndex: 2),
    ),
    NovelReaderTocItem(
      title: '${book.title}：第二章',
      depth: 1,
      target: const NovelReaderTarget(entryIndex: 0, paragraphIndex: 10),
    ),
  ],
);

NovelVolumeDetail _catalogDetail(EpubBook book) => NovelVolumeDetail(
  book: NovelBook(pathWord: book.id, name: book.title),
  volume: NovelVolume(
    id: EpubLibrary.volumeId,
    name: book.title,
    contents: const [
      NovelContentEntry(name: '封面', contentType: 2, content: 'image-0001.png'),
      NovelContentEntry(name: '第一章', contentType: 1),
      NovelContentEntry(name: '插图', contentType: 2, content: 'image-0002.png'),
      NovelContentEntry(name: '第二章', contentType: 1),
    ],
  ),
  toc: const [
    NovelReaderTocItem(title: '第一章', target: NovelReaderTarget(entryIndex: 1)),
    NovelReaderTocItem(
      title: '第一章第二节',
      depth: 1,
      target: NovelReaderTarget(entryIndex: 1, paragraphIndex: 3),
    ),
    NovelReaderTocItem(title: '第二章', target: NovelReaderTarget(entryIndex: 3)),
  ],
);

GoRouter _router({bool direct = false, ValueChanged<GoRouterState>? onRead}) =>
    GoRouter(
      initialLocation: direct ? '/epub-series/${_first.id}' : '/',
      routes: [
        GoRoute(
          path: '/',
          name: AppRoutes.bookshelf,
          builder: (context, state) => Scaffold(
            body: state.uri.queryParameters['type'] == 'local'
                ? const Text('书架本地页')
                : TextButton(
                    onPressed: () => context.pushNamed(
                      AppRoutes.epubSeries,
                      pathParameters: {'bookId': _first.id},
                    ),
                    child: const Text('打开作品'),
                  ),
          ),
        ),
        GoRoute(
          path: '/epub-series/:bookId',
          name: AppRoutes.epubSeries,
          builder: (_, state) =>
              EpubSeriesDetailPage(bookId: state.pathParameters['bookId']!),
        ),
        GoRoute(
          path: '/novel-reader/:pathWord/:volumeId',
          name: AppRoutes.novelReader,
          builder: (_, state) {
            onRead?.call(state);
            return const Scaffold(body: Text('阅读页'));
          },
        ),
      ],
    );

Future<void> _pump(
  WidgetTester tester,
  GoRouter router,
  _Library library, {
  bool dark = false,
  double textScale = 1,
  bool reducedMotion = false,
  Locale locale = const Locale('zh'),
  Map<String, NovelVolumeDetail> historyIndexes = const {},
  NovelBookmarkStore? bookmarks,
  bool listLayout = false,
  bool autoLocate = false,
}) async {
  await ReaderSettings().setNovelDetailListLayout(listLayout);
  await ReaderSettings().setNovelAutoLocateLastReadChapter(autoLocate);
  final bookmarkStore =
      bookmarks ??
      NovelBookmarkStore.forTesting(prefs: SharedPreferences.getInstance());
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    router.dispose();
    await bookmarkStore.flush();
    bookmarkStore.dispose();
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        epubLibraryProvider.overrideWithValue(library),
        epubReaderSourceProvider.overrideWithValue(_Source(library)),
        novelBookmarkStoreProvider.overrideWithValue(bookmarkStore),
        epubHistoryIndexProvider.overrideWith(
          (ref, id) async => historyIndexes[id],
        ),
      ],
      child: wrapWithApp(
        Router.withConfig(config: router),
        wrapInScaffold: false,
        theme: dark ? ThemeData.dark() : null,
        locale: locale,
        builder: textScale == 1 && !reducedMotion
            ? null
            : (context, child) => MediaQuery(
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
}

Finder _card(EpubBook book) => find.byKey(ValueKey(book.id));

Finder _volumeRow(EpubBook book) =>
    find.byKey(ValueKey('novel-volume-${book.id}'));

Finder _chapter(EpubBook book, int entryIndex, [int paragraphIndex = 0]) => find
    .byKey(ValueKey('novel-chapter-${book.id}-$entryIndex-$paragraphIndex'));

Finder _selectedRow(Finder row) => find.ancestor(
  of: row,
  matching: find.byWidgetPredicate(
    (widget) => widget is Semantics && widget.properties.selected == true,
  ),
);

NovelVolumeCatalog _catalog(WidgetTester tester) =>
    tester.widget<NovelVolumeCatalog>(find.byType(NovelVolumeCatalog));

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder get _bookmarkButton =>
    find.byKey(const ValueKey('epub_series_bookmark'));

Future<void> _confirmDeletion(WidgetTester tester) async {
  await tester.tap(find.byTooltip('删除'));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(TextButton, '删除'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() async {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({});
    ReaderSettings().resetPrefsCache();
    await ReaderSettings().initFromPrefs(await SharedPreferences.getInstance());
  });
  tearDown(teardownSecureCredentialStoreForTest);

  testWidgets('卷组加载失败保留书库标题，重试期间只显示加载状态，成功后进入详情', (tester) async {
    final library = _RetryLibrary();
    await _pump(tester, _router(direct: true), library, reducedMotion: true);
    expect(library.listCalls, 1);
    expect(find.widgetWithText(AppBar, '本地书库'), findsOneWidget);
    expect(find.text('无法读取或写入本地书籍文件。'), findsOneWidget);
    expect(_bookmarkButton, findsNothing);

    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(library.listCalls, 2);
    expect(find.widgetWithText(AppBar, '本地书库'), findsOneWidget);
    expect(find.byType(AppLoadingIndicator), findsOneWidget);
    expect(find.text('重试'), findsNothing);
    expect(find.byType(NovelVolumeCatalog), findsNothing);

    library.retry.complete();
    await tester.pumpAndSettle();
    expect(library.listCalls, 2);
    expect(find.widgetWithText(AppBar, _first.title), findsOneWidget);
    expect(_bookmarkButton, findsOneWidget);
    expect(_card(_first), findsOneWidget);
  });

  testWidgets('列表卷行只展开目录，多卷可同时展开且只读取本地目录', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(375, 1000);
    addTearDown(tester.view.reset);
    final library = _Library([_second, _first]);
    GoRouterState? reader;
    final router = _router(direct: true, onRead: (state) => reader = state);
    await _pump(tester, router, library, listLayout: true);
    expect(find.byType(ChapterCard), findsNothing);
    expect(library.detailCalls, isEmpty);
    expect(_catalog(tester).onVolumeTap, isNull);

    await _tapVisible(tester, _volumeRow(_first));
    expect(reader, isNull);
    expect(router.state.uri.path, '/epub-series/${_first.id}');
    expect(library.detailCalls, [_first.id]);
    expect(_chapter(_first, 1), findsOneWidget);
    expect(_chapter(_first, 1, 3), findsOneWidget);
    await _tapVisible(tester, _volumeRow(_second));
    expect(_chapter(_first, 1), findsOneWidget);
    expect(_chapter(_second, 3), findsOneWidget);
    expect(library.detailCalls, [_first.id, _second.id]);
    expect(library.contentCalls, 0);
    expect(_catalog(tester).loadImageBytes, isNotNull);
    expect(
      await _catalog(tester).loadImageBytes!(_second.id, 'image-0002.png'),
      [1, 2, 3],
    );
    expect(library.imageCalls, [
      (_second.id, EpubLibrary.volumeId, 'image-0002.png'),
    ]);
    expect(reader, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('目录在途展开复用请求，收起再展开复用已加载目录', (tester) async {
    final gate = Completer<void>();
    final library = _Library([_first, _second])..detailGates[_first.id] = gate;
    addTearDown(() {
      if (!gate.isCompleted) gate.complete();
    });
    await _pump(tester, _router(direct: true), library, listLayout: true);
    await tester.tap(_volumeRow(_first));
    await tester.pump();
    expect(library.detailCalls, [_first.id]);
    await tester.tap(_volumeRow(_first));
    await tester.pump();
    await tester.tap(_volumeRow(_first));
    await tester.pump();
    expect(library.detailCalls, [_first.id]);
    gate.complete();
    await tester.pumpAndSettle();
    expect(_chapter(_first, 3), findsOneWidget);
    await _tapVisible(tester, _volumeRow(_first));
    await _tapVisible(tester, _volumeRow(_first));
    expect(_chapter(_first, 3), findsOneWidget);
    expect(library.detailCalls, [_first.id]);
    expect(library.contentCalls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('目录读取失败显示 EPUB 实际中文原因，重试仍走本地源', (tester) async {
    final library = _Library([_first])
      ..detailErrors[_first.id] = const EpubException(EpubError.io);
    await _pump(tester, _router(direct: true), library, listLayout: true);
    await _tapVisible(tester, _volumeRow(_first));
    expect(find.text('无法读取或写入本地书籍文件。'), findsOneWidget);
    library.detailErrors.clear();
    await _tapVisible(tester, find.text('重试'));
    expect(_chapter(_first, 3), findsOneWidget);
    expect(library.detailCalls, [_first.id, _first.id]);
    expect(library.contentCalls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('章节传原始索引和层级段落锚点，仅最新卷当前章恢复章内进度', (tester) async {
    await _saveProgress(_first, 1, .4, entryIndex: 1, paragraphIndex: 5);
    await _saveProgress(_second, 2, .6, entryIndex: 1, paragraphIndex: 5);
    GoRouterState? reader;
    final router = _router(direct: true, onRead: (state) => reader = state);
    final library = _Library([_first, _second]);
    await _pump(tester, router, library, listLayout: true);
    for (final (book, entryIndex, paragraphIndex, shouldResume) in [
      (_first, 1, 3, false),
      (_second, 1, 3, true),
      (_second, 1, 0, false),
      (_second, 3, 0, false),
    ]) {
      if (_chapter(book, entryIndex, paragraphIndex).evaluate().isEmpty) {
        await _tapVisible(tester, _volumeRow(book));
      }
      await _tapVisible(tester, _chapter(book, entryIndex, paragraphIndex));
      expect(reader?.pathParameters, {
        'pathWord': book.id,
        'volumeId': EpubLibrary.volumeId,
      });
      final extra = reader!.extra as NovelReaderExtra;
      expect(extra.name, book.title);
      expect(extra.entryIndex, entryIndex);
      expect(extra.initialParagraphIndex, paragraphIndex);
      expect(extra.initialParagraphAlignment, 0);
      expect(extra.resume, shouldResume);
      expect(extra.noDetailBelow, isFalse);
      router.pop();
      await tester.pumpAndSettle();
    }
    expect(library.detailCalls, [_first.id, _second.id]);
    expect(library.contentCalls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('列表最新卷身份使用 book.id，返回阅读器重新加载全组最新进度', (tester) async {
    await _saveProgress(_first, 1, .2, entryIndex: 1);
    await _saveProgress(_second, 2, .4, entryIndex: 3);
    final router = _router(direct: true);
    await _pump(
      tester,
      router,
      _Library([_special, _second, _first]),
      listLayout: true,
    );
    final before = _catalog(tester);
    expect(before.lastReadVolumeId, _second.id);
    expect(before.lastReadVolumeId, isNot(EpubLibrary.volumeId));
    expect(before.lastReadProgress?.pathWord, _second.id);
    expect(_selectedRow(_volumeRow(_second)), findsOneWidget);
    expect(_selectedRow(_volumeRow(_first)), findsNothing);
    expect(before.volumes.map((item) => item.id), [
      _first.id,
      _second.id,
      _special.id,
    ]);
    await _tapVisible(tester, _volumeRow(_first));
    await _tapVisible(tester, _chapter(_first, 1));
    await _saveProgress(_special, 3, .8, entryIndex: 1, paragraphIndex: 4);
    router.pop();
    await tester.pumpAndSettle();
    final after = _catalog(tester);
    expect(after.lastReadVolumeId, _special.id);
    expect(_selectedRow(_volumeRow(_special)), findsOneWidget);
    expect(_selectedRow(_volumeRow(_second)), findsNothing);
    expect(after.lastReadProgress?.progress, .8);
    expect(after.locateRevision, greaterThan(before.locateRevision));
    expect(
      after.volumes.singleWhere((item) => item.id == _special.id).isRead,
      isTrue,
    );
    expect(after.enabled, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('列表自动定位最近章节，阅读返回后按全组新进度重新定位', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(375, 640);
    addTearDown(tester.view.reset);
    final detail = NovelVolumeDetail(
      book: NovelBook(pathWord: _first.id, name: _first.title),
      volume: NovelVolume(
        id: EpubLibrary.volumeId,
        name: _first.title,
        contents: [
          for (var index = 0; index < 50; index++)
            NovelContentEntry(name: '章节 $index', contentType: 1),
        ],
      ),
    );
    final library = _Library([_first, _second])..details[_first.id] = detail;
    await _saveProgress(_first, 2, .8, entryIndex: 40, chapterName: '章节 40');
    final router = _router(direct: true);
    await _pump(
      tester,
      router,
      library,
      listLayout: true,
      autoLocate: true,
      reducedMotion: true,
    );
    final target = _chapter(_first, 40);
    expect(target.hitTestable(), findsOneWidget);
    expect(_catalog(tester).lastReadVolumeId, _first.id);
    final revision = _catalog(tester).locateRevision;
    await tester.tap(target);
    await tester.pumpAndSettle();
    await _saveProgress(_second, 3, .6, entryIndex: 1, paragraphIndex: 5);
    router.pop();
    await tester.pumpAndSettle();
    expect(_catalog(tester).lastReadVolumeId, _second.id);
    expect(_catalog(tester).locateRevision, greaterThan(revision));
    expect(_chapter(_second, 1, 3).hitTestable(), findsOneWidget);
    expect(library.contentCalls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('目录倒序仅改变卷展示，章序和手动分组持久化不变', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(375, 1000);
    addTearDown(tester.view.reset);
    final library = _Library([_first, _second]);
    await _pump(tester, _router(direct: true), library, listLayout: true);
    await _tapVisible(tester, _volumeRow(_first));
    await _tapVisible(tester, _volumeRow(_second));
    await tester.tap(find.byKey(const ValueKey('novel-catalog-sort')));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(_volumeRow(_second)).dy,
      lessThan(tester.getTopLeft(_volumeRow(_first)).dy),
    );
    for (final book in [_first, _second]) {
      expect(
        tester.getTopLeft(_chapter(book, 1)).dy,
        lessThan(tester.getTopLeft(_chapter(book, 1, 3)).dy),
      );
      expect(
        tester.getTopLeft(_chapter(book, 1, 3)).dy,
        lessThan(tester.getTopLeft(_chapter(book, 3)).dy),
      );
    }
    expect(_catalog(tester).volumes.map((item) => item.id), [
      _first.id,
      _second.id,
    ]);
    expect(library.books, [_first, _second]);
    expect(
      (await SharedPreferences.getInstance()).containsKey(
        EpubGroupingStore.preferenceKey,
      ),
      isFalse,
    );
    expect(library.detailCalls, [_first.id, _second.id]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('列表长按多选、全选、取消与删除保留，不会把管理点按变成阅读', (tester) async {
    final library = _Library([_first, _second, _special]);
    final router = _router(direct: true);
    await _pump(tester, router, library, listLayout: true);
    await tester.longPress(_volumeRow(_first));
    await tester.pumpAndSettle();
    expect(find.text('已选 1 卷'), findsOneWidget);
    expect(_catalog(tester).selectionMode, isTrue);
    expect(_catalog(tester).onVolumeTap, isNotNull);
    await _tapVisible(tester, _volumeRow(_second));
    expect(find.text('已选 2 卷'), findsOneWidget);
    expect(library.detailCalls, isEmpty);
    expect(router.state.uri.path, '/epub-series/${_first.id}');
    await tester.tap(find.byTooltip('全选'));
    await tester.pumpAndSettle();
    expect(find.text('已选 3 卷'), findsOneWidget);
    expect(_catalog(tester).volumes.every((item) => item.isSelected), isTrue);
    await tester.tap(find.byTooltip('取消全选'));
    await tester.pumpAndSettle();
    expect(find.text('已选 0 卷'), findsOneWidget);
    await _tapVisible(tester, _volumeRow(_first));
    await tester.tap(find.byTooltip('删除'));
    await tester.pumpAndSettle();
    expect(_catalog(tester).enabled, isFalse);
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    expect(library.deleted, isEmpty);
    expect(find.text('已选 1 卷'), findsOneWidget);
    await _confirmDeletion(tester);
    expect(library.deleted, [_first.id]);
    expect(_volumeRow(_first), findsNothing);
    expect(_volumeRow(_second), findsOneWidget);
    expect(_catalog(tester).selectionMode, isFalse);
    expect(_catalog(tester).enabled, isTrue);
    expect(find.byTooltip('管理分卷'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('列表模式保留手动改名、重排和移出，原卷书签与断点不变', (tester) async {
    final library = _Library([_first, _second, _special]);
    final bookmarks = _Bookmarks();
    await bookmarks.toggle(progress: _bookmarkPosition(_first));
    await _saveProgress(_first, 1, .4);
    final prefs = await SharedPreferences.getInstance();
    final history = prefs.getString('novel_reading_history_${_first.id}');
    final bookmarkEntries = bookmarks.bookmarks
        .map((entry) => entry.toJson())
        .toList();
    await _pump(
      tester,
      _router(direct: true),
      library,
      listLayout: true,
      bookmarks: bookmarks,
    );
    await tester.tap(find.byTooltip('更多'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('修改书名'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('epub-group-name')),
      '手动作品',
    );
    await tester.tap(find.widgetWithText(FilledButton, '确认'));
    await tester.pumpAndSettle();
    expect(find.text('手动作品'), findsNWidgets(2));
    await tester.tap(find.byTooltip('更多'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('调整卷顺序'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('下移').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '确认'));
    await tester.pumpAndSettle();
    expect(_catalog(tester).volumes.map((item) => item.id), [
      _second.id,
      _first.id,
      _special.id,
    ]);
    await tester.longPress(_volumeRow(_first));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('移出分组'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '确认'));
    await tester.pumpAndSettle();
    expect(_volumeRow(_first), findsNothing);
    expect(_volumeRow(_second), findsOneWidget);
    expect(_volumeRow(_special), findsOneWidget);
    expect(prefs.getString('novel_reading_history_${_first.id}'), history);
    expect(
      bookmarks.bookmarks.map((entry) => entry.toJson()).toList(),
      bookmarkEntries,
    );
    expect(library.deleted, isEmpty);
    expect(library.books, hasLength(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('详情修改书名保存到手动分组，单卷也使用自定义名称', (tester) async {
    final library = _Library([_first]);
    await _saveProgress(_first, 1, .4);
    final before = (await SharedPreferences.getInstance()).getString(
      'novel_reading_history_${_first.id}',
    );
    await _pump(tester, _router(direct: true), library);
    await tester.tap(find.byTooltip('更多'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('修改书名'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('epub-group-name')),
      '自定义小说',
    );
    await tester.tap(find.widgetWithText(FilledButton, '确认'));
    await tester.pumpAndSettle();
    expect(find.text('自定义小说'), findsNWidgets(2));
    final element = tester.element(find.byType(EpubSeriesDetailPage));
    final container = ProviderScope.containerOf(element);
    expect(container.read(epubGroupsByBookProvider)[_first.id]!.title, '自定义小说');
    expect(
      (await EpubGroupingStore().groupBooks(library.books)).single.title,
      '自定义小说',
    );
    expect(
      (await SharedPreferences.getInstance()).getString(
        'novel_reading_history_${_first.id}',
      ),
      before,
    );
    expect(library.deleted, isEmpty);
  });

  testWidgets('卷排序支持上下移动和拖动回调，取消不保存，确认后更新详情', (tester) async {
    final library = _Library([_second, _special, _first]);
    await _pump(tester, _router(direct: true), library);
    Future<void> openOrder() async {
      await tester.tap(find.byTooltip('更多'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('调整卷顺序'));
      await tester.pumpAndSettle();
    }

    await openOrder();
    await tester.tap(find.byTooltip('下移').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    expect(
      (await SharedPreferences.getInstance()).containsKey(
        EpubGroupingStore.preferenceKey,
      ),
      isFalse,
    );
    await openOrder();
    final list = tester.widget<ReorderableListView>(
      find.byKey(const ValueKey('epub-volume-order')),
    );
    list.onReorderItem!(0, 2);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '确认'));
    await tester.pumpAndSettle();
    final expected = [_second.id, _special.id, _first.id];
    expect(
      (await EpubGroupingStore().groupBooks(
        library.books,
      )).single.books.map((book) => book.id),
      expected,
    );
    expect(
      tester
          .widgetList<ChapterCard>(find.byType(ChapterCard))
          .map((card) => card.key),
      expected.map(ValueKey.new),
    );
    expect(library.books, [_second, _special, _first]);
    expect(library.deleted, isEmpty);
  });

  testWidgets('移出入口卷后仍停留剩余作品，原卷进度与书签完整保留', (tester) async {
    final library = _Library([_second, _special, _first]);
    final bookmarks = _Bookmarks();
    await bookmarks.toggle(progress: _bookmarkPosition(_first));
    await _saveProgress(_first, 1, .4);
    final prefs = await SharedPreferences.getInstance();
    final history = prefs.getString('novel_reading_history_${_first.id}');
    final entries = bookmarks.bookmarks
        .map((bookmark) => bookmark.toJson())
        .toList();
    await _pump(tester, _router(direct: true), library, bookmarks: bookmarks);
    await tester.longPress(_card(_first));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('移出分组'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    expect(prefs.containsKey(EpubGroupingStore.preferenceKey), isFalse);
    await tester.tap(find.byTooltip('移出分组'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '确认'));
    await tester.pumpAndSettle();
    expect(_card(_first), findsNothing);
    expect(_card(_second), findsOneWidget);
    expect(_card(_special), findsOneWidget);
    final groups = await EpubGroupingStore().groupBooks(library.books);
    expect(groups, hasLength(2));
    expect(
      groups.singleWhere((group) => group.books.length == 1).books.single.id,
      _first.id,
    );
    expect(
      groups.singleWhere((group) => group.books.length == 2).title,
      '示例作品',
    );
    expect(prefs.getString('novel_reading_history_${_first.id}'), history);
    expect(
      bookmarks.bookmarks.map((bookmark) => bookmark.toJson()).toList(),
      entries,
    );
    expect(library.deleted, isEmpty);
    expect(library.books, hasLength(3));
  });

  testWidgets('窄屏大字体排序弹窗支持深色与减少动画，无布局溢出', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await _pump(
      tester,
      _router(direct: true),
      _Library([_first, _second, _special]),
      dark: true,
      textScale: 2,
      reducedMotion: true,
    );
    await tester.tap(find.byTooltip('更多'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('调整卷顺序'));
    await tester.pumpAndSettle();
    expect(find.byType(ReorderableListView), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('下移').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
  });

  testWidgets('单卷右上角书签按钮仅登记分组，可取消且不创建阅读断点', (tester) async {
    final store = _Bookmarks();
    final router = _router(direct: true);
    await _pump(tester, router, _Library([_first]), bookmarks: store);
    expect(find.byIcon(AppGlyph.bookmarkAdd), findsOneWidget);
    expect(tester.widget<IconButton>(_bookmarkButton).tooltip, '添加书签');
    await tester.tap(_bookmarkButton);
    await tester.pumpAndSettle();
    expect(store.groups.single.pathWord, _first.id);
    expect(store.groups.single.name, _first.title);
    expect(store.groups.single.cover, isEmpty);
    expect(store.bookmarks, isEmpty);
    expect(await NovelReadingStore().readProgress(_first.id), isNull);
    expect(router.state.uri.path, '/epub-series/${_first.id}');
    expect(find.byIcon(AppGlyph.bookmarkAdded), findsOneWidget);
    expect(tester.widget<IconButton>(_bookmarkButton).tooltip, '取消书签');
    await store.reload();
    await tester.pumpAndSettle();
    expect(store.hasGroup(_first.id), isTrue);
    await tester.tap(_bookmarkButton);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(store.groups, isEmpty);
    await store.reload();
    expect(store.groups, isEmpty);
  });

  testWidgets('多卷按作品添加书签组，取消有书签时确认且不影响其他作品和断点', (tester) async {
    final store = _Bookmarks();
    await store.addGroup(pathWord: 'other', name: '其他作品');
    await _saveProgress(_first, 1, .6);
    final library = _Library([_second, _special, _first]);
    await _pump(tester, _router(direct: true), library, bookmarks: store);
    await tester.tap(_bookmarkButton);
    await tester.pumpAndSettle();
    expect(
      store.groups.map((group) => group.pathWord),
      unorderedEquals([_first.id, 'other']),
    );
    expect(store.bookmarks, isEmpty);
    for (final book in [_first, _second]) {
      await store.toggle(progress: _bookmarkPosition(book));
    }
    await tester.pumpAndSettle();
    await tester.tap(_bookmarkButton);
    await tester.pumpAndSettle();
    expect(find.text('该作品有 2 条书签，取消书签会一并删除。'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    expect(store.bookmarks, hasLength(2));
    expect(store.groups, hasLength(3));
    await tester.tap(_bookmarkButton);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await tester.pumpAndSettle();
    expect(store.bookmarks, isEmpty);
    expect(store.groups.single.pathWord, 'other');
    expect(library.books, hasLength(3));
    expect(library.deleted, isEmpty);
    expect((await NovelReadingStore().readProgress(_first.id))?.progress, .6);
    expect(tester.widget<IconButton>(_bookmarkButton).tooltip, '添加书签');
  });

  testWidgets('任一卷已有书签组即显示已添加，并响应其他页面的变化', (tester) async {
    final store = _Bookmarks();
    await store.addGroup(pathWord: _second.id, name: _second.title);
    await _pump(
      tester,
      _router(direct: true),
      _Library([_first, _second]),
      bookmarks: store,
    );
    expect(store.hasGroup(_first.id), isFalse);
    expect(tester.widget<IconButton>(_bookmarkButton).tooltip, '取消书签');
    await store.removeGroup(_second.id);
    await tester.pumpAndSettle();
    expect(tester.widget<IconButton>(_bookmarkButton).tooltip, '添加书签');
  });

  testWidgets('书签保存期间禁用重复操作，失败显示真实原因并可重试', (tester) async {
    final store = _Bookmarks()
      ..addGate = Completer<void>()
      ..addError = StateError('模拟书签写入失败');
    await _pump(
      tester,
      _router(direct: true),
      _Library([_first]),
      bookmarks: store,
    );
    await tester.tap(_bookmarkButton);
    await tester.pump();
    expect(tester.widget<IconButton>(_bookmarkButton).onPressed, isNull);
    await tester.tap(_bookmarkButton);
    await tester.pump();
    expect(store.addCalls, 1);
    store.addGate!.complete();
    await tester.pumpAndSettle();
    expect(store.groups, isEmpty);
    expect(find.textContaining('模拟书签写入失败'), findsOneWidget);
    expect(tester.widget<IconButton>(_bookmarkButton).tooltip, '添加书签');
    store.addError = null;
    await tester.tap(_bookmarkButton);
    await tester.pumpAndSettle();
    expect(store.addCalls, 2);
    expect(store.hasGroup(_first.id), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('按卷号顺序显示，点卷和续读均使用原文件 ID，返回后刷新最新标记', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(375, 720);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await _saveProgress(_first, 1, .25);
    await _saveProgress(_second, 2, .5);
    final library = _Library([_special, _second, _first]);
    GoRouterState? reader;
    final router = _router(direct: true, onRead: (state) => reader = state);
    await _pump(tester, router, library);

    expect(find.byType(CustomScrollView), findsOneWidget);
    expect(find.text('作者甲'), findsOneWidget);
    expect(tester.widget<EpubCover>(find.byType(EpubCover)).bookId, _first.id);
    final cards = tester.widgetList<ChapterCard>(find.byType(ChapterCard));
    expect(cards.map((card) => card.name), ['第 2 卷', '第 10 卷', 'SS']);
    expect(cards.map((card) => card.isDownloaded), everyElement(isFalse));
    expect(tester.widget<ChapterCard>(_card(_first)).isRead, isTrue);
    expect(tester.widget<ChapterCard>(_card(_first)).isLastRead, isFalse);
    expect(tester.widget<ChapterCard>(_card(_second)).isLastRead, isTrue);
    expect(
      find.widgetWithText(FloatingActionButton, '第一章 · 50.00%'),
      findsOneWidget,
    );

    await tester.tap(_card(_first));
    await tester.pumpAndSettle();
    expect(find.text('阅读页'), findsOneWidget);
    expect(reader?.pathParameters, {
      'pathWord': _first.id,
      'volumeId': EpubLibrary.volumeId,
    });
    final extra = reader!.extra as NovelReaderExtra;
    expect(extra.resume, isTrue);
    expect(extra.noDetailBelow, isFalse);
    await _saveProgress(_first, 3, .75, chapterName: '第三章');
    router.pop();
    await tester.pumpAndSettle();

    final resume = find.widgetWithText(FloatingActionButton, '第三章 · 75.00%');
    expect(resume, findsOneWidget);
    expect(tester.widget<ChapterCard>(_card(_first)).isLastRead, isTrue);
    expect(tester.widget<ChapterCard>(_card(_second)).isRead, isTrue);
    await tester.tap(resume);
    await tester.pumpAndSettle();
    expect(reader?.pathParameters['pathWord'], _first.id);
    expect((reader!.extra as NovelReaderExtra).resume, isTrue);
  });

  testWidgets('横屏分栏；取消不删除，删除入口卷保留其余卷和旧断点', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(840, 420);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await _saveProgress(_first, 2, .8);
    await _saveProgress(_second, 1, .4);
    final library = _Library([_second, _first]);
    await _pump(tester, _router(), library);
    await tester.tap(find.text('打开作品'));
    await tester.pumpAndSettle();
    expect(find.byType(CustomScrollView), findsNWidgets(2));

    await tester.longPress(_card(_first));
    await tester.pumpAndSettle();
    expect(find.text('已选 1 卷'), findsOneWidget);
    await tester.tap(find.byTooltip('删除'));
    await tester.pumpAndSettle();
    expect(find.text('确定删除选中的 1 卷吗？不会删除原文件。'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    expect(library.deleted, isEmpty);

    await _confirmDeletion(tester);
    expect(library.deleted, [_first.id]);
    expect(_card(_first), findsNothing);
    expect(_card(_second), findsOneWidget);
    expect(tester.widget<ChapterCard>(_card(_second)).isLastRead, isTrue);
    expect((await NovelReadingStore().readProgress(_first.id))?.progress, .8);

    await tester.tap(find.byTooltip('管理分卷'));
    await tester.pumpAndSettle();
    await tester.tap(_card(_second));
    await tester.pumpAndSettle();
    await _confirmDeletion(tester);
    expect(library.deleted, [_first.id, _second.id]);
    expect(find.byType(EpubSeriesDetailPage), findsNothing);
    expect(find.text('打开作品'), findsOneWidget);
  });

  testWidgets('长按进入多选、点按切换并批量删除，入口卷删除后定位剩余卷', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(375, 812);
    addTearDown(tester.view.reset);
    await _saveProgress(_first, 1, .2);
    await _saveProgress(_second, 2, .4);
    final library = _Library([_special, _second, _first]);
    await _pump(tester, _router(direct: true), library);

    await tester.longPress(_card(_first));
    await tester.pumpAndSettle();
    expect(find.text('已选 1 卷'), findsOneWidget);
    expect(tester.widget<ChapterCard>(_card(_first)).isSelected, isTrue);

    await tester.tap(_card(_second));
    await tester.pumpAndSettle();
    expect(find.text('已选 2 卷'), findsOneWidget);
    expect(tester.widget<ChapterCard>(_card(_second)).isSelected, isTrue);
    await tester.tap(_card(_first));
    await tester.pumpAndSettle();
    expect(find.text('已选 1 卷'), findsOneWidget);
    expect(tester.widget<ChapterCard>(_card(_first)).isSelected, isFalse);
    await tester.tap(_card(_first));
    await tester.pumpAndSettle();
    expect(find.text('已选 2 卷'), findsOneWidget);

    await tester.tap(find.byTooltip('全选'));
    await tester.pumpAndSettle();
    expect(find.text('已选 3 卷'), findsOneWidget);
    await tester.tap(find.byTooltip('取消全选'));
    await tester.pumpAndSettle();
    expect(find.text('已选 0 卷'), findsOneWidget);
    await tester.tap(_card(_first));
    await tester.tap(_card(_second));
    await tester.pumpAndSettle();
    expect(find.text('已选 2 卷'), findsOneWidget);

    await tester.tap(find.byTooltip('删除'));
    await tester.pumpAndSettle();
    expect(find.text('确定删除选中的 2 卷吗？不会删除原文件。'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    expect(library.deleted, isEmpty);
    expect(find.text('已选 2 卷'), findsOneWidget);

    await tester.tap(find.byTooltip('删除'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '删除'));
    await tester.pumpAndSettle();
    expect(library.deleted, unorderedEquals([_first.id, _second.id]));
    expect(library.books, [_special]);
    expect(find.text('已删除 2 卷'), findsOneWidget);
    expect(_card(_first), findsNothing);
    expect(_card(_second), findsNothing);
    expect(_card(_special), findsOneWidget);
    expect(find.text('已选 2 卷'), findsNothing);
    expect(find.byTooltip('管理分卷'), findsOneWidget);
    expect((await NovelReadingStore().readProgress(_first.id))?.progress, .2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('批量删除部分失败时继续处理并保留失败卷', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(375, 812);
    addTearDown(tester.view.reset);
    final library = _Library([_first, _second, _special]);
    library.deleteFailures.add(_second.id);
    await _pump(tester, _router(direct: true), library);

    await tester.longPress(_card(_first));
    await tester.pumpAndSettle();
    await tester.tap(_card(_second));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('删除'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '删除'));
    await tester.pumpAndSettle();

    expect(library.deleted, [_first.id]);
    expect(find.text('所选 2 卷中，1 卷删除失败'), findsOneWidget);
    expect(find.text('${_second.title}\n无法读取或写入本地书籍文件。'), findsOneWidget);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    expect(_card(_first), findsNothing);
    expect(_card(_second), findsOneWidget);
    expect(_card(_special), findsOneWidget);
    expect(find.text('已选 2 卷'), findsNothing);
    expect(find.byTooltip('管理分卷'), findsOneWidget);

    library.deleteFailures.clear();
    await tester.longPress(_card(_second));
    await tester.pumpAndSettle();
    await _confirmDeletion(tester);
    expect(library.deleted, [_first.id, _second.id]);
    expect(_card(_second), findsNothing);
    expect(_card(_special), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('链接卷默认只移除条目，勾选后才删除原文件', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(375, 812);
    addTearDown(tester.view.reset);
    final linkedFirst = EpubBook(
      id: _first.id,
      title: '链接作品 1',
      seriesTitle: '链接作品',
      seriesPosition: 1,
      isLinked: true,
    );
    final linkedSecond = EpubBook(
      id: _second.id,
      title: '链接作品 2',
      seriesTitle: '链接作品',
      seriesPosition: 2,
      isLinked: true,
    );
    final linkedThird = EpubBook(
      id: _special.id,
      title: '链接作品 3',
      seriesTitle: '链接作品',
      seriesPosition: 3,
      isLinked: true,
    );
    final library = _Library([linkedThird, linkedSecond, linkedFirst]);
    await _pump(tester, _router(direct: true), library);

    await tester.longPress(_card(linkedFirst));
    await tester.pumpAndSettle();
    await tester.tap(_card(linkedSecond));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('删除'));
    await tester.pumpAndSettle();
    expect(find.text('确定删除选中的 2 卷吗？链接书籍的原文件默认保留。'), findsOneWidget);
    expect(
      tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
      isFalse,
    );
    await tester.tap(find.widgetWithText(TextButton, '删除'));
    await tester.pumpAndSettle();
    expect(library.deleted, unorderedEquals([linkedFirst.id, linkedSecond.id]));
    expect(library.deleteOriginals[linkedFirst.id], isFalse);
    expect(library.deleteOriginals[linkedSecond.id], isFalse);
    expect(_card(linkedThird), findsOneWidget);

    await tester.longPress(_card(linkedThird));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('删除'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '删除'));
    await tester.pumpAndSettle();
    expect(library.deleteOriginals[linkedThird.id], isTrue);
    expect(library.books, isEmpty);
    expect(find.text('本地书籍文件不存在，请重新导入。'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('直接访问的单本没有作者和进度，删除后提供回本地书架入口', (tester) async {
    final library = _Library([_first]);
    await _pump(tester, _router(direct: true), library);
    final header = tester.widget<LocalNovelDetailHeader>(
      find.byType(LocalNovelDetailHeader),
    );
    expect(header.authors, isEmpty);
    expect(header.title, _first.title);
    expect(_card(_first), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    await tester.longPress(_card(_first));
    await tester.pumpAndSettle();
    await _confirmDeletion(tester);
    expect(find.text('本地书籍文件不存在，请重新导入。'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '本地书库'));
    await tester.pumpAndSettle();
    expect(find.text('书架本地页'), findsOneWidget);
  });

  testWidgets('显示出版社和各卷简介、阅读进度，不展示任何时间', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(375, 812);
    addTearDown(tester.view.reset);
    final first = EpubBook(
      id: _first.id,
      title: _first.title,
      publisher: '同一出版社',
      description: '第二卷的简介。',
      publicationDate: '2024-01-01',
    );
    final second = EpubBook(
      id: _second.id,
      title: _second.title,
      author: '作者甲',
      publisher: '同一出版社',
      description: '第十卷的简介。',
      publicationDate: '0101-01-01',
    );
    await _saveProgress(first, 1, .25);
    await _saveProgress(second, 2, .5);
    await _pump(
      tester,
      _router(direct: true),
      _Library([second, _special, first]),
    );

    final header = tester.widget<LocalNovelDetailHeader>(
      find.byType(LocalNovelDetailHeader),
    );
    expect(header.metadataTags, hasLength(1));
    final chips = tester.widgetList<InfoChip>(find.byType(InfoChip));
    expect(chips.map((chip) => chip.label), ['作者甲', '同一出版社']);
    expect(chips.map((chip) => chip.color).toSet(), hasLength(1));
    expect(chips.map((chip) => chip.textColor).toSet(), hasLength(1));
    expect(find.text('同一出版社'), findsOneWidget);
    expect(find.text('出版社：同一出版社'), findsNothing);
    expect(find.byTooltip('出版社：同一出版社'), findsOneWidget);
    expect(find.text('简介'), findsOneWidget);
    expect(find.byType(BookBrief), findsOneWidget);
    expect(find.text('第二卷的简介。'), findsOneWidget);
    expect(find.text('第十卷的简介。'), findsNothing);
    await tester.tap(find.byTooltip('选择简介分卷'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(ValueKey('epub-description-option-${first.id}')),
        matching: find.byIcon(AppGlyph.check),
      ),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(ValueKey('epub-description-option-${second.id}')),
    );
    await tester.pumpAndSettle();
    expect(find.text('第二卷的简介。'), findsNothing);
    expect(find.text('第十卷的简介。'), findsOneWidget);
    expect(find.byType(BookBrief), findsOneWidget);
    expect(find.text('暂无简介'), findsNothing);
    expect(find.text('最近阅读'), findsNothing);
    expect(find.text('第 10 卷 · 第一章'), findsNothing);
    expect(
      find.widgetWithText(FloatingActionButton, '第一章 · 50.00%'),
      findsOneWidget,
    );
    expect(tester.widget<ChapterCard>(_card(first)).subtitle, '读至 25.00%');
    expect(tester.widget<ChapterCard>(_card(second)).subtitle, '读至 50.00%');
    expect(tester.widget<ChapterCard>(_card(_special)).subtitle, '未读');
    expect(find.text('2024-01-01'), findsNothing);
    expect(find.text('0101-01-01'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('缺少简介和出版社时不占位，未读卷显示真实状态', (tester) async {
    await _pump(tester, _router(direct: true), _Library([_first]));
    final header = tester.widget<LocalNovelDetailHeader>(
      find.byType(LocalNovelDetailHeader),
    );
    expect(header.metadataTags, isEmpty);
    expect(find.byType(BookBrief), findsNothing);
    expect(find.text('简介'), findsNothing);
    expect(find.text('最近阅读'), findsNothing);
    expect(find.text('暂无简介'), findsNothing);
    expect(tester.widget<ChapterCard>(_card(_first)).subtitle, '未读');
  });

  testWidgets('简介菜单跳过缺失卷，删除当前简介卷后回退到剩余简介', (tester) async {
    final first = EpubBook(
      id: _first.id,
      title: _first.title,
      description: '正卷简介。',
    );
    final second = EpubBook(
      id: _second.id,
      title: _second.title,
      description: '   ',
    );
    final special = EpubBook(
      id: _special.id,
      title: _special.title,
      description: '番外简介。',
    );
    final library = _Library([second, special, first]);
    await _pump(tester, _router(direct: true), library);
    await tester.tap(find.byTooltip('选择简介分卷'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(ValueKey('epub-description-option-${second.id}')),
      findsNothing,
    );
    await tester.tap(
      find.byKey(ValueKey('epub-description-option-${special.id}')),
    );
    await tester.pumpAndSettle();
    expect(find.text('番外简介。'), findsOneWidget);
    expect(find.text('正卷简介。'), findsNothing);
    expect(tester.widget<ChapterCard>(_card(special)).isSelected, isFalse);
    expect(library.deleted, isEmpty);
    await tester.longPress(_card(special));
    await tester.pumpAndSettle();
    await _confirmDeletion(tester);
    expect(library.deleted, [special.id]);
    expect(find.text('正卷简介。'), findsOneWidget);
    expect(find.text('番外简介。'), findsNothing);
    expect(find.byTooltip('选择简介分卷'), findsNothing);
    expect(find.byType(BookBrief), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('多简介长卷名适配窄屏大字，切换重置折叠且返回只关闭菜单', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 812);
    addTearDown(tester.view.reset);
    final firstDescription = '第一卷简介很长，展开后切换简介应重新折叠。' * 24;
    final secondDescription = '第二卷也有很长的简介，不与其他分卷混在一起。' * 24;
    final first = EpubBook(
      id: _first.id,
      title: '很长的来源卷标题' * 8,
      seriesTitle: '同一作品',
      seriesPosition: 2,
      description: firstDescription,
    );
    final second = EpubBook(
      id: _second.id,
      title: '另一个很长的来源卷标题' * 8,
      seriesTitle: '同一作品',
      seriesPosition: 10,
      description: secondDescription,
    );
    await _pump(
      tester,
      _router(direct: true),
      _Library([second, first]),
      dark: true,
      textScale: 2,
      reducedMotion: true,
    );
    final selector = find.byTooltip('选择简介分卷');
    expect(tester.getSize(selector).height, greaterThanOrEqualTo(48));
    expect(tester.getRect(selector).right, lessThanOrEqualTo(320));
    await tester.tap(selector);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(EpubSeriesDetailPage), findsOneWidget);
    expect(
      find.byKey(ValueKey('epub-description-option-${second.id}')),
      findsNothing,
    );
    expect(find.text(firstDescription), findsOneWidget);
    expect(tester.widget<Text>(find.text(firstDescription)).maxLines, 3);
    expect(find.text('展开全文'), findsNothing);
    await tester.ensureVisible(find.text(firstDescription));
    await tester.pumpAndSettle();
    await tester.tap(find.text(firstDescription));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.text(firstDescription)).maxLines, isNull);
    await tester.ensureVisible(selector);
    await tester.pumpAndSettle();
    await tester.tap(selector);
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(ValueKey('epub-description-option-${second.id}')),
    );
    await tester.pumpAndSettle();
    expect(find.text(firstDescription), findsNothing);
    expect(tester.widget<Text>(find.text(secondDescription)).maxLines, 3);
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(840, 420);
    await tester.pumpAndSettle();
    expect(find.byType(CustomScrollView), findsNWidgets(2));
    expect(tester.widget<Text>(find.text(secondDescription)).maxLines, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('漫画式简介横屏自动展开，竖屏点正文切换，长标签适配窄屏大字', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(840, 420);
    addTearDown(tester.view.reset);
    final description = '这是一段很长的书籍简介，用来验证不同屏幕和字体下的折叠与展开。' * 24;
    final publisher = '很长的出版社名称' * 8;
    final book = EpubBook(
      id: _first.id,
      title: _first.title,
      author: '很长的作者名称' * 8,
      publisher: publisher,
      description: description,
    );
    await _pump(
      tester,
      _router(direct: true),
      _Library([book]),
      dark: true,
      textScale: 2,
      reducedMotion: true,
    );
    final brief = find.text(description);
    expect(find.byType(CustomScrollView), findsNWidgets(2));
    expect(tester.widget<Text>(brief).maxLines, isNull);
    expect(find.text('简介'), findsNothing);
    expect(find.text('展开全文'), findsNothing);
    expect(find.text('收起'), findsNothing);
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(320, 812);
    await tester.pumpAndSettle();
    expect(find.byType(CustomScrollView), findsOneWidget);
    expect(tester.widget<Text>(brief).maxLines, 3);
    final tag = find.widgetWithText(InfoChip, publisher);
    expect(tag, findsOneWidget);
    expect(tester.getRect(tag).right, lessThanOrEqualTo(320));
    expect(find.byTooltip('出版社：$publisher'), findsOneWidget);
    await tester.ensureVisible(brief);
    await tester.pumpAndSettle();
    await tester.tap(brief);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(brief).maxLines, isNull);
    await tester.ensureVisible(brief);
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getTopLeft(brief) + const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(brief).maxLines, 3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('繁体详情文案保留出版社、简介和阅读进度', (tester) async {
    final book = EpubBook(
      id: _first.id,
      title: _first.title,
      publisher: '出版者',
      description: '這是簡介。',
    );
    await _saveProgress(book, 1, .999999);
    await _pump(
      tester,
      _router(direct: true),
      _Library([book]),
      locale: const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
    );
    expect(find.text('出版者'), findsOneWidget);
    expect(find.byTooltip('出版社：出版者'), findsOneWidget);
    expect(find.text('這是簡介。'), findsOneWidget);
    expect(find.text('簡介'), findsNothing);
    expect(find.text('最近閱讀'), findsNothing);
    expect(tester.widget<ChapterCard>(_card(book)).subtitle, '讀至 99.99%');
    expect(find.textContaining('100.00%'), findsNothing);
  });

  testWidgets('续读按段落目录锚点显示章节，不沿用旧章节或卷名', (tester) async {
    await _saveProgress(
      _second,
      2,
      .5,
      chapterName: _second.title,
      paragraphIndex: 15,
    );
    GoRouterState? reader;
    await _pump(
      tester,
      _router(direct: true, onRead: (state) => reader = state),
      _Library([_second, _first]),
      historyIndexes: {_second.id: _historyIndex(_second)},
    );
    final resume = find.widgetWithText(FloatingActionButton, '第二章 · 50.00%');
    expect(resume, findsOneWidget);
    expect(
      find.widgetWithText(FloatingActionButton, _second.title),
      findsNothing,
    );
    expect(find.text('最近阅读'), findsNothing);
    await tester.tap(resume);
    await tester.pumpAndSettle();
    expect(reader?.pathParameters['pathWord'], _second.id);
    expect((reader!.extra as NovelReaderExtra).resume, isTrue);
  });

  for (final (label, chapter, useIndex) in [
    ('无章节', '', false),
    ('旧标签重复书名', _first.title, false),
    ('目录锚点尚未进入章节', '旧章节', true),
  ]) {
    testWidgets('$label时续读不显示卷名', (tester) async {
      await _saveProgress(_first, 1, .25, chapterName: chapter);
      await _pump(
        tester,
        _router(direct: true),
        _Library([_first]),
        historyIndexes: useIndex
            ? {_first.id: _historyIndex(_first)}
            : const {},
      );
      expect(
        find.widgetWithText(FloatingActionButton, '继续阅读 · 25.00%'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(FloatingActionButton, _first.title),
        findsNothing,
      );
    });
  }

  testWidgets('多个出版社仅以标签展示，长章节续读适配窄屏大字', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 812);
    addTearDown(tester.view.reset);
    final first = EpubBook(
      id: _first.id,
      title: _first.title,
      publisher: '第一出版社',
    );
    final second = EpubBook(
      id: _second.id,
      title: _second.title,
      publisher: '第二出版社',
    );
    final chapter = '一个很长的章节标题' * 20;
    await _saveProgress(second, 1, .5, chapterName: chapter);
    await _pump(
      tester,
      _router(direct: true),
      _Library([second, first]),
      textScale: 2,
      dark: true,
    );
    final chips = tester.widgetList<InfoChip>(find.byType(InfoChip));
    expect(chips.map((chip) => chip.label), ['第一出版社', '第二出版社']);
    final resume = find.byType(FloatingActionButton);
    expect(tester.getRect(resume).left, greaterThanOrEqualTo(0));
    expect(tester.getRect(resume).right, lessThanOrEqualTo(320));
    expect(tester.widget<Text>(find.text('$chapter · 50.00%')).maxLines, 1);
    expect(tester.takeException(), isNull);
  });

  test('无比例的旧断点不显示 0%，未读完的进度不进位成 100%', () {
    NovelReadingProgress progress(double ratio, {int entryIndex = 0}) =>
        NovelReadingProgress(
          pathWord: _first.id,
          name: _first.title,
          cover: '',
          volumeId: EpubLibrary.volumeId,
          volumeName: _first.title,
          chapterName: '',
          updatedAt: DateTime.utc(2026),
          progress: ratio,
          entryIndex: entryIndex,
        );
    expect(localNovelProgressPercent(progress(0, entryIndex: 1)), isNull);
    expect(localNovelProgressPercent(progress(0)), '0.00');
    expect(localNovelProgressPercent(progress(.999999)), '99.99');
    expect(localNovelProgressPercent(progress(1)), '100.00');
  });

  testWidgets('小说详情深链按 EPUB 文件 ID 定位同一部多卷作品', (tester) async {
    final router = createAppRouter()..go('/novel/${_second.id}');
    await _pump(tester, router, _Library([_second, _first]));
    expect(router.state.uri.path, '/epub-series/${_second.id}');
    expect(_card(_first), findsOneWidget);
    expect(_card(_second), findsOneWidget);
  });
}
