import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kira/api/api_client.dart';
import 'package:kira/models/api_ordering.dart';
import 'package:kira/models/comic.dart' hide Theme;
import 'package:kira/models/user_manager.dart';
import 'package:kira/pages/home_page.dart' show ComicCard;
import 'package:kira/pages/ranking_page.dart';
import 'package:kira/pages/recommend_page.dart';
import 'package:kira/routing/route_contracts.dart';
import 'package:kira/widgets/back_to_top_button.dart';
import 'package:kira/widgets/comic_card_skeleton.dart';
import 'package:kira/widgets/error_retry_view.dart';
import 'package:kira/widgets/load_more_footer.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';
import 'search_page_test_support.dart';

class _ListingApi extends ControlledMangaApi {
  final recommendationLimits = <int>[];

  @override
  Future<List<Comic>> getRecommendations({
    int pos = 2201202,
    int limit = 24,
    int offset = 0,
  }) async {
    recommendationLimits.add(limit);
    final request = PendingComicRequest(source: 'recommend', offset: offset);
    listings.add(request);
    return (await request.response.future).list;
  }
}

// 请求和骨架动画可能在途，不等待所有动画停止。
Future<void> _pump(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

void main() {
  late ApiClient original;
  late _ListingApi api;
  setUpAll(installSearchImageCache);
  setUp(() async {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({'app_logging_enabled': false});
    await UserManager().init();
    original = ApiClient();
    api = _ListingApi();
    ApiClient.setTestInstance(SearchTestApiClient(api));
  });
  tearDown(() {
    ApiClient.setTestInstance(original);
    teardownSecureCredentialStoreForTest();
  });

  for (final (name, page) in [
    ('排行', const RankingPage()),
    ('推荐', const RecommendPage()),
  ]) {
    testWidgets('$name 首屏失败、重试中与空页保留原展示', (tester) async {
      await tester.pumpWidget(wrapWithApp(page, wrapInScaffold: false));
      expect(find.byType(ComicCardSkeleton), findsWidgets);
      api.listings.single.fail();
      await _pump(tester);
      expect(find.textContaining('受控请求失败'), findsOneWidget);
      expect(
        find.byType(CustomScrollView),
        page is RankingPage ? findsOneWidget : findsNothing,
      );
      await tester.tap(find.text('重试'));
      await _pump(tester);
      expect(find.byType(ErrorRetryView), findsNothing);
      expect(
        find.byType(ComicCardSkeleton),
        page is RankingPage ? findsWidgets : findsNothing,
      );
      expect(api.listings.map((r) => r.offset), [0, 0]);
      api.listings.last.succeed([], total: 9);
      await _pump(tester);
      expect(
        find.text('暂无漫画'),
        page is RankingPage ? findsOneWidget : findsNothing,
      );
      expect(find.byType(LoadMoreFooter), findsNothing);
    });

    testWidgets('$name 回顶阈值、距底 300 内自动追加且在途不重发', (tester) async {
      await tester.pumpWidget(wrapWithApp(page, wrapInScaffold: false));
      api.listings.single.succeed(List.generate(42, (i) => '作品$i'), total: 43);
      await _pump(tester);
      final controller = tester
          .widget<CustomScrollView>(find.byType(CustomScrollView))
          .controller!;
      controller.jumpTo(400);
      await tester.pump();
      expect(find.byType(BackToTopButton), findsNothing);
      controller.jumpTo(401);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(BackToTopButton), findsOneWidget);
      await tester.tap(find.byType(BackToTopButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(controller.offset, 0);
      final end = controller.position.maxScrollExtent;
      controller.jumpTo(end - 300);
      expect(api.listings, hasLength(1));
      controller.jumpTo(end - 299);
      controller.jumpTo(end);
      expect(api.listings.map((r) => r.offset), [0, 42]);
      api.listings.last.succeed(['追加']);
      await _pump(tester);
    });
  }

  testWidgets('排行以首屏总数为准，追加空页保留入口，重复项按实际数量推进', (tester) async {
    await tester.pumpWidget(
      wrapWithApp(const RankingPage(), wrapInScaffold: false),
    );
    expect(api.listings.single.ordering, ApiOrdering.datetimeUpdated);
    api.listings.single.succeed(['同书'], total: 3);
    await _pump(tester);
    final more = find.text('加载更多（1/3）');
    await tester.tap(more);
    await tester.pump();
    expect(find.byType(ComicCardSkeleton), findsNWidgets(6));
    api.listings.last.succeed([], total: 1);
    await _pump(tester);
    await tester.tap(more);
    api.listings.last.succeed(['同书', '另一本'], total: 8);
    await _pump(tester);
    expect(api.listings.map((r) => r.offset), [0, 1, 1]);
    expect(find.text('同书'), findsNWidgets(2));
    expect(find.byType(LoadMoreFooter), findsNothing);
    await tester.tap(find.text('热度'));
    await tester.pump();
    expect(find.byType(ComicCard), findsNothing);
    expect(find.byType(ComicCardSkeleton), findsWidgets);
    expect(api.listings.last.ordering, ApiOrdering.popular);
    expect(api.listings.last.offset, 0);
    api.listings.last.succeed(['热门']);
    await _pump(tester);
    expect(find.text('热门'), findsOneWidget);
  });

  testWidgets('推荐短页可继续，追加失败原位重试，重复项计入偏移，空页停止', (tester) async {
    await tester.pumpWidget(
      wrapWithApp(const RecommendPage(), wrapInScaffold: false),
    );
    api.listings.single.succeed(['同书']);
    await _pump(tester);
    final more = find.text('加载更多');
    await tester.tap(more);
    api.listings.last.fail();
    await _pump(tester);
    expect(find.text('同书'), findsOneWidget);
    expect(find.textContaining('受控请求失败'), findsOneWidget);
    await tester.tap(more);
    await tester.pump();
    expect(find.textContaining('受控请求失败'), findsNothing);
    api.listings.last.succeed(['同书']);
    await _pump(tester);
    expect(
      tester
          .widgetList<ComicCard>(find.byType(ComicCard))
          .map((card) => card.heroTagBase),
      ['comicHero:recommend:同书:0', 'comicHero:recommend:同书:1'],
    );
    await tester.tap(more);
    api.listings.last.succeed([]);
    await _pump(tester);
    expect(api.listings.map((r) => r.offset), [0, 1, 1, 2]);
    expect(api.recommendationLimits, everyElement(21));
    expect(find.byType(LoadMoreFooter), findsNothing);
  });

  testWidgets('主题排行按热度加载，卡片向详情传递对应条目及带序号的 Hero 标识', (tester) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const RankingPage.theme(
            themePathWord: 'adventure',
            themeName: '冒险',
          ),
        ),
        GoRoute(
          path: '/comic/:pathWord',
          name: AppRoutes.comicDetail,
          builder: (_, _) => const Scaffold(body: Text('详情')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      wrapWithApp(Router.withConfig(config: router), wrapInScaffold: false),
    );
    await _pump(tester);
    expect(api.listings.single.theme, 'adventure');
    expect(api.listings.single.ordering, ApiOrdering.popular);
    api.listings.single.succeed(['first', 'second']);
    await _pump(tester);
    final card = tester.widget<ComicCard>(find.byType(ComicCard).last);
    expect(card.heroTagBase, 'comicHero:theme-adventure:second:1');
    await tester.tap(find.text('second'));
    await tester.pumpAndSettle();
    final state = GoRouterState.of(tester.element(find.text('详情')));
    expect(state.pathParameters['pathWord'], 'second');
    final extra = state.extra as ComicDetailExtra;
    expect(extra.initialComic, same(card.comic));
    expect(extra.heroTagBase, card.heroTagBase);
  });
}
