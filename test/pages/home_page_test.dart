import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kira/models/comic.dart' hide Theme;
import 'package:kira/models/user_manager.dart';
import 'package:kira/pages/home_page.dart';
import 'package:kira/providers/repository_providers.dart';
import 'package:kira/repositories/manga_home_repository.dart';
import 'package:kira/routing/app_router.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/utils/cover_brightness_filter.dart';
import 'package:kira/widgets/app_hero.dart';
import 'package:kira/widgets/comic_card_surface.dart';
import 'package:kira/widgets/comic_hero_tags.dart';
import 'package:kira/widgets/cover_image.dart';
import 'package:kira/widgets/section_header.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

class _HomeRepository extends MangaHomeRepository {
  @override
  Future<MangaHomeData?> loadAFromCache() async => null;

  @override
  Future<MangaHomeData> loadA() async =>
      const MangaHomeData(home: MangaHome(), ranking: []);

  final data = CopyMangaHomeData(
    home: CopyMangaHome(
      recComics: [Comic(name: '测试作品', pathWord: 'test', cover: '')],
    ),
  );

  @override
  Future<CopyMangaHomeData?> loadBFromCache() async => data;

  @override
  Future<CopyMangaHomeData> loadB() async => data;
}

class _ControlledHomeRepository extends MangaHomeRepository {
  CopyMangaHomeData? cached;
  CopyMangaHomeData data = const CopyMangaHomeData(home: CopyMangaHome());
  Object? error;
  int calls = 0;

  @override
  Future<CopyMangaHomeData?> loadBFromCache() async => cached;

  @override
  Future<CopyMangaHomeData> loadB() async {
    calls++;
    if (error != null) throw error!;
    return data;
  }
}

class _HotHomeRepository extends MangaHomeRepository {
  _HotHomeRepository({int rankingCount = 21})
    : data = MangaHomeData(
        home: MangaHome(
          recommendations: [
            for (var i = 0; i < 3; i++)
              Comic(name: '推荐作品$i', pathWord: 'recommend-$i', cover: ''),
          ],
        ),
        ranking: [
          for (var i = 0; i < rankingCount; i++)
            Comic(name: '排行作品$i', pathWord: 'ranking-$i', cover: ''),
        ],
      );

  final MangaHomeData data;
  int calls = 0;

  @override
  Future<MangaHomeData?> loadAFromCache() async => data;

  @override
  Future<MangaHomeData> loadA() async {
    calls++;
    return data;
  }
}

void main() {
  setUp(() async {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({
      'manga_home_source': 'copy',
      'banner_visible': false,
    });
    await UserManager().init();
  });

  tearDown(teardownSecureCredentialStoreForTest);

  Future<void> mount(
    WidgetTester tester, {
    double textScale = 1,
    Size size = const Size(375, 800),
    double? contentWidth,
    ThemeData? theme,
    MangaHomeRepository? repository,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Widget home = contentWidth == null
        ? const HomePage()
        : Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: contentWidth, child: const HomePage()),
          );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mangaHomeRepositoryProvider.overrideWithValue(
            repository ?? _HomeRepository(),
          ),
        ],
        child: wrapWithApp(
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                disableAnimations: true,
                textScaler: TextScaler.linear(textScale),
              ),
              child: home,
            ),
          ),
          theme: theme,
          wrapInScaffold: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  for (final brightness in Brightness.values) {
    testWidgets('漫绘 $brightness 首页专题入口使用纸面与墨线外框，不铺灰底', (tester) async {
      final theme = InkTheme.apply(ThemeData(brightness: brightness));
      final ink = theme.extension<InkTheme>()!;
      await mount(tester, theme: theme);
      final entry = tester.widget<Material>(
        find
            .ancestor(of: find.text('专题'), matching: find.byType(Material))
            .first,
      );
      expect(entry.color, ink.paper);
      expect(entry.shape, theme.cardTheme.shape);
      final shape = entry.shape! as RoundedRectangleBorder;
      expect(shape.borderRadius, BorderRadius.zero);
      expect(shape.side.color, ink.border);
      expect(shape.side.width, greaterThan(0));
    });

    testWidgets('默认 $brightness 首页专题入口保留原底色和圆角', (tester) async {
      final theme = ThemeData(brightness: brightness);
      await mount(tester, theme: theme);
      final entry = tester.widget<Material>(
        find
            .ancestor(of: find.text('专题'), matching: find.byType(Material))
            .first,
      );
      expect(entry.color, theme.colorScheme.surfaceBright);
      expect(entry.borderRadius, BorderRadius.circular(12));
      expect(entry.shape, isNull);
    });

    testWidgets('墨线 $brightness 首页切源前后保留纸面、描边、硬影和墨色图文', (tester) async {
      final theme = InkTheme.apply(ThemeData(brightness: brightness));
      final ink = theme.extension<InkTheme>()!;
      await mount(tester, theme: theme);
      final fab = find.byType(FloatingActionButton);
      for (final source in ['拷贝', '热辣']) {
        final label = find.descendant(of: fab, matching: find.text(source));
        final icon = find.descendant(
          of: fab,
          matching: find.byIcon(AppGlyph.switchSource),
        );
        final material = find.descendant(
          of: fab,
          matching: find.byType(Material),
        );
        final surface = tester.widget<Material>(material);
        expect(surface.color, ink.paper);
        expect(
          (surface.shape! as OutlinedBorder).side,
          BorderSide(color: ink.border, width: 2),
        );
        final frame = tester.widget<DecoratedBox>(
          find.ancestor(of: fab, matching: find.byType(DecoratedBox)).first,
        );
        expect((frame.decoration as BoxDecoration).boxShadow, [
          BoxShadow(color: ink.shadow, offset: const Offset(3, 3)),
        ]);
        expect(
          tester.getSize(fab).height,
          greaterThanOrEqualTo(kMinInteractiveDimension),
        );
        expect(
          tester.renderObject<RenderParagraph>(label).text.style?.color,
          ink.ink,
        );
        expect(IconTheme.of(tester.element(icon)).color, ink.ink);
        await tester.tap(fab);
        await tester.pumpAndSettle();
      }
      expect(find.widgetWithText(FloatingActionButton, '拷贝'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('默认主题的首页切源按钮沿用原有 FAB 样式', (tester) async {
    await mount(tester);
    final button = tester.widget<FloatingActionButton>(
      find.widgetWithText(FloatingActionButton, '拷贝'),
    );
    expect(button.backgroundColor, isNull);
    expect(button.foregroundColor, isNull);
    expect(button.shape, isNull);
    expect(button.heroTag, 'home-source-switch');
    expect(find.byIcon(AppGlyph.switchSource), findsOneWidget);
  });

  for (final layout in [
    (size: const Size(1366, 1024), width: 1286.0, columns: 4),
    (size: const Size(1024, 768), width: 944.0, columns: 3),
    (size: const Size(1024, 1366), width: 1024.0, columns: 4),
  ]) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'hot wide ${layout.size} $brightness uses matching covers and full ranking rows',
        (tester) async {
          await UserManager().setMangaHomeSource('hot');
          await mount(
            tester,
            size: layout.size,
            contentWidth: layout.width,
            theme: ThemeData(brightness: brightness),
            repository: _HotHomeRepository(),
          );

          final gridFinder = find.byType(GridView);
          final grid = tester.widget<GridView>(gridFinder);
          final delegate =
              grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
          expect(delegate.crossAxisCount, layout.columns);
          expect(grid.childrenDelegate.estimatedChildCount, layout.columns * 3);
          expect(find.byType(SliverGrid), findsOneWidget);

          final rankingCover = find.descendant(
            of: find.byType(ComicCard).first,
            matching: find.byType(CoverImage),
          );
          final recommendationCover = find.descendant(
            of: find
                .ancestor(
                  of: find.text('推荐作品0'),
                  matching: find.byType(GestureDetector),
                )
                .first,
            matching: find.byType(CoverImage),
          );
          final coverWidth = tester.getSize(rankingCover).width;
          expect(coverWidth, greaterThan(112));
          expect(coverWidth, lessThanOrEqualTo(150));
          expect(
            tester.getSize(recommendationCover).width,
            closeTo(coverWidth, 0.01),
          );
          expect(tester.widget<Text>(find.text('推荐作品0')).maxLines, 1);
          expect(tester.widget<Text>(find.text('排行作品0')).maxLines, 1);
          final expectedHeight =
              3 * coverWidth / delegate.childAspectRatio +
              2 * delegate.mainAxisSpacing;
          expect(
            tester.getSize(gridFinder).height,
            closeTo(expectedHeight, 0.01),
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  for (final width in [375.0, 700.0]) {
    testWidgets(
      'hot compact branch $width keeps six ranking entries even in a wide window',
      (tester) async {
        await UserManager().setMangaHomeSource('hot');
        await mount(
          tester,
          size: const Size(1366, 1024),
          contentWidth: width,
          repository: _HotHomeRepository(),
        );

        expect(find.byType(GridView), findsNothing);
        final grid = tester.widget<SliverGrid>(find.byType(SliverGrid));
        expect(grid.delegate.estimatedChildCount, 6);
        expect(
          (grid.gridDelegate as SliverGridDelegateWithMaxCrossAxisExtent)
              .maxCrossAxisExtent,
          112,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final count in [2, 6]) {
    testWidgets(
      'hot wide short ranking $count stays within the shared cover size',
      (tester) async {
        await UserManager().setMangaHomeSource('hot');
        await mount(
          tester,
          size: const Size(1366, 1024),
          contentWidth: 1286,
          repository: _HotHomeRepository(rankingCount: count),
        );

        final gridFinder = find.byType(GridView);
        final grid = tester.widget<GridView>(gridFinder);
        expect(
          (grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount)
              .crossAxisCount,
          4,
        );
        expect(grid.childrenDelegate.estimatedChildCount, count == 2 ? 2 : 4);
        final cardWidth = tester.getSize(find.byType(ComicCard).first).width;
        expect(cardWidth, closeTo(146.25, 0.01));
        expect(
          tester.getSize(gridFinder).height,
          closeTo(cardWidth / 0.55, 0.01),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'hot wide large text fits without changing the single-line titles',
    (tester) async {
      await UserManager().setMangaHomeSource('hot');
      await mount(
        tester,
        size: const Size(1366, 1024),
        contentWidth: 1286,
        textScale: 2,
        repository: _HotHomeRepository(),
      );

      expect(find.byType(GridView), findsOneWidget);
      expect(tester.widget<Text>(find.text('推荐作品0')).maxLines, 1);
      expect(tester.widget<Text>(find.text('排行作品0')).maxLines, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'hot resize switches previews without losing fetched ranking data',
    (tester) async {
      await UserManager().setMangaHomeSource('hot');
      final repository = _HotHomeRepository();
      await mount(tester, size: const Size(1286, 1024), repository: repository);
      expect(
        tester
            .widget<GridView>(find.byType(GridView))
            .childrenDelegate
            .estimatedChildCount,
        12,
      );

      tester.view.physicalSize = const Size(600, 1024);
      await tester.pump();
      expect(find.byType(GridView), findsNothing);
      expect(
        tester
            .widget<SliverGrid>(find.byType(SliverGrid))
            .delegate
            .estimatedChildCount,
        6,
      );

      tester.view.physicalSize = const Size(1286, 1024);
      await tester.pump();
      expect(
        tester
            .widget<GridView>(find.byType(GridView))
            .childrenDelegate
            .estimatedChildCount,
        12,
      );
      expect(repository.calls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('empty copy home shows a message and can retry', (tester) async {
    final repository = _ControlledHomeRepository();
    await mount(tester, repository: repository);

    expect(find.text('暂无可显示内容'), findsOneWidget);
    expect(find.text('专题'), findsNothing);
    repository.data = _HomeRepository().data;
    await tester.tap(find.text('重试'));
    await tester.pump();
    await tester.pump();

    expect(find.text('测试作品'), findsOneWidget);
    expect(find.text('暂无可显示内容'), findsNothing);
    expect(repository.calls, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty copy cache does not hide the network failure', (
    tester,
  ) async {
    final repository = _ControlledHomeRepository()
      ..cached = const CopyMangaHomeData(home: CopyMangaHome())
      ..error = DioException(
        requestOptions: RequestOptions(path: '/home'),
        message: '连接超时',
        type: DioExceptionType.connectionTimeout,
      );
    await mount(tester, repository: repository);

    expect(find.text('连接超时'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
    expect(find.text('专题'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('copy refresh failure keeps content and retry clears the error', (
    tester,
  ) async {
    final repository = _ControlledHomeRepository()
      ..data = _HomeRepository().data;
    await mount(tester, repository: repository);
    repository.error = DioException(
      requestOptions: RequestOptions(path: '/home'),
      response: Response(
        requestOptions: RequestOptions(path: '/home'),
        statusCode: 503,
        data: {'code': 503, 'message': '服务器暂时不可用'},
      ),
      type: DioExceptionType.badResponse,
    );
    await tester
        .widget<RefreshIndicator>(find.byType(RefreshIndicator))
        .onRefresh();
    await tester.pump();

    expect(find.text('测试作品'), findsOneWidget);
    expect(find.text('刷新失败：服务器暂时不可用'), findsOneWidget);
    expect(find.byType(MaterialBanner), findsOneWidget);
    repository.error = null;
    await tester.tap(find.text('重试'));
    await tester.pump();
    await tester.pump();

    expect(find.text('测试作品'), findsOneWidget);
    expect(find.byType(MaterialBanner), findsNothing);
    expect(repository.calls, 3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cached copy content also reports an empty response', (
    tester,
  ) async {
    final repository = _ControlledHomeRepository()
      ..cached = _HomeRepository().data
      ..error = const EmptyCopyMangaHomeException();
    await mount(tester, repository: repository);

    expect(find.text('测试作品'), findsOneWidget);
    expect(find.text('刷新失败：暂无可显示内容'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('拷贝推荐横滑卡的 Hero 包含外框，封面按列宽绘制且飞行占位等大', (tester) async {
    await mount(tester);

    final heroFinder = find.byType(AppHero);
    final hero = tester.widget<AppHero>(heroFinder);
    expect(hero.tag, 'comicHero:copy-rec:test:0:cover');
    expect(hero.createRectTween, ComicHeroTags.createRectTween);
    final surface = hero.child as ComicCardSurface;
    final filter = surface.child as CoverBrightnessFilter;
    final image = filter.child as CoverImage;
    expect(image.width, tester.getSize(heroFinder).width);
    expect(image.height, double.infinity);

    const size = Size(97.5, 152.25);
    final placeholder =
        hero.placeholderBuilder!(tester.element(heroFinder), size, hero.child)
            as SizedBox;
    expect(placeholder.width, size.width);
    expect(placeholder.height, size.height);
    expect(placeholder.child, isNull);
  });

  testWidgets(
    'copy section is unframed and collapses without changing titles',
    (tester) async {
      await mount(tester);
      expect(find.byType(SectionHeader), findsOneWidget);
      final label = tester.widget<Text>(find.text('测试作品'));
      expect(label.maxLines, 1);
      final section = find
          .ancestor(
            of: find.byType(SectionHeader),
            matching: find.byType(Material),
          )
          .first;
      expect(tester.widget<Material>(section).color, Colors.transparent);

      await tester.tap(find.text('推荐'));
      await tester.pump();
      expect(UserManager().isCopyHomeSectionCollapsed('copy-rec'), isTrue);
      expect(find.text('测试作品').hitTestable(), findsNothing);

      await tester.tap(find.text('推荐'));
      await tester.pump();
      expect(UserManager().isCopyHomeSectionCollapsed('copy-rec'), isFalse);
      expect(find.text('测试作品').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('copy section header fits a narrow screen with large text', (
    tester,
  ) async {
    await mount(tester, textScale: 2);
    expect(find.text('推荐'), findsOneWidget);
    await tester.tap(find.text('推荐'));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('more opens the list without toggling the section', (
    tester,
  ) async {
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const HomePage()),
        GoRoute(
          path: '/copy/:kind',
          name: AppRoutes.copyMangaList,
          builder: (_, state) =>
              Scaffold(body: Text('list:${state.pathParameters['kind']}')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mangaHomeRepositoryProvider.overrideWithValue(_HomeRepository()),
        ],
        child: wrapWithApp(
          Router.withConfig(config: router),
          wrapInScaffold: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('更多'));
    await tester.pumpAndSettle();
    expect(find.text('list:recommendations'), findsOneWidget);
    expect(UserManager().isCopyHomeSectionCollapsed('copy-rec'), isFalse);
    expect(tester.takeException(), isNull);
  });
}
