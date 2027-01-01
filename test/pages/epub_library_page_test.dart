import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kira/models/novel.dart';
import 'package:kira/pages/epub_library_page.dart';
import 'package:kira/pages/epub_series_detail_page.dart';
import 'package:kira/pages/novel_reader_page.dart';
import 'package:kira/providers/epub_providers.dart';
import 'package:kira/providers/local_bookshelf_providers.dart';
import 'package:kira/repositories/epub_grouping_store.dart';
import 'package:kira/repositories/epub_library.dart';
import 'package:kira/routing/app_router.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/widgets/app_loading_indicator.dart';
import 'package:kira/widgets/epub_import_fab.dart';
import 'package:kira/widgets/novel_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

final _book = EpubBook(id: 'epub-${'1' * 64}', title: '离线读物', author: '本地作者');

class _LinkPicker extends EpubLinkedSourceAccess {
  @override
  bool get supported => true;

  List<EpubFileSelection>? files;
  final discarded = <String>[];
  final linked = <String>[];
  Completer<List<EpubFileSelection>>? pickerGate;

  @override
  Future<List<EpubFileSelection>> pick(String title) async {
    if (pickerGate case final gate?) return gate.future;
    return files ?? await super.pick(title);
  }

  @override
  Future<EpubLink> linkSelection(String ticket) async {
    linked.add(ticket);
    return const EpubLink(EpubLinkKind.android, 'content://test/document/epub');
  }

  @override
  Future<void> discardSelection(Iterable<String> tickets) async {
    discarded.addAll(tickets);
  }
}

class _Library extends EpubLibrary {
  _Library() : this._(_LinkPicker());
  _Library._(this.links) : super(linkedSources: links);

  final _LinkPicker links;
  final importedLinks = <EpubLink>[];
  final books = <EpubBook>[];
  final deleted = <String>[];
  final deletedOriginals = <String>[];
  final importedNames = <String>[];
  final importResults = <String, EpubBook>{};
  final rejected = <String>{};
  final undeletable = <String>{};
  Completer<void>? importGate;
  Completer<void>? deleteGate;
  EpubException? listError;
  int listCalls = 0;

  @override
  Future<List<EpubBook>> listBooks() async {
    listCalls++;
    if (listError case final error?) throw error;
    return List.of(books);
  }

  @override
  Future<File?> coverFile(String id) async => null;

  @override
  Future<void> deleteBook(String id, {bool deleteOriginal = false}) async {
    deleted.add(id);
    if (deleteOriginal) deletedOriginals.add(id);
    await deleteGate?.future;
    if (undeletable.contains(id)) throw const EpubException(EpubError.io);
    books.removeWhere((book) => book.id == id);
  }

  @override
  Future<EpubBook> importLink(EpubLink link, {required String fileName}) async {
    importedLinks.add(link);
    final book = EpubBook(
      id: 'epub-${'2' * 64}',
      title: '链接读物',
      isLinked: true,
    );
    books.add(book);
    return book;
  }

  @override
  Future<EpubBook> importFile(String path, {required String fileName}) async {
    importedNames.add(fileName);
    await importGate?.future;
    if (rejected.contains(fileName)) {
      throw const EpubException(EpubError.corrupted);
    }
    final book = importResults[fileName] ?? _book;
    if (!books.any((existing) => existing.id == book.id)) books.add(book);
    return book;
  }
}

class _ReaderSource extends EpubNovelReaderSource {
  _ReaderSource(super.library);

  final reads = <(String, String)>[];

  @override
  Future<List<NovelVolume>> loadVolumes(String pathWord) async => const [];

  @override
  Future<NovelVolumeContent?> loadContent(
    String pathWord,
    String volumeId, {
    bool refresh = false,
    bool cachedOnly = false,
  }) async {
    reads.add((pathWord, volumeId));
    throw const EpubException(EpubError.notFound);
  }
}

final class _PickedFile extends PlatformFile {
  _PickedFile(this.name, {this.unavailable = false});

  @override
  final String name;
  final bool unavailable;

  @override
  Uri get uri =>
      unavailable ? Uri.parse('content://test/book') : File(name).absolute.uri;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Picker extends FilePickerPlatform {
  List<PlatformFile> selected = [];
  FileType? requestedType;
  List<String>? requestedExtensions;

  @override
  Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    requestedType = type;
    requestedExtensions = allowedExtensions;
    return selected;
  }
}

Future<void> _pumpLibrary(
  WidgetTester tester,
  _Library library, {
  GoRouter? router,
  EpubNovelReaderSource? source,
  Locale locale = const Locale('zh'),
  ThemeData? theme,
  TransitionBuilder? builder,
}) async {
  if (router != null) {
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      router.dispose();
    });
  }
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        epubLibraryProvider.overrideWithValue(library),
        if (source != null) epubReaderSourceProvider.overrideWithValue(source),
      ],
      child: wrapWithApp(
        router == null
            ? const EpubLibraryPage()
            : Router.withConfig(config: router),
        wrapInScaffold: false,
        locale: locale,
        theme: theme,
        builder: builder,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _chooseCopy(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(FloatingActionButton, '导入 EPUB'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('复制'));
}

void main() {
  late _Library library;
  late _Picker picker;
  late FilePickerPlatform previousPicker;

  setUp(() {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({});
    library = _Library();
    picker = _Picker();
    previousPicker = FilePickerPlatform.instance;
    FilePickerPlatform.instance = picker;
  });

  tearDown(() {
    FilePickerPlatform.instance = previousPicker;
    teardownSecureCredentialStoreForTest();
  });

  testWidgets('书库首次加载在剩余空间居中放大，完成后移除动画', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [epubLibraryProvider.overrideWithValue(library)],
        child: wrapWithApp(const EpubLibraryPage(), wrapInScaffold: false),
      ),
    );
    final loading = find.byType(AppLoadingIndicator);
    expect(tester.getSize(loading), const Size.square(112));
    expect(
      tester.getCenter(loading),
      tester.getCenter(find.byType(CustomScrollView)),
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pumpAndSettle();
    expect(loading, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('墨线导入按钮使用纸面底色，文字和进度圈均为墨色', (tester) async {
    final theme = InkTheme.apply(ThemeData.light());
    final ink = theme.extension<InkTheme>()!;
    await tester.pumpWidget(
      wrapWithApp(
        const EpubImportFab(onPressed: null, importing: true),
        theme: theme,
      ),
    );
    final surface = tester.widget<Material>(
      find.descendant(
        of: find.byType(FloatingActionButton),
        matching: find.byType(Material),
      ),
    );
    expect(surface.color, ink.paper);
    expect(
      tester
          .renderObject<RenderParagraph>(find.text('导入 EPUB'))
          .text
          .style
          ?.color,
      ink.ink,
    );
    expect(
      tester
          .widget<CircularProgressIndicator>(
            find.byType(CircularProgressIndicator),
          )
          .color,
      ink.ink,
    );
  });

  testWidgets('书架多选合并包含系列全部卷，可选已有名称且取消不写入', (tester) async {
    final first = EpubBook(id: 'epub-${'3' * 64}', title: '系列 2');
    final second = EpubBook(id: 'epub-${'4' * 64}', title: '系列 10');
    library.books.addAll([first, second, _book]);
    await _pumpLibrary(tester, library);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(EpubLibraryPage)),
    );
    expect(container.read(localBookshelfTotalProvider), 2);
    expect(find.byType(NovelBookCard), findsNWidgets(2));
    await tester.longPress(find.text('系列'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, AppGlyph.mergeOutlined),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.text(_book.title));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('合并'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(EpubGroupingStore.preferenceKey), isFalse);
    expect(find.byType(NovelBookCard), findsNWidgets(2));
    await tester.tap(find.byTooltip('合并'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('选择已有书名'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, '系列'));
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('epub-group-name'));
    expect(tester.widget<TextFormField>(field).controller!.text, '系列');
    await tester.enterText(field, '');
    await tester.tap(find.widgetWithText(FilledButton, '合并'));
    await tester.pumpAndSettle();
    expect(find.text('请输入书名'), findsOneWidget);
    await tester.enterText(field, '手动小说');
    await tester.tap(find.widgetWithText(FilledButton, '合并'));
    await tester.pumpAndSettle();
    expect(find.byType(NovelBookCard), findsOneWidget);
    expect(find.text('手动小说'), findsOneWidget);
    expect(container.read(localBookshelfTotalProvider), 1);
    expect(find.byTooltip('合并'), findsNothing);
    final group = (await EpubGroupingStore().groupBooks(library.books)).single;
    expect(group.title, '手动小说');
    expect(group.books.map((book) => book.id), [first.id, second.id, _book.id]);
    expect(library.deleted, isEmpty);
    expect(library.importedNames, isEmpty);
    expect(library.books, [first, second, _book]);
  });

  testWidgets('窄屏大字体合并工具栏和弹窗无溢出', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    library.books.addAll([
      _book,
      EpubBook(id: 'epub-${'5' * 64}', title: '另一本很长的小说名称'),
    ]);
    await _pumpLibrary(
      tester,
      library,
      theme: ThemeData.dark(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: const TextScaler.linear(2),
          disableAnimations: true,
        ),
        child: child!,
      ),
    );
    await tester.longPress(find.text(_book.title));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('全选'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('合并'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('批量导入互不阻塞，自动分组且不打开阅读器', (tester) async {
    final eighth = EpubBook(id: 'epub-${'8' * 64}', title: '示例作品 8');
    final twelfth = EpubBook(id: 'epub-${'c' * 64}', title: '示例作品 12');
    library.importResults.addAll({'8.EPUB': eighth, '12.epub': twelfth});
    library.rejected.add('broken.epub');
    final visits = <(String, String, bool)>[];
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const EpubLibraryPage()),
        GoRoute(
          name: AppRoutes.novelReader,
          path: '/novel-reader/:pathWord/:volumeId',
          builder: (_, state) {
            final options = state.extra! as NovelReaderExtra;
            visits.add((
              state.pathParameters['pathWord']!,
              state.pathParameters['volumeId']!,
              options.resume,
            ));
            return const Scaffold(body: Text('读器目标'));
          },
        ),
      ],
    );
    await _pumpLibrary(tester, library, router: router);
    expect(find.text('还没有导入 EPUB'), findsOneWidget);

    // 取消文件选择不弹导入方式，也不写入或导航。
    await tester.tap(find.widgetWithText(FloatingActionButton, '导入 EPUB'));
    await tester.pumpAndSettle();
    expect(find.text('导入方式'), findsNothing);
    expect(library.importedNames, isEmpty);
    expect(visits, isEmpty);

    picker.selected = [
      _PickedFile('8.EPUB'),
      _PickedFile('broken.epub'),
      _PickedFile('missing.epub', unavailable: true),
      _PickedFile('not-a-book.zip'),
      _PickedFile('12.epub'),
    ];
    library.importGate = Completer<void>();
    expect(find.byIcon(AppGlyph.importBooks), findsOneWidget);
    await _chooseCopy(tester);
    await tester.pump();
    await tester.pump();
    expect(picker.requestedType, FileType.custom);
    expect(picker.requestedExtensions, ['epub']);
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .semanticsLabel,
      '正在导入 EPUB（1/5）…',
    );
    expect(library.importedNames, ['8.EPUB']);
    expect(visits, isEmpty);

    library.importGate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('已处理 5 个文件，3 个导入失败'), findsOneWidget);
    expect(find.textContaining('broken.epub\nEPUB 格式无效'), findsOneWidget);
    expect(find.textContaining('missing.epub\n无法读取所选文件'), findsOneWidget);
    expect(find.textContaining('not-a-book.zip\n请选择 .epub 文件'), findsOneWidget);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    expect(visits, isEmpty);
    expect(find.byType(NovelBookCard), findsOneWidget);
    expect(find.text('示例作品'), findsOneWidget);
    expect(find.text('2 卷'), findsNothing);
    expect(library.importedNames, ['8.EPUB', 'broken.epub', '12.epub']);
    expect(library.books, [eighth, twelfth]);

    picker.selected = [_PickedFile('8.EPUB')];
    await _chooseCopy(tester);
    await tester.pumpAndSettle();
    expect(visits, isEmpty);
    expect(library.importedNames.last, '8.EPUB');
    expect(library.books, [eighth, twelfth]);
    expect(find.text('2 卷'), findsNothing);
  });

  for (final covered in [false, true]) {
    testWidgets('导入中${covered ? '打开其他弹层' : '切走书库标签'}，失败只提示首个原因', (
      tester,
    ) async {
      final active = ValueNotifier(true);
      addTearDown(active.dispose);
      picker.selected = [_PickedFile('broken.epub'), _PickedFile('other.zip')];
      library.rejected.add('broken.epub');
      library.importGate = Completer<void>();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [epubLibraryProvider.overrideWithValue(library)],
          child: wrapWithApp(
            ValueListenableBuilder(
              valueListenable: active,
              builder: (_, enabled, child) =>
                  TickerMode(enabled: enabled, child: child!),
              child: const EpubLibraryPage(),
            ),
            wrapInScaffold: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _chooseCopy(tester);
      await tester.pump(const Duration(milliseconds: 300));
      expect(library.importedNames, ['broken.epub']);
      if (covered) {
        unawaited(
          showDialog<void>(
            context: tester.element(find.byType(EpubLibraryPage)),
            builder: (_) => const Dialog(child: Text('其他弹层')),
          ),
        );
      } else {
        active.value = false;
      }
      await tester.pump();
      library.importGate!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byIcon(AppGlyph.errorOutline), findsOneWidget);
      expect(find.text('已处理 2 个文件，2 个导入失败\nEPUB 格式无效或文件已损坏。'), findsOneWidget);
    });
  }

  testWidgets('链接模式不走复制，混合删除只给链接传原文件选项且每次重置', (tester) async {
    const link = EpubLink(EpubLinkKind.android, 'content://test/document/epub');
    library.links.files = [(name: '链接.epub', path: null, ticket: 'one')];
    library.books.add(_book);
    await _pumpLibrary(tester, library);
    await tester.tap(find.widgetWithText(FloatingActionButton, '导入 EPUB'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('链接'));
    await tester.pumpAndSettle();
    expect(library.importedLinks.single.token, link.token);
    expect(library.links.linked, ['one']);
    expect(library.links.discarded, ['one']);
    expect(library.importedNames, isEmpty);
    final linked = library.books.singleWhere((book) => book.isLinked);
    await tester.longPress(find.text(linked.title));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_book.title));
    await tester.pumpAndSettle();

    final checkbox = find.widgetWithText(CheckboxListTile, '删除原文件');
    Future<void> openDialog() async {
      await tester.tap(find.byTooltip('删除'));
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(checkbox).value, isFalse);
      await tester.tap(find.text('删除原文件'));
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(checkbox).value, isTrue);
    }

    await openDialog();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(library.deleted, isEmpty);
    await openDialog();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(library.deleted, unorderedEquals([linked.id, _book.id]));
    expect(library.deletedOriginals, [linked.id]);
    expect(library.books, isEmpty);
  });

  testWidgets('文件选择完成前不显示方式，取消方式时释放选择且不导入', (tester) async {
    final gate = Completer<List<EpubFileSelection>>();
    library.links.pickerGate = gate;
    await _pumpLibrary(tester, library);
    await tester.tap(find.widgetWithText(FloatingActionButton, '导入 EPUB'));
    await tester.pumpAndSettle();
    expect(find.text('导入方式'), findsNothing);
    expect(library.links.discarded, isEmpty);
    gate.complete([(name: '已选.epub', path: null, ticket: 'cancelled')]);
    await tester.pumpAndSettle();
    expect(find.text('导入方式'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    expect(library.importedLinks, isEmpty);
    expect(library.importedNames, isEmpty);
    expect(library.links.linked, isEmpty);
    expect(library.links.discarded, ['cancelled']);
  });

  testWidgets('单卷和多卷共用封面卡片，点击都进入作品详情', (tester) async {
    final eighth = EpubBook(
      id: 'epub-${'8' * 64}',
      title: '示例作品 8',
      author: '作者',
    );
    final twelfth = EpubBook(
      id: 'epub-${'c' * 64}',
      title: '示例作品 12',
      author: '作者',
    );
    final special = EpubBook(
      id: 'epub-${'d' * 64}',
      title: '示例作品 SS',
      author: '作者',
    );
    library.books.addAll([special, twelfth, eighth, _book]);
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const EpubLibraryPage()),
        GoRoute(
          path: '/epub-series/:bookId',
          name: AppRoutes.epubSeries,
          builder: (_, state) =>
              Scaffold(body: Text(state.pathParameters['bookId']!)),
        ),
        GoRoute(
          path: '/novel-reader/:pathWord/:volumeId',
          name: AppRoutes.novelReader,
          builder: (_, state) {
            final extra = state.extra! as NovelReaderExtra;
            return Scaffold(
              body: Text('${state.pathParameters['pathWord']}:${extra.resume}'),
            );
          },
        ),
      ],
    );
    await _pumpLibrary(tester, library, router: router);
    expect(find.byType(SliverGrid), findsOneWidget);
    expect(find.byType(NovelBookCard), findsNWidgets(2));
    expect(find.text('3 卷'), findsNothing);
    expect(find.text('作者'), findsOneWidget);
    expect(find.text('第 8 卷'), findsNothing);
    expect(
      tester.getTopLeft(find.text('示例作品')).dy,
      tester.getTopLeft(find.text(_book.title)).dy,
    );

    await tester.tap(find.text('示例作品'));
    await tester.pumpAndSettle();
    expect(find.text(eighth.id), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text(_book.title));
    await tester.pumpAndSettle();
    expect(find.text(_book.id), findsOneWidget);
    expect(find.text('${_book.id}:true'), findsNothing);
  });

  testWidgets('单卷默认显示列表简介详情，切换网格阅读后返回同一详情', (tester) async {
    final book = EpubBook(
      id: _book.id,
      title: _book.title,
      author: _book.author,
      publisher: '书内出版社',
      description: '单卷也能看到书内简介。',
    );
    library.books.add(book);
    NovelReaderExtra? readerOptions;
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const EpubLibraryPage()),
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
            readerOptions = state.extra! as NovelReaderExtra;
            return const Scaffold(body: Text('阅读页'));
          },
        ),
      ],
    );
    await _pumpLibrary(tester, library, router: router);
    await tester.tap(find.text(book.title));
    await tester.pumpAndSettle();
    expect(find.byType(EpubSeriesDetailPage), findsOneWidget);
    expect(find.text('单卷也能看到书内简介。'), findsOneWidget);
    expect(find.text('书内出版社'), findsOneWidget);
    expect(find.byTooltip('出版社：书内出版社'), findsOneWidget);
    expect(find.text('简介'), findsNothing);
    expect(find.byTooltip('选择简介分卷'), findsNothing);
    expect(readerOptions, isNull);
    // 详情默认是列表；先通过实际工具栏切换到网格，再验证卷卡阅读。
    expect(find.byKey(ValueKey(book.id)), findsNothing);
    await tester.tap(find.byTooltip('切换为网格布局'));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey(book.id)), findsOneWidget);
    await tester.tap(find.byKey(ValueKey(book.id)));
    await tester.pumpAndSettle();
    expect(find.text('阅读页'), findsOneWidget);
    expect(readerOptions!.resume, isTrue);
    expect(readerOptions!.noDetailBelow, isFalse);
    router.pop();
    await tester.pumpAndSettle();
    expect(find.byType(EpubSeriesDetailPage), findsOneWidget);
    expect(find.text('单卷也能看到书内简介。'), findsOneWidget);
    expect(find.byTooltip('切换为列表布局'), findsOneWidget);
    expect(find.byKey(ValueKey(book.id)), findsOneWidget);
    expect(library.deleted, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('删除需二次确认，取消保留书籍，确认移除列表项', (tester) async {
    library.books.add(_book);
    await _pumpLibrary(tester, library);
    expect(find.text(_book.author), findsOneWidget);

    await tester.longPress(find.text(_book.title));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    await tester.tap(find.byTooltip('删除'));
    await tester.pumpAndSettle();
    expect(find.textContaining('确定删除选中的 1 部作品'), findsOneWidget);
    expect(find.byType(CheckboxListTile), findsNothing);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(library.deleted, isEmpty);
    expect(find.text(_book.title), findsOneWidget);

    await tester.tap(find.byTooltip('删除'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(library.deleted, [_book.id]);
    expect(find.text(_book.title), findsNothing);
    expect(find.text('还没有导入 EPUB'), findsOneWidget);
  });

  testWidgets('可多选、全选和取消，确认后按作品删除所有已导入卷', (tester) async {
    final eighth = EpubBook(id: 'epub-${'8' * 64}', title: '系列 8');
    final twelfth = EpubBook(id: 'epub-${'c' * 64}', title: '系列 12');
    final keep = EpubBook(id: 'epub-${'f' * 64}', title: '保留作品');
    library.books.addAll([eighth, twelfth, _book, keep]);
    await _pumpLibrary(tester, library);

    final delete = find.widgetWithIcon(IconButton, AppGlyph.delete);
    await tester.longPress(find.text('系列'));
    await tester.pumpAndSettle();
    expect(find.text('导入 EPUB'), findsNothing);
    expect(find.text('已选 1 部'), findsOneWidget);

    await tester.tap(find.byTooltip('全选'));
    await tester.pumpAndSettle();
    expect(find.text('已选 3 部'), findsOneWidget);
    expect(find.byIcon(AppGlyph.check), findsNWidgets(3));
    await tester.tap(find.byTooltip('取消全选'));
    await tester.pumpAndSettle();
    expect(find.text('已选 0 部'), findsOneWidget);
    expect(find.byIcon(AppGlyph.circle), findsNWidgets(3));

    await tester.tap(find.text('系列'));
    await tester.tap(find.text(_book.title));
    await tester.pumpAndSettle();
    expect(find.text('已选 2 部'), findsOneWidget);
    expect(find.byIcon(AppGlyph.check), findsNWidgets(2));
    await tester.tap(delete);
    await tester.pumpAndSettle();
    expect(find.textContaining('系列的所有已导入分卷都会删除'), findsOneWidget);
    expect(library.deleted, isEmpty);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('已选 2 部'), findsOneWidget);
    expect(library.deleted, isEmpty);

    await tester.tap(delete);
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(library.deleted, unorderedEquals([eighth.id, twelfth.id, _book.id]));
    expect(library.books, [keep]);
    expect(library.listCalls, 2);
    expect(find.text('导入 EPUB'), findsOneWidget);
    expect(find.text('已删除 2 部作品'), findsOneWidget);
    expect(find.text(keep.title), findsOneWidget);
  });

  testWidgets('部分删除失败时继续处理其他作品并保留失败项', (tester) async {
    final other = EpubBook(id: 'epub-${'f' * 64}', title: '另一部作品');
    library.books.addAll([_book, other]);
    // The name of the first work sorts before the second one.
    library.undeletable.add(other.id);
    library.deleteGate = Completer<void>();
    await _pumpLibrary(tester, library);

    await tester.longPress(find.text(_book.title));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('全选'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('删除'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(library.deleted, [other.id]);
    expect(
      tester
          .widget<IconButton>(find.widgetWithIcon(IconButton, AppGlyph.delete))
          .onPressed,
      isNull,
    );
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    library.deleteGate!.complete();
    await tester.pumpAndSettle();
    expect(library.deleted, [other.id, _book.id]);
    expect(library.books, [other]);
    expect(find.text('所选 2 个 EPUB 文件中，1 个删除失败'), findsOneWidget);
    expect(find.text('${other.title}\n无法读取或写入本地书籍文件。'), findsOneWidget);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    expect(find.text(_book.title), findsNothing);
    expect(find.text(other.title), findsOneWidget);
  });

  testWidgets('卡片只显示作品和作者，不显示单卷或系列的时间且保持对齐', (tester) async {
    const dated = EpubBook(
      id: 'dated',
      title: '有日期',
      author: '独立作者',
      publicationDate: '2024-06-18',
    );
    const undated = EpubBook(id: 'undated', title: '无日期无作者');
    const first = EpubBook(
      id: 'first',
      title: '系列 8',
      publicationDate: '2020-09',
    );
    const latest = EpubBook(
      id: 'latest',
      title: '系列 12',
      author: '系列作者',
      publicationDate: '2022',
    );
    const special = EpubBook(
      id: 'special',
      title: '系列 SS',
      publicationDate: '2025',
    );
    library.books.addAll([latest, first, special, dated, undated]);
    await _pumpLibrary(tester, library);

    expect(find.text('独立作者'), findsOneWidget);
    expect(find.text('系列作者'), findsOneWidget);
    expect(find.text('2024-06-18'), findsNothing);
    expect(find.byTooltip('出版日期：2024-06-18'), findsNothing);
    expect(find.text('2022'), findsNothing);
    expect(find.byTooltip('最新卷出版日期：2022'), findsNothing);
    expect(find.text('2020-09'), findsNothing);
    expect(find.text('2025'), findsNothing);
    expect(find.text('3 卷'), findsNothing);
    for (final card in tester.widgetList<NovelBookCard>(
      find.byType(NovelBookCard),
    )) {
      expect(card.footerText, isNull);
      expect(card.footerLabel, isNull);
      expect(card.reserveFooterLine, isFalse);
    }
    final undatedCard = find.ancestor(
      of: find.text(undated.title),
      matching: find.byType(NovelBookCard),
    );
    expect(tester.widget<NovelBookCard>(undatedCard).footerText, isNull);
    expect(tester.widget<NovelBookCard>(undatedCard).subtitle, isEmpty);
    expect(
      tester.getTopLeft(find.text(undated.title)).dy,
      closeTo(tester.getTopLeft(find.text(dated.title)).dy, 0.01),
    );
    expect(
      tester.getTopLeft(find.text('系列')).dy,
      closeTo(tester.getTopLeft(find.text(dated.title)).dy, 0.01),
    );
  });

  testWidgets('横屏深色大字下返回退出多选，不移除书籍', (tester) async {
    tester.view.physicalSize = const Size(812, 375);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    library.books.add(_book);
    await _pumpLibrary(
      tester,
      library,
      theme: ThemeData.dark(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: const TextScaler.linear(1.8),
          disableAnimations: true,
        ),
        child: child!,
      ),
    );
    await tester.longPress(find.text(_book.title));
    await tester.pumpAndSettle();
    expect(find.text('已选 1 部'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('已选 1 部'), findsNothing);
    expect(find.text('多选'), findsNothing);
    expect(
      find.widgetWithText(FloatingActionButton, '导入 EPUB'),
      findsOneWidget,
    );
    expect(library.deleted, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('没有 extra 的读器路由按路径注入并复用本地阅读源', (tester) async {
    final source = _ReaderSource(library);
    final router = createAppRouter();
    router.go('/novel-reader/${_book.id}/book');
    await _pumpLibrary(tester, library, router: router, source: source);

    NovelReaderPage reader() => tester.widget(find.byType(NovelReaderPage));
    expect(reader().source, same(source));
    expect(reader().resume, isTrue);
    expect(source.reads, [(_book.id, 'book')]);
    expect(find.text('本地书籍文件不存在，请重新导入。'), findsOneWidget);

    router.refresh();
    await tester.pumpAndSettle();
    expect(reader().source, same(source));
    expect(source.reads, [(_book.id, 'book')]);
  });

  testWidgets('独立本地书库用繁体显示真实错误与重试', (tester) async {
    library.listError = const EpubException(EpubError.io);
    final router = createAppRouter();
    router.go('/epub-library');
    await _pumpLibrary(
      tester,
      library,
      router: router,
      locale: const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
    );
    expect(router.state.uri.path, '/epub-library');
    expect(find.text('本機書庫'), findsOneWidget);
    expect(find.text('無法讀取或寫入本機書籍檔案。'), findsOneWidget);

    library.listError = null;
    await tester.tap(find.text('重試'));
    await tester.pumpAndSettle();
    expect(find.text('尚未匯入 EPUB'), findsOneWidget);
  });
}
