import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/api/novel/novel_api.dart';
import 'package:kira/l10n/app_localizations.dart';
import 'package:kira/models/novel.dart';
import 'package:kira/pages/novel_search_tab.dart';
import 'package:kira/providers/novel_providers.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/utils/app_storage.dart';
import 'package:kira/widgets/filter_chip_row.dart';
import 'package:kira/widgets/ink_illustration.dart';
import 'package:kira/widgets/load_more_footer.dart';
import 'package:kira/widgets/shimmer_skeleton.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_helpers.dart';

const _book = NovelBook(pathWord: 'book', name: '浏览小说');
const _hit = NovelBook(pathWord: 'hit', name: '搜索命中');

NovelPage<NovelBook> _page(
  List<NovelBook> list, {
  int? total,
  int offset = 0,
}) => NovelPage(
  list: list,
  total: total ?? list.length,
  limit: 18,
  offset: offset,
);

class _Api implements NovelApi {
  Future<NovelPage<NovelBook>> Function(
    String theme,
    String ordering,
    int offset,
  )?
  books;
  Future<NovelPage<NovelBook>> Function(String keyword, int offset)? search;
  final bookRequests = <(String, String, int)>[];
  final searchRequests = <(String, int)>[];
  int themesCalls = 0;

  @override
  Future<List<NovelTag>> getThemes() {
    themesCalls++;
    return Future.value(const [NovelTag(name: '奇幻', pathWord: 'fantasy')]);
  }

  @override
  Future<NovelPage<NovelBook>> getBooks({
    String theme = '',
    String author = '',
    String ordering = '-popular',
    int limit = 18,
    int offset = 0,
  }) {
    bookRequests.add((theme, ordering, offset));
    return books?.call(theme, ordering, offset) ?? Future.value(_page([_book]));
  }

  @override
  Future<NovelPage<NovelBook>> searchBooks({
    required String keyword,
    int limit = 18,
    int offset = 0,
  }) {
    searchRequests.add((keyword, offset));
    return search?.call(keyword, offset) ?? Future.value(_page([_hit]));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected API call: ${invocation.memberName}');
}

Future<void> _pump(
  WidgetTester tester,
  _Api api, {
  bool tabs = false,
  double textScale = 1,
  ThemeData? theme,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [novelApiProvider.overrideWithValue(api)],
      child: wrapWithApp(
        tabs
            ? DefaultTabController(
                length: 2,
                child: Scaffold(
                  appBar: AppBar(
                    bottom: const TabBar(
                      tabs: [
                        Tab(text: '小说'),
                        Tab(text: '其他'),
                      ],
                    ),
                  ),
                  body: const TabBarView(
                    children: [NovelSearchTab(), Text('其他标签内容')],
                  ),
                ),
              )
            : const Scaffold(body: NovelSearchTab()),
        wrapInScaffold: false,
        theme: theme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pump();
}

Future<void> _search(WidgetTester tester, String keyword) async {
  await tester.enterText(find.byType(TextField), keyword);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => SharedPreferences.setMockInitialValues({}));
  setUp(() async {
    setupSecureCredentialStoreForTest();
    await (await AppStorage.sharedPreferences()).clear();
  });
  tearDown(teardownSecureCredentialStoreForTest);

  testWidgets('墨线排序手绘紧跟更新，切换排序后避开重置并保持行高', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = _Api();
    await _pump(tester, api, theme: InkTheme.apply(ThemeData.light()));
    await tester.pumpAndSettle();
    final updated = find.widgetWithText(FilterChip, '更新');
    final drawing = find.descendant(
      of: find.byType(FilterChipRow),
      matching: find.byType(InkIllustration),
    );
    final row = find.byType(FilterChipRow).first;
    final bounds = tester.getRect(drawing);
    expect(bounds.width, greaterThan(0));
    expect(bounds.left, greaterThan(tester.getRect(updated).right));
    expect(bounds.center.dy, tester.getCenter(updated).dy);
    expect(tester.getSize(row).height, tester.getSize(updated).height);

    await tester.tap(updated);
    await tester.pumpAndSettle();
    expect(api.bookRequests.last.$2, '-datetime_updated');
    final reset = find.byType(FilterRowResetButton);
    expect(tester.getRect(drawing), bounds);
    expect(bounds.right, lessThan(tester.getRect(reset).left));
    expect(tester.getRect(reset).right, tester.getRect(row).right);
    await tester.tap(reset);
    await tester.pumpAndSettle();
    expect(api.bookRequests.last.$2, '-popular');
    expect(tester.getRect(drawing), bounds);
    expect(reset, findsNothing);
  });

  testWidgets('墨线窄屏大字优先保留排序横滑和重置，空白不足不画手绘', (tester) async {
    tester.view.physicalSize = const Size(320, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = _Api();
    await _pump(
      tester,
      api,
      theme: InkTheme.apply(ThemeData.dark()),
      textScale: 2,
    );
    await tester.pumpAndSettle();
    final updated = find.widgetWithText(FilterChip, '更新');
    await tester.tap(updated);
    await tester.pumpAndSettle();
    expect(api.bookRequests.last.$2, '-datetime_updated');
    final row = find.byType(FilterChipRow).first;
    expect(
      find.descendant(
        of: find.descendant(of: row, matching: find.byType(InkIllustration)),
        matching: find.byType(CustomPaint),
      ),
      findsNothing,
    );
    final reset = find.byType(FilterRowResetButton);
    final resetBounds = tester.getRect(reset);
    final before = tester.getCenter(updated).dx;
    await tester.drag(
      find.widgetWithText(FilterChip, '热度'),
      const Offset(-100, 0),
    );
    await tester.pumpAndSettle();
    expect(tester.getCenter(updated).dx, lessThan(before));
    expect(tester.getRect(reset), resetBounds);
    await tester.tap(reset);
    await tester.pumpAndSettle();
    expect(api.bookRequests.last.$2, '-popular');
    expect(tester.takeException(), isNull);
  });

  testWidgets('墨线小说空搜索显示手绘并保留空结果文字', (tester) async {
    final api = _Api()..search = (_, _) async => _page([]);
    await _pump(tester, api, theme: InkTheme.apply(ThemeData.dark()));
    await _search(tester, '不存在');
    final illustration = find.byType(InkIllustration);
    expect(
      tester.widget<InkIllustration>(illustration).slot,
      'novel.search.empty',
    );
    expect(
      find.text(
        AppLocalizations.of(tester.element(illustration))!.novelSearchEmpty,
      ),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.search_off_rounded), findsNothing);
  });

  testWidgets('轻小说浏览页不再显示本地书库入口', (tester) async {
    await _pump(tester, _Api());
    await tester.pumpAndSettle();
    expect(find.byType(SearchBar), findsOneWidget);
    expect(find.byType(InkIllustration), findsNothing);
    expect(find.byTooltip('本地书库'), findsNothing);
  });

  testWidgets('搜索摘要显示服务端总数，分页去重不改计数，换关键词后更新', (tester) async {
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = _Api();
    final first = [
      for (var i = 0; i < 18; i++) NovelBook(pathWord: 'hit-$i', name: '结果$i'),
    ];
    api.search = (keyword, offset) async {
      if (keyword == '新词') return _page([_book], total: 9);
      return _page(
        offset == 0 ? first : [first.last, _hit],
        total: 70,
        offset: offset,
      );
    };
    await _pump(tester, api);
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(
      tester.element(find.byType(NovelSearchTab)),
    )!;
    final summary = find.text(
      l10n.searchResultSummary('test', 70, l10n.novelTitle),
    );

    await _search(tester, 'test');
    expect(summary, findsOneWidget);
    await tester.tap(find.text(l10n.loadMore));
    await tester.pumpAndSettle();
    expect(find.text(first.last.name), findsOneWidget);
    expect(find.text(_hit.name), findsOneWidget);
    expect(summary, findsOneWidget);

    await _search(tester, '新词');
    expect(api.searchRequests, [('test', 0), ('test', 18), ('新词', 0)]);
    expect(summary, findsNothing);
    expect(
      find.text(l10n.searchResultSummary('新词', 9, l10n.novelTitle)),
      findsOneWidget,
    );
  });

  for (final searching in [false, true]) {
    testWidgets('${searching ? '搜索' : '浏览'}分页失败后实际点击重试，保留原始offset', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(500, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final api = _Api();
      var failed = false;
      Future<NovelPage<NovelBook>> load(int offset) async {
        if (offset == 0) return _page([_book, _book], total: 3);
        if (!failed) {
          failed = true;
          throw const NovelApiException('offline');
        }
        return _page([_hit], total: 3, offset: offset);
      }

      api.books = (_, _, offset) => load(offset);
      api.search = (_, offset) => load(offset);
      await _pump(tester, api);
      await tester.pumpAndSettle();
      if (searching) await _search(tester, '关键词');
      final l10n = AppLocalizations.of(
        tester.element(find.byType(NovelSearchTab)),
      )!;
      await tester.tap(find.text(l10n.loadMore));
      await tester.pumpAndSettle();
      expect(find.text(_book.name), findsOneWidget);
      expect(find.text(l10n.novelLoadMoreFailed), findsOneWidget);
      final requestCount = api.bookRequests.length + api.searchRequests.length;
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -40));
      await tester.pumpAndSettle();
      expect(api.bookRequests.length + api.searchRequests.length, requestCount);
      await tester.tap(find.text(l10n.novelLoadMoreFailed));
      await tester.pumpAndSettle();
      expect(find.text(_hit.name), findsOneWidget);
      expect(find.text(_book.name), findsOneWidget);
      expect(find.byType(LoadMoreFooter), findsNothing);
      expect(
        searching
            ? api.searchRequests.map((request) => request.$2)
            : api.bookRequests.map((request) => request.$3),
        [0, 2, 2],
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('${searching ? '搜索' : '浏览'}分页失败显示上游原因而不是只有通用标签', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(500, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final api = _Api();
      Future<NovelPage<NovelBook>> load(int offset) async {
        if (offset == 0) return _page([_book, _book], total: 3);
        throw const NovelApiException('小说请求失败：HTTP 503');
      }

      api.books = (_, _, offset) => load(offset);
      api.search = (_, offset) => load(offset);
      await _pump(tester, api);
      await tester.pumpAndSettle();
      if (searching) await _search(tester, '关键词');
      final l10n = AppLocalizations.of(
        tester.element(find.byType(NovelSearchTab)),
      )!;
      await tester.tap(find.text(l10n.loadMore));
      await tester.pumpAndSettle();

      // 用户/开发者必须能在界面上看到失败原因，否则截图无从排查。
      expect(find.text('小说请求失败：HTTP 503'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final size in [const Size(320, 800), const Size(1000, 800)]) {
    testWidgets('宽度${size.width}大字号骨架与真实小说网格一致', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final api = _Api();
      final loading = Completer<NovelPage<NovelBook>>();
      api.books = (_, _, _) => loading.future;
      await _pump(tester, api, textScale: 1.7);
      expect(find.byType(ComicCoverSkeletonGrid), findsOneWidget);
      final skeleton = tester
          .widget<SliverGrid>(find.byType(SliverGrid))
          .gridDelegate;
      loading.complete(_page([_book]));
      await tester.pumpAndSettle();
      final actual = tester
          .widget<SliverGrid>(find.byType(SliverGrid))
          .gridDelegate;
      expect(actual.shouldRelayout(skeleton), isFalse);
      expect(find.byType(ComicCoverSkeletonGrid), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  for (final searching in [false, true]) {
    testWidgets('${searching ? '搜索' : '浏览'}下拉刷新保留旧结果，内联失败重试从零替换', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(500, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final api = _Api();
      final refreshing = Completer<NovelPage<NovelBook>>();
      var calls = 0;
      Future<NovelPage<NovelBook>> load(int offset) {
        expect(offset, 0);
        calls++;
        if (calls == 1) return Future.value(_page([_book], total: 3));
        if (calls == 2) return refreshing.future;
        return Future.value(_page([_hit]));
      }

      if (searching) {
        api.search = (_, offset) => load(offset);
      } else {
        api.books = (_, _, offset) => load(offset);
      }
      await _pump(tester, api);
      await tester.pumpAndSettle();
      if (searching) await _search(tester, '关键词');
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 450));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(calls, 2);
      expect(find.text(_book.name), findsOneWidget);
      expect(find.byType(ComicCoverSkeletonGrid), findsNothing);
      refreshing.completeError(const NovelApiException('refresh offline'));
      await tester.pumpAndSettle();
      expect(find.text(_book.name), findsOneWidget);
      expect(find.byType(InlineRetryNotice), findsOneWidget);
      expect(find.byType(LoadMoreFooter), findsNothing);
      await tester.tap(
        find.descendant(
          of: find.byType(InlineRetryNotice),
          matching: find.text('重试'),
        ),
      );
      await tester.pumpAndSettle();
      expect(calls, 3);
      expect(find.text(_hit.name), findsOneWidget);
      expect(find.text(_book.name), findsNothing);
      expect(find.byType(InlineRetryNotice), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('切换标签保留搜索与滚动，清空搜索仍使用独立浏览分页', (tester) async {
    final api = _Api();
    api.books = (_, _, offset) async => offset == 0
        ? _page([_book], total: 2)
        : _page(
            [const NovelBook(pathWord: 'browse-next', name: '浏览下一页')],
            total: 2,
            offset: offset,
          );
    api.search = (_, _) async => _page([
      for (var i = 0; i < 50; i++)
        NovelBook(pathWord: 'hit-$i', name: '搜索结果$i'),
    ]);
    await _pump(tester, api, tabs: true);
    await tester.pumpAndSettle();
    await _search(tester, '保存关键词');
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await tester.pumpAndSettle();
    final scroll = tester
        .widget<CustomScrollView>(find.byType(CustomScrollView))
        .controller!;
    final offset = scroll.offset;
    expect(offset, greaterThan(0));
    await tester.tap(find.text('其他'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('小说'));
    await tester.pumpAndSettle();
    expect(scroll.offset, offset);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '保存关键词',
    );
    expect(api.searchRequests, [('保存关键词', 0)]);
    await tester.tap(find.byTooltip('清空搜索内容'));
    await tester.pumpAndSettle();
    expect(find.text(_book.name), findsOneWidget);
    final footer = find.byType(LoadMoreFooter);
    if (footer.evaluate().isNotEmpty) {
      await tester.ensureVisible(footer);
      await tester.tap(
        find.descendant(of: footer, matching: find.byType(OutlinedButton)),
      );
      await tester.pumpAndSettle();
    }
    expect(api.bookRequests.map((request) => request.$3), [0, 1]);
    expect(find.text('浏览下一页'), findsOneWidget);
  });

  group('首页缓存', () {
    Future<void> unload(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    }

    testWidgets('初始化命中题材与热度榜缓存时不再发请求', (tester) async {
      final api = _Api();
      await _pump(tester, api);
      await tester.pumpAndSettle();
      expect(find.text(_book.name), findsOneWidget);
      expect(find.text('奇幻'), findsOneWidget);
      await unload(tester);

      final api2 = _Api();
      await _pump(tester, api2);
      await tester.pumpAndSettle();
      expect(api2.bookRequests, isEmpty);
      expect(api2.themesCalls, 0);
      expect(find.text(_book.name), findsOneWidget);
      expect(find.text('奇幻'), findsOneWidget);
    });

    testWidgets('下拉刷新绕过缓存强制拉新', (tester) async {
      final api = _Api();
      await _pump(tester, api);
      await tester.pumpAndSettle();
      expect(api.bookRequests, hasLength(1));

      await tester.drag(find.byType(CustomScrollView), const Offset(0, 450));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(api.bookRequests, hasLength(2));
      expect(api.bookRequests.last.$3, 0);
    });

    testWidgets('切题材与重置不读缓存，直接发请求', (tester) async {
      final api = _Api();
      await _pump(tester, api);
      await tester.pumpAndSettle();
      expect(api.bookRequests, hasLength(1));
      final l10n = AppLocalizations.of(
        tester.element(find.byType(NovelSearchTab)),
      )!;

      Future<void> tapChip(String label) async {
        final chip = find.widgetWithText(FilterChip, label);
        await tester.ensureVisible(chip);
        await tester.pumpAndSettle();
        await tester.tap(chip);
        await tester.pumpAndSettle();
      }

      await tapChip('奇幻');
      expect(api.bookRequests, hasLength(2));
      expect(api.bookRequests.last.$1, 'fantasy');

      await tapChip(l10n.resetButton);
      expect(api.bookRequests, hasLength(3));
      expect(api.bookRequests.last.$1, '');
    });
  });
}
