import 'package:flutter_test/flutter_test.dart';
import 'package:kira/utils/double_page_layout.dart';

void main() {
  group('DoublePageLayout 首图单页', () {
    final layout = DoublePageLayout.fromPageCounts([5, 4]);

    test('跨页数量按「首图单独 + 其余两页一组」计算', () {
      // 5 页：1 + 5 ~/ 2 = 3；4 页：1 + 4 ~/ 2 = 3。
      expect(layout.spreadsInChapter(0), 3);
      expect(layout.spreadsInChapter(1), 3);
      expect(layout.spreadCount, 6);
    });

    test('首图独占第一个跨页', () {
      expect(layout.pagesInSpread(0), [(chapterIndex: 0, imageIndex: 0)]);
      expect(layout.pagesInSpread(1), [
        (chapterIndex: 0, imageIndex: 1),
        (chapterIndex: 0, imageIndex: 2),
      ]);
      expect(layout.pagesInSpread(2), [
        (chapterIndex: 0, imageIndex: 3),
        (chapterIndex: 0, imageIndex: 4),
      ]);
    });

    test('章节末页独占一个跨页，不跨章拼合', () {
      // 第二章 4 页 = [0] [1,2] [3]，最后一页单独。
      expect(layout.pagesInSpread(3), [(chapterIndex: 1, imageIndex: 0)]);
      expect(layout.pagesInSpread(5), [(chapterIndex: 1, imageIndex: 3)]);
    });

    test('页码到跨页的映射可往返', () {
      for (var chapter = 0; chapter < layout.chapterCount; chapter++) {
        final pages = chapter == 0 ? 5 : 4;
        for (var image = 0; image < pages; image++) {
          final spread = layout.spreadIndexOf(chapter, image);
          final anchors = layout.pagesInSpread(spread);
          expect(
            anchors,
            contains((chapterIndex: chapter, imageIndex: image)),
            reason: '第 $chapter 话第 ${image + 1} 页应出现在跨页 $spread',
          );
          expect(layout.spreadStart(spread).chapterIndex, chapter);
        }
      }
    });

    test('单页章节只占一个跨页', () {
      final single = DoublePageLayout.fromPageCounts([1]);
      expect(single.spreadCount, 1);
      expect(single.pagesInSpread(0), [(chapterIndex: 0, imageIndex: 0)]);
    });
  });

  group('DoublePageLayout 无首图单页', () {
    final layout = DoublePageLayout.fromPageCounts([4, 3], coverAlone: false);

    test('从第一页起两页一组', () {
      expect(layout.spreadCount, 2 + 2);
      expect(layout.pagesInSpread(0), [
        (chapterIndex: 0, imageIndex: 0),
        (chapterIndex: 0, imageIndex: 1),
      ]);
      expect(layout.pagesInSpread(1), [
        (chapterIndex: 0, imageIndex: 2),
        (chapterIndex: 0, imageIndex: 3),
      ]);
      // 3 页的章节：[0,1] [2]
      expect(layout.pagesInSpread(2), [
        (chapterIndex: 1, imageIndex: 0),
        (chapterIndex: 1, imageIndex: 1),
      ]);
      expect(layout.pagesInSpread(3), [(chapterIndex: 1, imageIndex: 2)]);
    });
  });

  test('空链不产生跨页', () {
    final empty = DoublePageLayout.fromPageCounts(const []);
    expect(empty.spreadCount, 0);
    expect(empty.pagesInSpread(0), isEmpty);
    expect(empty.spreadStart(0), (chapterIndex: 0, imageIndex: 0));
  });

  group('DoublePageLayout 续读锚点', () {
    List<int> indexSequence(DoublePageLayout layout, int spreads) => [
      for (var spread = 0; spread < spreads; spread++)
        for (final page in layout.pagesInSpread(spread)) page.imageIndex,
    ];

    test('锚点恰好落在自然配对的首页上，分组保持不变', () {
      // 20 页 + 首图单页：自然分组是 [0] [1,2] [3,4]…[9,10]…，
      // 下标 9 本来就是跨页首页，锚定它不该改变任何配对。
      final natural = DoublePageLayout.fromPageCounts([20]);
      final anchored = DoublePageLayout.fromPageCounts(
        [20],
        anchor: (chapterIndex: 0, imageIndex: 9),
      );

      expect(
        indexSequence(anchored, anchored.spreadCount),
        indexSequence(natural, natural.spreadCount),
      );
      expect(anchored.spreadIndexOf(0, 9), natural.spreadIndexOf(0, 9));
    });

    test('锚点落在自然配对的第二页时，从锚点往回配对而不是把它前一页拆出来', () {
      // 下标 10 在第 11 页，自然分组里是 [9,10] 的第二页。
      // 锚定后续读落点是第 11 页：锚点起 [10,11] 正向配对，锚点之前
      // 从锚点往回配对 [8,9][6,7][4,5][2,3]，剩下下标 1、0 单独成组。
      final layout = DoublePageLayout.fromPageCounts(
        [20],
        anchor: (chapterIndex: 0, imageIndex: 10),
      );

      expect(layout.spreadCount, 11);
      expect(layout.spreadStart(layout.spreadIndexOf(0, 10)).imageIndex, 10);
      expect(
        [
          for (final page in layout.pagesInSpread(layout.spreadIndexOf(0, 10)))
            page.imageIndex,
        ],
        [10, 11],
      );
      // 锚点之前与锚点同一奇偶；落单页全部集中在章首，章节中间没有半屏空白。
      expect(
        [for (final page in layout.pagesInSpread(5)) page.imageIndex],
        [8, 9],
      );
      expect(
        [for (final page in layout.pagesInSpread(4)) page.imageIndex],
        [6, 7],
      );
      expect(
        [for (final page in layout.pagesInSpread(2)) page.imageIndex],
        [2, 3],
      );
      expect(layout.pagesInSpread(1).single.imageIndex, 1);
      expect(layout.pagesInSpread(0).single.imageIndex, 0);
    });

    test('锚点页本身是横向大图时独占一个跨页', () {
      final layout = DoublePageLayout.fromPageCounts(
        [20],
        anchor: (chapterIndex: 0, imageIndex: 10),
        widePages: {(0, 10)},
      );

      final spread = layout.spreadIndexOf(0, 10);
      expect(layout.pagesInSpread(spread).single.imageIndex, 10);
      expect(
        [for (final page in layout.pagesInSpread(spread + 1)) page.imageIndex],
        [11, 12],
      );
    });

    test('锚点之前有未解码的横向大图时，锚点位置不由它决定', () {
      // 下标 1 是大图：它会把后面的配对整体后移一位，但续读落点仍在下标 10。
      final layout = DoublePageLayout.fromPageCounts(
        [20],
        anchor: (chapterIndex: 0, imageIndex: 10),
        widePages: {(0, 1)},
      );

      expect(layout.pagesInSpread(1).single.imageIndex, 1);
      expect(layout.spreadStart(layout.spreadIndexOf(0, 10)).imageIndex, 10);
    });

    test('锚点只作用于所在章节，其余章节照旧', () {
      final layout = DoublePageLayout.fromPageCounts(
        [5, 5],
        anchor: (chapterIndex: 1, imageIndex: 2),
      );

      // 第一章没有锚点，仍是 [0] [1,2] [3,4]。
      expect(
        [for (final page in layout.pagesInSpread(1)) page.imageIndex],
        [1, 2],
      );
      // 第二章从锚点 2 起：下标 1 落单，2 起两两配对。
      final secondStart = layout.spreadsInChapter(0);
      expect(layout.spreadStart(secondStart).imageIndex, 0);
      expect(layout.pagesInSpread(secondStart + 1).single.imageIndex, 1);
      expect(layout.spreadStart(secondStart + 2).imageIndex, 2);
    });

    test('任意锚点下每页都恰好出现一次', () {
      for (var anchor = 0; anchor < 20; anchor++) {
        final layout = DoublePageLayout.fromPageCounts(
          [20],
          anchor: (chapterIndex: 0, imageIndex: anchor),
        );
        final seen = <int>[];
        for (var spread = 0; spread < layout.spreadCount; spread++) {
          for (final page in layout.pagesInSpread(spread)) {
            seen.add(page.imageIndex);
          }
        }
        expect(seen, [
          for (var i = 0; i < 20; i++) i,
        ], reason: '锚点 $anchor 下页面顺序或数量不对');
      }
    });

    test('任意锚点下都不会在章节中间留下单页跨页', () {
      // 单页跨页只允许出现在章首（封面/扉页）或章末（页数凑不满一组），
      // 章节中间出现单页就是「半屏空白」，往回翻时最扎眼。
      for (var anchor = 0; anchor < 20; anchor++) {
        final layout = DoublePageLayout.fromPageCounts(
          [20],
          anchor: (chapterIndex: 0, imageIndex: anchor),
        );
        final last = layout.spreadCount - 1;
        for (var spread = 0; spread < layout.spreadCount; spread++) {
          final pages = layout.pagesInSpread(spread);
          if (pages.length == 1) {
            expect(
              spread == 0 || spread == 1 || spread == last,
              isTrue,
              reason: '锚点 $anchor 下第 $spread 个跨页只有单页',
            );
          }
        }
        // 锚点页必须是自己那一组的首页。
        expect(
          layout.spreadStart(layout.spreadIndexOf(0, anchor)).imageIndex,
          anchor,
          reason: '锚点 $anchor 不是跨页首页',
        );
      }
    });
  });
}
