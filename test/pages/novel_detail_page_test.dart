import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kira/api/novel/novel_api.dart';
import 'package:kira/models/novel.dart';
import 'package:kira/models/novel_reading_progress.dart';
import 'package:kira/models/reader_settings.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/pages/novel_detail_page.dart';
import 'package:kira/providers/app_providers.dart';
import 'package:kira/providers/novel_providers.dart';
import 'package:kira/repositories/novel_repository.dart';
import 'package:kira/routing/app_router.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/utils/novel_bookmark_store.dart';
import 'package:kira/utils/novel_download_manager.dart';
import 'package:kira/utils/novel_download_store.dart';
import 'package:kira/utils/novel_reading_store.dart';
import 'package:kira/widgets/comic_card_surface.dart';
import 'package:kira/widgets/ink_illustration.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

const _book = NovelBook(pathWord: 'book', name: '小说');
const _volumes = [
  NovelVolume(id: 'v1', name: '第一卷'),
  NovelVolume(id: 'v2', name: '第二卷'),
  NovelVolume(id: 'v3', name: '第三卷'),
];

NovelReadingProgress _progress(String id, {int index = 2}) =>
    NovelReadingProgress(
      pathWord: 'book',
      name: '小说',
      cover: '',
      volumeId: id,
      volumeName: id,
      chapterName: index == 2 ? '第二章' : '第一章',
      entryIndex: index,
      paragraphIndex: 9,
      paragraphAlignment: -0.2,
      updatedAt: DateTime(2026),
    );

class _Api implements NovelApi {
  @override
  String get cacheScope => 'guest';
  @override
  Future<NovelQuery> getQuery(String pathWord) async => const NovelQuery();
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected API $invocation');
}

class _Repository implements NovelRepository {
  final loads = <String>[];
  @override
  Future<NovelDetail?> loadDetailFromCache(String pathWord) async => null;
  @override
  Future<List<NovelVolume>?> loadVolumesFromCache(String pathWord) async =>
      null;
  @override
  Future<NovelDetail> loadDetail(
    String pathWord, {
    bool refresh = false,
  }) async => const NovelDetail(book: _book);
  @override
  Future<List<NovelVolume>> loadVolumes(
    String pathWord, {
    bool refresh = false,
  }) async => _volumes;
  @override
  Future<NovelVolumeDetail> loadVolumeDetail(
    String pathWord,
    String id, {
    bool refresh = false,
  }) async {
    loads.add(id);
    return NovelVolumeDetail(
      book: _book,
      volume: NovelVolume(
        id: id,
        name: id,
        contents: const [
          NovelContentEntry(name: '第一章', contentType: 1),
          NovelContentEntry(name: '插图', contentType: 2, content: 'image'),
          NovelContentEntry(name: '第二章', contentType: 1),
        ],
      ),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected repository $invocation');
}

class _Store implements NovelReadingStore {
  NovelReadingProgress? progress = _progress('v2');
  @override
  Future<NovelReadingProgress?> readProgress(String pathWord) async => progress;
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected history $invocation');
}

class _DownloadStore implements NovelDownloadStore {
  @override
  String? get rootPath => null;
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected download IO $invocation');
}

class _Downloads extends ChangeNotifier implements NovelDownloadManager {
  @override
  List<NovelDownloadTask> get tasks => const [];
  @override
  Set<String> localVolumeIds(String pathWord) => const {};
  @override
  bool isVolumeDownloaded(String pathWord, String id) => false;
  @override
  bool isVolumeQueued(String pathWord, String id) => false;
  @override
  NovelDownloadTask? taskFor(String pathWord, String id) => null;
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected downloads $invocation');
}

class _Harness {
  final repository = _Repository();
  final store = _Store();
  final bookmarkStore = NovelBookmarkStore.forTesting(
    prefs: SharedPreferences.getInstance(),
  );
  late GoRouter router;
  NovelReaderExtra? opened;
  String? openedVolume;

  Future<void> pump(WidgetTester tester, {ThemeData? theme}) async {
    final downloads = _Downloads();
    router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) =>
              const NovelDetailPage(pathWord: 'book', initialBook: _book),
        ),
        GoRoute(
          path: '/reader/:pathWord/:volumeId',
          name: AppRoutes.novelReader,
          builder: (_, state) {
            opened = state.extra is NovelReaderExtra
                ? state.extra as NovelReaderExtra
                : null;
            openedVolume = state.pathParameters['volumeId'];
            return const Scaffold(body: Text('阅读目标'));
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    addTearDown(downloads.dispose);
    addTearDown(bookmarkStore.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          userManagerProvider.overrideWithValue(UserManager()),
          novelApiProvider.overrideWithValue(_Api()),
          novelRepositoryProvider.overrideWithValue(repository),
          novelReadingStoreProvider.overrideWithValue(store),
          novelDownloadStoreProvider.overrideWithValue(_DownloadStore()),
          novelDownloadManagerProvider.overrideWithValue(downloads),
          novelBookmarkStoreProvider.overrideWithValue(bookmarkStore),
        ],
        child: wrapWithApp(
          Router.withConfig(config: router),
          wrapInScaffold: false,
          theme: theme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }
}

Finder _key(String value) => find.byKey(ValueKey(value));
Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() async {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({
      'reader_novel_detail_list_layout': true,
    });
    await UserManager().init(persistMigrations: false);
    await ReaderSettings().initFromPrefs(await SharedPreferences.getInstance());
  });
  tearDown(teardownSecureCredentialStoreForTest);

  testWidgets('窄屏墨线小说详情封面含实影为 120×160，标题有手绘槽位', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final theme = InkTheme.apply(ThemeData.dark());
    await _Harness().pump(tester, theme: theme);
    final resumeLabel = find.descendant(
      of: find.byType(FloatingActionButton),
      matching: find.text('v2'),
    );
    expect(
      tester.renderObject<RenderParagraph>(resumeLabel).text.style?.color,
      theme.extension<InkTheme>()!.ink,
    );
    expect(tester.getSize(find.byType(ComicCardSurface)), const Size(120, 160));
    expect(
      tester.widget<InkIllustration>(find.byType(InkIllustration)).slot,
      'novel.detail.title',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('小说详情只统计本书的段落书签，取消保留、确认删除整组', (tester) async {
    final h = _Harness();
    await h.bookmarkStore.toggle(progress: _progress('v1'));
    await h.bookmarkStore.toggle(progress: _progress('v2'));
    await h.bookmarkStore.toggle(
      progress: _progress('v1').copyWith(pathWord: 'other'),
    );
    await h.pump(tester);
    final button = _key('novel_detail_bookmark');
    expect(tester.widget<IconButton>(button).tooltip, '取消书签');
    await _tap(tester, button);
    expect(find.text('该作品有 2 条书签，取消书签会一并删除。'), findsOneWidget);
    await _tap(tester, find.widgetWithText(TextButton, '取消'));
    expect(h.bookmarkStore.bookmarks, hasLength(3));
    expect(h.bookmarkStore.hasGroup('book'), isTrue);
    expect(find.text('已取消书签'), findsNothing);

    await _tap(tester, button);
    await _tap(tester, find.widgetWithText(FilledButton, '删除'));
    expect(h.bookmarkStore.groups.single.pathWord, 'other');
    expect(h.bookmarkStore.bookmarks.single.pathWord, 'other');
    expect(tester.widget<IconButton>(button).tooltip, '添加书签');
    expect(find.text('已取消书签'), findsOneWidget);
  });

  testWidgets('小说详情在删除确认期间卸载，不再删除书签组', (tester) async {
    final h = _Harness();
    await h.bookmarkStore.toggle(progress: _progress('v1'));
    await h.pump(tester);
    await _tap(tester, _key('novel_detail_bookmark'));
    // 弹窗在根 Navigator 上，替换内层路由只卸载其下的详情页。
    h.router.go('/reader/book/v1');
    await tester.pumpAndSettle();
    expect(find.byType(NovelDetailPage, skipOffstage: false), findsNothing);
    await _tap(tester, find.widgetWithText(FilledButton, '删除'));
    expect(h.bookmarkStore.hasGroup('book'), isTrue);
    expect(h.bookmarkStore.bookmarks.single.volumeId, 'v1');
    expect(find.text('已取消书签'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('在线卷按需展开不进阅读，当前章路由保留真实原始索引和续读', (tester) async {
    final h = _Harness();
    await h.pump(tester);
    expect(h.repository.loads, isEmpty);
    await _tap(tester, _key('novel-volume-v2'));
    expect(h.opened, isNull);
    expect(h.repository.loads, ['v2']);
    await _tap(tester, _key('novel-chapter-v2-2-0'));
    expect(h.openedVolume, 'v2');
    expect(h.opened!.entryIndex, 2);
    expect(h.opened!.resume, isTrue);
  });

  testWidgets('点击其他章节从章首进入，不恢复旧卷进度', (tester) async {
    final h = _Harness();
    await h.pump(tester);
    await _tap(tester, _key('novel-volume-v2'));
    await _tap(tester, _key('novel-chapter-v2-0-0'));
    expect(h.opened!.entryIndex, 0);
    expect(h.opened!.initialParagraphIndex, 0);
    expect(h.opened!.resume, isFalse);
  });

  testWidgets('阅读返回后开启的定位跟随新卷新章', (tester) async {
    await ReaderSettings().setNovelAutoLocateLastReadChapter(true);
    final h = _Harness();
    await h.pump(tester);
    await _tap(tester, _key('novel-chapter-v2-2-0'));
    h.store.progress = _progress('v3', index: 0);
    h.router.pop();
    await tester.pumpAndSettle();
    expect(_key('novel-chapter-v3-0-0'), findsOneWidget);
    expect(_key('novel-chapter-v2-2-0'), findsNothing);
    expect(h.repository.loads, ['v2', 'v3']);
  });

  testWidgets('列表长按仍进入下载选择态，不误进入阅读器', (tester) async {
    final h = _Harness();
    await h.pump(tester);
    await tester.ensureVisible(_key('novel-volume-v1'));
    await tester.longPress(_key('novel-volume-v1'));
    await tester.pumpAndSettle();
    expect(find.text('已选 1 卷'), findsOneWidget);
    expect(h.repository.loads, isEmpty);
    expect(h.opened, isNull);
  });
}
