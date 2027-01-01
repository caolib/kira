import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models/comic.dart' hide Theme;
import 'package:kira/pages/home_page.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/utils/cover_brightness_filter.dart';
import 'package:kira/widgets/app_hero.dart';
import 'package:kira/widgets/comic_card_surface.dart';
import 'package:kira/widgets/comic_cover_card.dart';
import 'package:kira/widgets/comic_hero_tags.dart';
import 'package:kira/widgets/cover_image.dart';
import 'package:kira/widgets/update_badge.dart';

import '../../test_helpers.dart';

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);
  final comic = Comic(
    name: '超长漫画标题仅占一行',
    pathWord: 'comic',
    cover: 'https://images.invalid/cover.jpg',
    datetimeUpdated: '2020-03-04',
    popular: 123456789,
  );

  testWidgets('首页网格卡未传标签时封面填满槽位但不参与 Hero 飞行', (tester) async {
    await tester.pumpWidget(
      wrapWithApp(
        SizedBox(
          width: 120,
          height: 210,
          child: ComicCard(comic: comic, onTap: () {}),
        ),
      ),
    );

    expect(find.byType(AppHero), findsNothing);
    expect(find.byType(Hero), findsNothing);
    final image = tester.widget<CoverImage>(find.byType(CoverImage));
    expect(image.url, comic.cover);
    expect(image.width, double.infinity);
    expect(image.height, double.infinity);
  });

  for (final home in [true, false]) {
    testWidgets('${home ? '首页' : '通用'}漫画卡保留封面 Hero、单行标题、窄列点击与减动效', (
      tester,
    ) async {
      var taps = 0;
      for (final reduced in [false, true]) {
        await tester.pumpWidget(
          wrapWithApp(
            MediaQuery(
              data: MediaQueryData(
                disableAnimations: reduced,
                textScaler: const TextScaler.linear(2),
              ),
              child: SizedBox(
                width: 80,
                height: 145,
                child: Stack(
                  children: [
                    if (home)
                      ComicCard(
                        comic: comic,
                        heroTagBase: 'source',
                        onTap: () => taps++,
                      )
                    else
                      ComicCoverCard(
                        comic: comic,
                        heroTagBase: 'source',
                        onTap: () => taps++,
                      ),
                    const UnreadBadge(),
                  ],
                ),
              ),
            ),
            theme: InkTheme.apply(ThemeData.light()),
          ),
        );
        expect(tester.takeException(), isNull);
        final surface = find.byType(ComicCardSurface);
        expect(surface, findsOneWidget);
        expect(find.byType(CoverBrightnessFilter), findsOneWidget);
        expect(
          tester.widget<AppHero>(find.byType(AppHero)).tag,
          ComicHeroTags.cover('source'),
        );
        expect(find.byType(Hero), reduced ? findsNothing : findsOneWidget);
        final title = tester.widget<Text>(find.text(comic.name));
        expect(title.maxLines, 1);
        expect(title.overflow, TextOverflow.ellipsis);
        expect(title.style?.fontWeight, FontWeight.w600);
        await tester.tapAt(tester.getCenter(find.text('未读')));
        await tester.tapAt(tester.getBottomRight(surface) - const Offset(1, 1));
      }
      expect(taps, 4);
    });
  }
}
