import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/pages/comic_detail_page.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/utils/cover_brightness_filter.dart';
import 'package:kira/widgets/book_detail_header.dart';
import 'package:kira/widgets/comic_card_surface.dart';
import 'package:kira/widgets/cover_image.dart';
import 'package:kira/widgets/ink_illustration.dart';

import '../test_helpers.dart';
import 'search_page_test_support.dart' show installSearchImageCache;

void main() {
  setUpAll(installSearchImageCache);

  for (final dark in [true, false]) {
    testWidgets('墨线详情深色 $dark 复用封面做黑白横幅，大字号标题移到封面下方', (tester) async {
      const url = 'https://images.invalid/book.jpg';
      for (final scale in [1.0, 2.0]) {
        await tester.pumpWidget(
          wrapWithApp(
            Center(
              child: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: const SizedBox(
                  width: 288,
                  child: BookDetailHeader(
                    coverUrl: url,
                    cover: DetailCover(child: CoverImage(url: url)),
                    info: DetailTitle(name: '夏日回声和很长的副标题', slot: 'test'),
                  ),
                ),
              ),
            ),
            theme: InkTheme.apply(dark ? ThemeData.dark() : ThemeData.light()),
          ),
        );
        expect(
          tester
              .widgetList<CoverImage>(find.byType(CoverImage))
              .map((w) => w.url),
          [url, url],
        );
        final jacket = tester.getRect(find.byType(DetailCover));
        final title = tester.getRect(find.byType(DetailTitle));
        expect(jacket.size, const Size(120, 160));
        expect(jacket.overlaps(title), isFalse);
        expect(title.top > jacket.bottom, scale > 1);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('墨线深色 $dark 续读书签与已下载、进度条和多选同时可见', (tester) async {
      final theme = InkTheme.apply(dark ? ThemeData.dark() : ThemeData.light());
      final ink = theme.extension<InkTheme>()!;
      var taps = 0;
      for (final selected in [false, true]) {
        await tester.pumpWidget(
          wrapWithApp(
            Center(
              child: SizedBox(
                width: 128,
                height: chapterTileExtent(1),
                child: ChapterCard(
                  name: '第12话',
                  subtitle: '已读',
                  isSelected: selected,
                  isLastRead: true,
                  isRead: true,
                  isDownloaded: true,
                  progressRatio: .5,
                  onTap: () => taps++,
                ),
              ),
            ),
            theme: theme,
          ),
        );
        await tester.pumpAndSettle();
        final marker = find.byIcon(AppGlyph.chapterMarker);
        final downloaded = find.byIcon(AppGlyph.check);
        expect(
          tester.getRect(marker).overlaps(tester.getRect(downloaded)),
          isFalse,
        );
        final color = selected
            ? theme.colorScheme.onSecondaryContainer
            : ink.onSolid;
        expect(tester.widget<Icon>(marker).color, color);
        expect(tester.widget<Text>(find.text('第12话')).style?.color, color);
        expect(
          tester.widget<Icon>(downloaded).color,
          selected ? ink.onSolid : ink.success,
        );
        final bar = tester.widget<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator),
        );
        expect(bar.value, .5);
        expect(bar.color, selected ? isNull : ink.onSolid);
        await tester.tapAt(tester.getCenter(marker));
        expect(tester.takeException(), isNull);
      }
      expect(taps, 2);
    });
  }

  for (final enabled in [true, false]) {
    testWidgets('墨线 $enabled 详情图框不改变尺寸，窄标题优先显示文本', (tester) async {
      await tester.pumpWidget(
        wrapWithApp(
          const Column(
            children: [
              DetailCover(child: SizedBox.expand()),
              SizedBox(
                width: 85,
                child: DetailTitle(
                  name: '长书名长书名长书名长书名长书名',
                  slot: 'comic.detail.title',
                ),
              ),
              SizedBox(
                width: 150,
                height: 52,
                child: ChapterCard(
                  name: '第 1 章',
                  isSelected: false,
                  isLastRead: false,
                  isRead: false,
                  isDownloaded: true,
                  onTap: null,
                ),
              ),
            ],
          ),
          theme: enabled ? InkTheme.apply(ThemeData.dark()) : ThemeData.light(),
        ),
      );
      expect(tester.getSize(find.byType(DetailCover)), const Size(120, 160));
      expect(find.byType(CoverBrightnessFilter), findsOneWidget);
      expect(
        find.byType(ComicCardSurface),
        enabled ? findsOneWidget : findsNothing,
      );
      expect(
        find.byType(InkIllustration),
        enabled ? findsOneWidget : findsNothing,
      );
      expect(tester.getSize(find.textContaining('长书名')).width, 85);
      final icon = tester.widget<Icon>(find.byIcon(AppGlyph.check));
      final ink = InkTheme.maybeOf(tester.element(find.byType(ChapterCard)));
      expect(icon.color, ink?.onSolid ?? Colors.white);
      final decoration =
          tester
                  .widget<AnimatedContainer>(
                    find
                        .descendant(
                          of: find.byType(ChapterCard),
                          matching: find.byType(AnimatedContainer),
                        )
                        .first,
                  )
                  .decoration!
              as BoxDecoration;
      expect(decoration.boxShadow!.single.blurRadius, enabled ? 0 : 14);
      expect(tester.takeException(), isNull);
    });
  }

  test('chapterTileExtent 默认与缩小字号时保持 52 下限', () {
    expect(chapterTileExtent(1.0), 52);
    expect(chapterTileExtent(0.85), 52);
  });

  test('chapterTileExtent 在溢出临界点之后随字号增长', () {
    // 内容高度 ≈ 14 + 33.5s，s≈1.14 起超过 52；1.25 对应 Windows 常见 125% 缩放
    expect(chapterTileExtent(1.25), greaterThan(52));
    expect(chapterTileExtent(1.5), greaterThan(chapterTileExtent(1.25)));
  });

  group('comicDetailUsesTwoPane 横竖屏断点', () {
    test('竖屏手机不分栏', () {
      expect(comicDetailUsesTwoPane(const Size(360, 800)), isFalse);
      expect(comicDetailUsesTwoPane(const Size(412, 915)), isFalse);
    });

    test('窄于 640 的横屏不分栏（避免小屏分栏后两侧都太挤）', () {
      expect(comicDetailUsesTwoPane(const Size(639, 360)), isFalse);
    });

    test('宽 ≥640 且宽 > 高时分栏', () {
      expect(comicDetailUsesTwoPane(const Size(640, 360)), isTrue);
      expect(comicDetailUsesTwoPane(const Size(1280, 720)), isTrue);
      expect(comicDetailUsesTwoPane(const Size(1920, 1080)), isTrue);
    });

    test('正方形/接近正方形不分栏', () {
      expect(comicDetailUsesTwoPane(const Size(800, 800)), isFalse);
    });
  });

  group('comicDetailInfoPaneWidth 左栏宽度', () {
    test('夹在 300~420 之间并随窗口增长', () {
      expect(comicDetailInfoPaneWidth(const Size(640, 360)), 300);
      expect(comicDetailInfoPaneWidth(const Size(1000, 500)), 360);
      expect(comicDetailInfoPaneWidth(const Size(1280, 720)), 420);
      expect(comicDetailInfoPaneWidth(const Size(1920, 1080)), 420);
    });
  });

  for (final scale in [1.0, 1.25, 1.5]) {
    testWidgets('ChapterCard 在 ${scale}x 文字缩放下不纵向溢出', (tester) async {
      await tester.pumpWidget(
        wrapWithApp(
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: Center(
                child: SizedBox(
                  // 窄列（maxCrossAxisExtent 150 / 宽屏多列）下的典型卡片宽度
                  width: 136,
                  height: chapterTileExtent(scale),
                  child: ChapterCard(
                    name: '第277话 试看',
                    subtitle: '已读 · 33P',
                    isSelected: false,
                    isLastRead: true,
                    isRead: true,
                    isDownloaded: false,
                    onTap: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('第277话 试看'), findsOneWidget);
    });
  }
}
