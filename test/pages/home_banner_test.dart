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
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/widgets/comic_card_surface.dart';
import 'package:kira/widgets/comic_hero_tags.dart';
import 'package:kira/widgets/crossfade_carousel.dart';
import 'package:kira/widgets/ink_panel_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';
import 'search_page_test_support.dart' show installSearchImageCache;

class _Repository extends MangaHomeRepository {
  final banners = [
    for (var i = 0; i < 2; i++)
      MangaBanner(
        cover: 'https://images.invalid/banner-$i.png',
        brief: '简介$i',
        outUuid: '$i',
        comic: Comic(name: '轮播作品$i', pathWord: 'banner-$i', cover: ''),
      ),
  ];

  @override
  Future<MangaHomeData?> loadAFromCache() => loadA();

  @override
  Future<MangaHomeData> loadA() async => MangaHomeData(
    home: MangaHome(banners: banners),
    ranking: const [],
  );

  @override
  Future<CopyMangaHomeData?> loadBFromCache() => loadB();

  @override
  Future<CopyMangaHomeData> loadB() async =>
      CopyMangaHomeData(home: CopyMangaHome(banners: banners));
}

Rect _expectHalfOverlap(WidgetTester tester, String title) {
  final carousel = find.byType(CrossfadeCarousel);
  // 直接量图片区域，排除图框的描边和硬影。
  final artwork = tester.getRect(
    find.descendant(
      of: carousel,
      matching: find.byWidgetPredicate(
        (w) => w is CustomPaint && w.foregroundPainter is InkPanelScreen,
      ),
    ),
  );
  final brush = tester.renderObject<RenderBox>(
    find
        .ancestor(of: find.text(title), matching: find.byType(CustomPaint))
        .first,
  );
  // 书名的笔刷有旋转，需检查变换后的整个外框。
  final titleBounds = MatrixUtils.transformRect(
    brush.getTransformTo(null),
    brush.paintBounds,
  );
  final overlap = artwork.intersect(titleBounds);
  expect(overlap.height / titleBounds.height, closeTo(.5, .01));
  expect(overlap.width, closeTo(titleBounds.width, .01));
  expect(tester.getRect(carousel).intersect(titleBounds), titleBounds);
  return titleBounds;
}

void _expectBannerLayout(WidgetTester tester, String title, String caption) {
  final carousel = find.byType(CrossfadeCarousel);
  final frame = tester.getRect(
    find.descendant(of: carousel, matching: find.byType(ComicCardSurface)),
  );
  final titleBounds = _expectHalfOverlap(tester, title);
  final brief = find.byWidgetPredicate(
    (w) => w is Text && w.semanticsLabel == caption,
  );
  final box = tester.getRect(
    find.ancestor(of: brief, matching: find.byType(Container)).first,
  );
  final captionBounds = box.expandToInclude(box.shift(const Offset(2, 2)));
  expect(titleBounds.overlaps(captionBounds), isFalse);
  final pager = find.descendant(
    of: carousel,
    matching: find.textContaining(RegExp(r'^\d+ / \d+$')),
  );
  expect(tester.getRect(pager).top, greaterThanOrEqualTo(titleBounds.bottom));
  final text = tester.widget<Text>(brief);
  if (text.data!.contains('\n')) {
    expect(captionBounds.left, greaterThanOrEqualTo(frame.right));
  } else {
    expect(captionBounds.top, greaterThanOrEqualTo(frame.bottom));
  }
  final bounds = tester.getRect(carousel);
  expect(bounds.intersect(captionBounds), captionBounds);
  expect(frame.width, greaterThanOrEqualTo(bounds.width * .8));
  expect(
    frame.height,
    greaterThanOrEqualTo((frame.width / (16 / 9)).clamp(140.0, 240.0) - 10),
  );
}

void main() {
  setUpAll(installSearchImageCache);
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  testWidgets('墨线轮播的十字旁白仅在末行能完整显示时竖排', (tester) async {
    SharedPreferences.setMockInitialValues({
      'manga_home_source': 'hot',
      'banner_visible': true,
    });
    await UserManager().init();
    const caption = '列车开往夏日的终点站';
    final repo = _Repository();
    repo.banners[0] = MangaBanner(
      cover: repo.banners.first.cover,
      brief: caption,
      outUuid: '0',
      comic: repo.banners.first.comic,
    );
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [mangaHomeRepositoryProvider.overrideWithValue(repo)],
        child: wrapWithApp(
          const HomePage(),
          theme: InkTheme.apply(ThemeData.light()),
          wrapInScaffold: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    void checkCaption(String expected) {
      final brief = find.byWidgetPredicate(
        (w) => w is Text && w.semanticsLabel == caption,
      );
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: brief, matching: find.byType(RichText)),
      );
      expect(paragraph.didExceedMaxLines, isFalse);
      expect(
        paragraph.size.height,
        greaterThanOrEqualTo(
          paragraph.getMaxIntrinsicHeight(paragraph.size.width),
        ),
      );
      expect(tester.widget<Text>(brief).data, expected);
      _expectBannerLayout(tester, '轮播作品0', caption);
    }

    checkCaption(caption);
    // 此时按字号乘行高估算会放得下，实际逐行取整后仍差一点。
    tester.view.physicalSize = const Size(424, 800);
    await tester.pumpAndSettle();
    checkCaption(caption);
    tester.view.physicalSize = const Size(460, 800);
    await tester.pumpAndSettle();
    checkCaption(caption.characters.join('\n'));
  });

  testWidgets('墨线单图的简介与书名相同时只留一行笔刷，不预留旁白或页码', (tester) async {
    SharedPreferences.setMockInitialValues({
      'manga_home_source': 'copy',
      'banner_visible': true,
    });
    await UserManager().init();
    final repo = _Repository();
    repo.banners
      ..removeLast()
      ..first = MangaBanner(
        cover: repo.banners.first.cover,
        brief: '轮播作品0',
        outUuid: '0',
        comic: repo.banners.first.comic,
      );
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(812, 600);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [mangaHomeRepositoryProvider.overrideWithValue(repo)],
        child: wrapWithApp(
          const HomePage(),
          theme: InkTheme.apply(ThemeData.light()),
          wrapInScaffold: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final carousel = find.byType(CrossfadeCarousel);
    final label = find.text('轮播作品0');
    expect(label, findsOneWidget);
    expect(find.text('01 / 01'), findsNothing);
    final brush = _expectHalfOverlap(tester, '轮播作品0');
    expect(tester.getRect(carousel).bottom - brush.bottom, lessThan(6));
    expect(tester.takeException(), isNull);
  });

  for (final source in ['hot', 'copy']) {
    testWidgets('$source 漫绘保留图文、真实页码和滑动，窄屏长标题与旁白不相交', (tester) async {
      SharedPreferences.setMockInitialValues({
        'manga_home_source': source,
        'banner_visible': true,
      });
      await UserManager().init();
      final repo = _Repository();
      const longTitle = '为了明天的蝉鸣我又一次回到了那年夏天的车站';
      const caption = '收信人是猫';
      const summary = '这是一段很长的横排简介，放不下时应当省略。';
      repo.banners[0] = MangaBanner(
        cover: repo.banners.first.cover,
        brief: caption,
        outUuid: '0',
        comic: Comic(name: longTitle, pathWord: 'banner-0', cover: ''),
      );
      repo.banners[1] = MangaBanner(
        cover: repo.banners.last.cover,
        brief: summary,
        outUuid: '1',
        comic: Comic(name: '夏日回声', pathWord: 'banner-1', cover: ''),
      );
      final dark = source == 'copy';
      final theme = InkTheme.apply(dark ? ThemeData.dark() : ThemeData.light());
      tester.view.physicalSize = const Size(320, 760);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [mangaHomeRepositoryProvider.overrideWithValue(repo)],
          child: wrapWithApp(
            const HomePage(),
            theme: theme,
            wrapInScaffold: false,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                disableAnimations: dark,
                textScaler: TextScaler.linear(dark ? 2 : 1),
              ),
              child: child!,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final carousel = find.byType(CrossfadeCarousel);
      final initialBounds = tester.getRect(carousel);
      _expectBannerLayout(tester, longTitle, caption);
      expect(find.text('01 / 02'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) => w is CustomPaint && w.foregroundPainter is InkPanelScreen,
        ),
        findsOneWidget,
      );
      final brief = find.byWidgetPredicate(
        (w) => w is Text && w.semanticsLabel == caption,
      );
      expect(
        tester.widget<Text>(brief).data,
        dark ? caption : caption.split('').join('\n'),
      );
      expect(
        tester.getRect(brief).overlaps(tester.getRect(find.text(longTitle))),
        isFalse,
      );
      expect(
        tester.widget<Text>(find.text(longTitle)).style?.color,
        theme.extension<InkTheme>()!.onSolid,
      );
      await tester.drag(carousel, const Offset(-210, 0));
      await tester.pumpAndSettle();
      expect(tester.getRect(carousel), initialBounds);
      _expectBannerLayout(tester, '夏日回声', summary);
      expect(find.text('02 / 02'), findsOneWidget);
      expect(find.text('夏日回声'), findsOneWidget);
      expect(tester.widget<Text>(find.text(summary)).maxLines, 1);
      tester.view.physicalSize = const Size(812, 600);
      await tester.pumpAndSettle();
      // 拷贝切入双栏会重建轮播，检查实际显示的那一页。
      if (find.text('01 / 02').evaluate().isNotEmpty) {
        _expectBannerLayout(tester, longTitle, caption);
      } else {
        expect(find.text('02 / 02'), findsOneWidget);
        _expectBannerLayout(tester, '夏日回声', summary);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('$source 首页轮播保留布局、标题与点击跳转，图片单独微缩放', (tester) async {
      SharedPreferences.setMockInitialValues({
        'manga_home_source': source,
        'banner_visible': true,
      });
      await UserManager().init();
      ComicDetailExtra? extra;
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const HomePage()),
          GoRoute(
            path: '/comic/:pathWord',
            name: AppRoutes.comicDetail,
            builder: (_, state) {
              if (state.extra case final ComicDetailExtra value) extra = value;
              return Scaffold(
                body: Text('详情:${state.pathParameters['pathWord']}'),
              );
            },
          ),
        ],
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        router.dispose();
      });
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            mangaHomeRepositoryProvider.overrideWithValue(_Repository()),
          ],
          child: wrapWithApp(
            Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(source == 'copy' ? 2 : 1),
                ),
                child: Theme(
                  data: ThemeData(
                    brightness: source == 'copy'
                        ? Brightness.dark
                        : Brightness.light,
                  ),
                  child: Router.withConfig(config: router),
                ),
              ),
            ),
            wrapInScaffold: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final carousel = find.byType(CrossfadeCarousel);
      expect(carousel, findsOneWidget);
      expect(find.text('轮播作品0'), findsOneWidget);
      expect(find.text('简介0'), findsOneWidget);
      final titleText = tester.widget<Text>(find.text('轮播作品0'));
      final briefText = tester.widget<Text>(find.text('简介0'));
      final cs = Theme.of(tester.element(find.text('轮播作品0'))).colorScheme;
      if (source == 'copy') {
        expect(titleText.style?.color, cs.onSurface);
        expect(briefText.style?.color, cs.onSurfaceVariant);
      } else {
        expect(titleText.style?.color, Colors.white);
        expect(briefText.style?.color, Colors.white.withValues(alpha: 0.85));
      }
      final bounds = tester.getRect(carousel);
      expect(bounds.width, 343);
      expect(bounds.height, closeTo(343 / (16 / 9) + 8, 0.01));

      tester.view.physicalSize = const Size(812, 375);
      await tester.pumpAndSettle();
      final dragBounds = tester.getRect(carousel);
      expect(dragBounds.width, greaterThan(0));
      expect(dragBounds.width, lessThanOrEqualTo(780));
      expect(
        dragBounds.height,
        closeTo((dragBounds.width / (16 / 9)).clamp(140.0, 240.0) + 8, 0.01),
      );
      expect(tester.takeException(), isNull);

      final gesture = await tester.startGesture(tester.getCenter(carousel));
      await gesture.moveBy(const Offset(-30, 0));
      await gesture.moveBy(const Offset(-160, 0));
      await tester.pump();
      expect(tester.getRect(carousel), dragBounds);
      final transforms = find.descendant(
        of: carousel,
        matching: find.byType(Transform),
      );
      expect(
        find.ancestor(of: find.text('轮播作品1'), matching: transforms),
        findsNothing,
      );
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text('轮播作品1'), findsOneWidget);
      expect(find.text('简介1'), findsOneWidget);
      await tester.tap(find.text('轮播作品1'));
      await tester.pumpAndSettle();
      expect(find.text('详情:banner-1'), findsOneWidget);
      expect(extra?.initialComic?.pathWord, 'banner-1');
      expect(
        extra?.heroTagBase,
        ComicHeroTags.base(
          scope: source == 'copy' ? 'copy-banner' : 'home-banner',
          pathWord: 'banner-1',
          index: 0,
        ),
      );
      expect(tester.takeException(), isNull);
    });
  }
}
