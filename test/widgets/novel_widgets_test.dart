import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models/novel.dart';
import 'package:kira/models/novel_reading_progress.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/utils/cover_brightness_filter.dart';
import 'package:kira/widgets/comic_card_surface.dart';
import 'package:kira/widgets/cover_image.dart';
import 'package:kira/widgets/cover_placeholder.dart';
import 'package:kira/widgets/cover_selection_badge.dart';
import 'package:kira/widgets/ink_illustration.dart';
import 'package:kira/widgets/novel_hero_tags.dart';
import 'package:kira/widgets/novel_widgets.dart';
import 'package:kira/widgets/update_badge.dart';

import '../test_helpers.dart';

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);
  final ink = InkTheme.apply(ThemeData.light());
  const book = NovelBook(
    name: '很长的小说名需要省略',
    pathWord: 'book',
    datetimeUpdated: '2020-03-04',
  );

  testWidgets('小说封面 Hero 只包含一个外框与亮度层，保留点击、长按和减动效', (tester) async {
    var taps = 0;
    var presses = 0;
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
                  NovelBookCard(
                    book: book,
                    subtitle: '上次阅读到这里',
                    heroTagBase: 'source',
                    onTap: () => taps++,
                    onLongPress: () => presses++,
                  ),
                  const UpdateBadge(),
                ],
              ),
            ),
          ),
          theme: ink,
        ),
      );
      expect(tester.takeException(), isNull);
      final surface = find.byType(ComicCardSurface);
      expect(surface, findsOneWidget);
      expect(find.byType(CoverBrightnessFilter), findsOneWidget);
      if (reduced) {
        expect(find.byType(Hero), findsNothing);
      } else {
        final hero = tester.widget<Hero>(find.byType(Hero));
        expect(hero.tag, NovelHeroTags.cover('source'));
        expect(
          find.ancestor(of: surface, matching: find.byType(Hero)),
          findsOneWidget,
        );
      }
      final title = tester.widget<Text>(find.text(book.name));
      expect(title.maxLines, 1);
      expect(title.overflow, TextOverflow.ellipsis);
      expect(
        tester.getTopLeft(find.text(book.name)).dy,
        greaterThan(tester.getBottomRight(surface).dy),
      );
      await tester.tapAt(tester.getCenter(find.text('更新')));
      await tester.longPressAt(tester.getCenter(find.text('更新')));
    }
    expect(taps, 2);
    expect(presses, 2);
  });

  testWidgets('本地封面不回退联网，选中标记与复用封面不会重复加框', (tester) async {
    await tester.pumpWidget(
      wrapWithApp(
        const SizedBox(
          width: 100,
          height: 190,
          child: NovelBookCard(
            book: book,
            onTap: null,
            selected: true,
            cover: NovelCover(
              url: 'https://images.invalid/book',
              localPath: '',
            ),
          ),
        ),
        theme: ink,
      ),
    );
    expect(find.byType(CoverImage), findsNothing);
    expect(find.byType(CoverPlaceholder), findsOneWidget);
    expect(find.byType(ComicCardSurface), findsOneWidget);
    expect(find.byType(CoverSelectionBadge), findsOneWidget);

    await tester.pumpWidget(
      wrapWithApp(const NovelCover(url: '', withSurface: false), theme: ink),
    );
    expect(find.byType(ComicCardSurface), findsNothing);
    expect(find.byType(CoverBrightnessFilter), findsOneWidget);
  });

  testWidgets('续读卡只给封面加一层墨线框', (tester) async {
    await tester.pumpWidget(
      wrapWithApp(
        NovelProgressCard(
          progress: NovelReadingProgress(
            pathWord: book.pathWord,
            name: book.name,
            cover: '',
            volumeId: '1',
            volumeName: '第一卷',
            chapterName: '序',
            updatedAt: DateTime(2026),
          ),
          onRead: () {},
        ),
        theme: ink,
      ),
    );
    expect(find.byType(ComicCardSurface), findsOneWidget);
    expect(tester.getSize(find.byType(ComicCardSurface)), const Size(66, 90));
  });

  testWidgets('默认和漫绘的小说空状态共用 Tabler 书本图标', (tester) async {
    const empty = NovelEmptyView(message: '暂无分卷');
    await tester.pumpWidget(wrapWithApp(empty, theme: ThemeData.light()));
    expect(find.byIcon(AppGlyph.novel), findsOneWidget);
    await tester.pumpWidget(wrapWithApp(empty, theme: ink));
    await tester.pumpAndSettle();
    expect(find.byIcon(AppGlyph.novel), findsOneWidget);
  });

  testWidgets('空状态放进 SliverFillRemaining 可测量，手绘位置稳定，窄屏先隐藏', (tester) async {
    Future<void> pump(ThemeData theme, double width) async {
      await tester.pumpWidget(
        wrapWithApp(
          SizedBox(
            width: width,
            child: const CustomScrollView(
              slivers: [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: NovelEmptyView(
                    message: '暂无评论',
                    icon: Icons.chat_bubble_outline,
                  ),
                ),
              ],
            ),
          ),
          theme: theme,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    final illustration = find.byType(InkIllustration);
    final paint = find.descendant(
      of: illustration,
      matching: find.byType(CustomPaint),
    );
    await pump(ink, 320);
    expect(paint, findsOneWidget);
    final slot = tester.widget<InkIllustration>(illustration).slot;
    final icon = find.byIcon(Icons.chat_bubble_outline);
    final center = tester.getCenter(icon);
    expect(
      tester.getTopLeft(paint).dx,
      greaterThan(tester.getBottomRight(icon).dx),
    );
    await pump(InkTheme.apply(ThemeData.dark()), 320);
    expect(tester.widget<InkIllustration>(illustration).slot, slot);
    await pump(ink, 140);
    expect(paint, findsNothing);
    expect(icon, findsOneWidget);
    await pump(ThemeData.light(), 320);
    expect(illustration, findsNothing);
    expect(tester.getCenter(icon), center);
  });

  testWidgets('空状态在短屏大字下仍能滚动并操作', (tester) async {
    var pressed = false;
    await tester.pumpWidget(
      wrapWithApp(
        SizedBox(
          width: 235,
          height: 180,
          child: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: NovelEmptyView(
              message: '请登录后查看书架',
              icon: Icons.person_outline,
              action: FilledButton(
                onPressed: () => pressed = true,
                child: const Text('登录'),
              ),
            ),
          ),
        ),
        theme: ink,
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('登录'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('登录'));
    expect(pressed, isTrue);
  });
}
