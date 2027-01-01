import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/widgets/app_sheet.dart';
import 'package:kira/widgets/ink_heading.dart';
import 'package:kira/widgets/ink_illustration.dart';

import '../test_helpers.dart';

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  for (final brightness in Brightness.values) {
    testWidgets('$brightness 斜切框使用墨色文字，手绘和操作区互不相交', (tester) async {
      final theme = InkTheme.apply(ThemeData(brightness: brightness));
      final ink = theme.extension<InkTheme>()!;
      await tester.pumpWidget(
        wrapWithApp(
          const InkHeading(
            slot: 'home/recommended',
            title: '推荐',
            icon: Icons.auto_awesome,
            titleStyle: TextStyle(fontSize: 18, color: Colors.blue),
            trailing: Icon(Icons.expand_more),
            seed: 15,
          ),
          theme: theme,
        ),
      );
      final label = tester.widget<Text>(find.text('推荐'));
      expect(label.style!.color, ink.ink);
      expect(label.style!.fontSize, 18);
      expect(
        tester.widget<Icon>(find.byIcon(Icons.auto_awesome)).color,
        ink.ink,
      );
      expect(
        find.descendant(
          of: find.byType(InkStamp),
          matching: find.byWidgetPredicate(
            (w) => w is CustomPaint && w.painter != null,
          ),
        ),
        findsOneWidget,
      );
      final rect = tester.getRect(find.byType(InkIllustration));
      expect(
        rect.left,
        greaterThan(tester.getRect(find.byType(InkStamp)).right),
      );
      expect(
        rect.right,
        lessThan(tester.getRect(find.byIcon(Icons.expand_more)).left),
      );
    });
  }

  testWidgets('仅把手下的漫绘标题框向右下伸出，普通标题仍向右上伸出', (tester) async {
    await tester.pumpWidget(
      wrapWithApp(
        const Column(
          children: [
            AppSheetHandle(),
            AppSheetHeader(title: '评论'),
            AppSheetHeader(title: '无把手', followsHandle: false),
            InkHeading(title: '分区', slot: 'section', illustrate: false),
          ],
        ),
        theme: InkTheme.apply(ThemeData.dark()),
      ),
    );
    for (final title in ['评论', '无把手', '分区']) {
      final stamp = find.widgetWithText(InkStamp, title);
      final size = tester.getSize(stamp);
      final upper = Offset(size.width - 4, 4);
      final lower = Offset(size.width - 4, size.height - 4);
      final down = title == '评论';
      expect(
        stamp,
        paints..path(
          includes: [down ? lower : upper],
          excludes: [down ? upper : lower],
        ),
        reason: title,
      );
    }
  });

  testWidgets('窄屏大字先隐藏手绘，操作保持可见且可点击', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      wrapWithApp(
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2.5)),
          child: SizedBox(
            width: 172,
            child: InkHeading(
              title: '这是很长的排序标题',
              icon: Icons.sort,
              slot: 'sheet/sort',
              trailing: IconButton(
                onPressed: () => taps++,
                icon: const Icon(Icons.close),
              ),
            ),
          ),
        ),
        theme: InkTheme.apply(ThemeData.light()),
      ),
    );
    expect(find.byType(InkIllustration), findsNothing);
    expect(
      tester.getRect(find.byType(InkStamp)).right,
      lessThan(tester.getRect(find.byType(IconButton)).left),
    );
    expect(
      tester.widget<Text>(find.text('这是很长的排序标题')).overflow,
      TextOverflow.ellipsis,
    );
    await tester.tap(find.byIcon(Icons.close));
    expect(taps, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('320 宽大字的弹层和定高书架标签不裁字或提前省略', (tester) async {
    await tester.pumpWidget(
      wrapWithApp(
        const MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(2.5)),
          child: SizedBox(
            width: 320,
            child: Column(
              children: [
                AppSheetHeader(title: '排序方式', illustrationSlot: 'sort'),
                SizedBox(
                  width: 160,
                  height: 76,
                  child: InkHeading(
                    title: '选择下载章节',
                    titleStyle: TextStyle(fontSize: 16, letterSpacing: .15),
                    slot: 'sheet/download',
                  ),
                ),
                SizedBox(width: 96, height: 40, child: InkStamp(title: '本地')),
                SizedBox(width: 96, height: 40, child: InkStamp(title: '轻小说')),
              ],
            ),
          ),
        ),
        theme: InkTheme.apply(ThemeData.light()),
      ),
    );
    for (final title in ['排序方式', '选择下载章节', '本地', '轻小说']) {
      final text = find.text(title);
      final frame = tester.getRect(find.widgetWithText(InkStamp, title));
      final p = tester.renderObject<RenderParagraph>(text);
      expect(p.didExceedMaxLines, isFalse, reason: title);
      expect(
        p.size.height,
        greaterThanOrEqualTo(p.getMaxIntrinsicHeight(p.size.width)),
      );
      final rect = MatrixUtils.transformRect(
        p.getTransformTo(null),
        p.paintBounds,
      );
      expect(frame.contains(rect.topLeft), isTrue, reason: title);
      expect(frame.contains(rect.bottomRight), isTrue, reason: title);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('章标可在窄标签和无界横排中独立使用', (tester) async {
    await tester.pumpWidget(
      wrapWithApp(
        const Column(
          children: [
            SizedBox(
              width: 72,
              height: 34,
              child: InkStamp(title: '轻小说 (123)'),
            ),
            Row(children: [InkStamp(title: '漫画 (5)')]),
            InkHeading(slot: 'heading', title: '排序', illustrate: false),
          ],
        ),
        theme: InkTheme.apply(ThemeData.dark()),
      ),
    );
    expect(find.byType(InkStamp), findsNWidgets(3));
    expect(find.byType(InkIllustration), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
