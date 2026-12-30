import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/theme/app_status_colors.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/widgets/update_badge.dart';

import '../test_helpers.dart';

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  for (final brightness in Brightness.values) {
    testWidgets('墨线 $brightness 双层爆炸标与反差未读标，窄列大字不截断且可穿透', (tester) async {
      final theme = InkTheme.apply(ThemeData(brightness: brightness));
      final ink = theme.extension<InkTheme>()!;
      final dark = brightness == Brightness.dark;
      final outline = dark ? ink.ink : ink.paper;
      final fill = dark ? ink.paper : ink.solid;
      var taps = 0;
      for (final update in [true, false]) {
        await tester.pumpWidget(
          wrapWithApp(
            MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2.5)),
              child: SizedBox(
                width: 58,
                height: 105,
                child: Stack(
                  key: const ValueKey('stack'),
                  children: [
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => taps++,
                      child: const SizedBox.expand(),
                    ),
                    if (update) const UpdateBadge() else const UnreadBadge(),
                  ],
                ),
              ),
            ),
            theme: theme,
            locale: const Locale.fromSubtags(
              languageCode: 'zh',
              scriptCode: 'Hant',
            ),
          ),
        );
        final badge = find.byType(update ? UpdateBadge : UnreadBadge);
        final label = find.text(update ? '更新' : '未讀');
        expect(
          tester.widget<Text>(label).style!.color,
          update ? outline : fill,
        );
        final shape = find.descendant(
          of: badge,
          matching: find.byType(update ? CustomPaint : DecoratedBox),
        );
        final bounds = tester.getRect(find.byKey(const ValueKey('stack')));
        final box = tester.renderObject<RenderBox>(shape);
        final transform = box.getTransformTo(null);
        final painted = MatrixUtils.transformRect(
          transform,
          Offset.zero & box.size,
        );
        expect(bounds.contains(painted.topLeft), isTrue);
        expect(bounds.contains(painted.bottomRight), isTrue);
        if (update) {
          expect(transform.entry(1, 0), greaterThan(0));
          expect(
            shape,
            paints
              ..path(color: outline)
              ..path(color: fill),
          );
        } else {
          final decoration =
              tester.widget<DecoratedBox>(shape).decoration as BoxDecoration;
          expect(decoration.color, outline);
          expect(decoration.border!.top.color, fill);
          expect(decoration.borderRadius, isNull);
        }
        await tester.tapAt(tester.getCenter(label));
        expect(tester.takeException(), isNull);
      }
      expect(taps, 2);
    });
  }

  testWidgets('默认主题保留原有彩色角标', (tester) async {
    await tester.pumpWidget(
      wrapWithApp(
        const Row(
          children: [
            SizedBox.square(
              dimension: 100,
              child: Stack(children: [UpdateBadge()]),
            ),
            SizedBox.square(
              dimension: 100,
              child: Stack(children: [UnreadBadge()]),
            ),
          ],
        ),
      ),
    );
    for (final (type, color) in [
      (UpdateBadge, AppStatusColors.updateAccent),
      (UnreadBadge, AppStatusColors.unreadAccent),
    ]) {
      final container = tester.widget<Container>(
        find.descendant(
          of: find.byType(type),
          matching: find.byType(Container),
        ),
      );
      expect((container.decoration as BoxDecoration).color, color);
    }
  });
}
