import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/widgets/ink_sort_button.dart';
import 'package:kira/widgets/ordering_tile.dart';

import '../test_helpers.dart';

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  testWidgets('默认排序入口保留 ActionChip 和原有选中勾', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      wrapWithApp(
        Column(
          children: [
            InkSortButton(label: '收藏', onPressed: () => taps++),
            OrderingTile(
              icon: Icons.favorite_border,
              title: '收藏时间',
              subtitle: '按加入书架的时间排序',
              selected: true,
              onTap: () => taps++,
            ),
          ],
        ),
      ),
    );
    await tester.tap(find.byType(ActionChip));
    await tester.tap(find.text('收藏时间'));
    expect(taps, 2);
    expect(tester.widget<ListTile>(find.byType(ListTile)).selected, isTrue);
    expect(find.byIcon(AppGlyph.sort), findsOneWidget);
    expect(find.byIcon(AppGlyph.check), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    final theme = InkTheme.apply(ThemeData(brightness: brightness));
    final ink = theme.extension<InkTheme>()!;

    testWidgets('墨线 $brightness 排序按钮斜切、按下收影、保留触控高度', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        wrapWithApp(
          Center(
            child: InkSortButton(label: '阅读', onPressed: () => taps++),
          ),
          theme: theme,
        ),
      );
      final button = find.byType(InkSortButton);
      expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
      expect(find.byType(ActionChip), findsNothing);
      expect(find.byIcon(AppGlyph.sort), findsOneWidget);
      expect(
        find.descendant(
          of: button,
          matching: find.byWidgetPredicate(
            (w) => w is Transform && w.transform.entry(0, 1) < -0.18,
          ),
        ),
        findsOneWidget,
      );
      final shadow = find.descendant(
        of: button,
        matching: find.byWidgetPredicate(
          (w) =>
              w is DecoratedBox &&
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).boxShadow?.single.color ==
                  ink.shadow,
        ),
      );
      expect(shadow, findsOneWidget);
      final gesture = await tester.startGesture(tester.getCenter(button));
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump();
      expect(shadow, findsNothing);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(shadow, findsOneWidget);
      expect(taps, 1);
    });

    testWidgets('墨线 $brightness 排序选中行有描边、实影、勾选和可点击文字', (tester) async {
      String? tapped;
      await tester.pumpWidget(
        wrapWithApp(
          Column(
            children: [
              for (final label in ['收藏', '更新'])
                OrderingTile(
                  icon: Icons.history,
                  title: label,
                  subtitle: '排序说明',
                  selected: label == '收藏',
                  onTap: () => tapped = label,
                ),
            ],
          ),
          theme: theme,
        ),
      );
      final tiles = find.byType(OrderingTile);
      expect(
        find.descendant(of: tiles.first, matching: find.byIcon(AppGlyph.check)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tiles.last, matching: find.byIcon(AppGlyph.check)),
        findsNothing,
      );
      final frame = tester
          .widgetList<Ink>(
            find.descendant(of: tiles, matching: find.byType(Ink)),
          )
          .map((box) => box.decoration)
          .whereType<BoxDecoration>()
          .where((decoration) => decoration.boxShadow != null)
          .single;
      expect(frame.border, Border.all(color: ink.border, width: 2));
      expect(frame.boxShadow!.single.color, ink.shadow);
      expect(frame.boxShadow!.single.blurRadius, 0);
      expect(frame.boxShadow!.single.offset, const Offset(3, 3));
      await tester.tap(find.text('更新'));
      expect(tapped, '更新');
    });
  }
}
