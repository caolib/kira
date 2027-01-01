import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/utils/toast.dart';

import '../test_helpers.dart';

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  for (final brightness in Brightness.values) {
    for (final useInk in [false, true]) {
      testWidgets('$brightness 漫绘=$useInk：操作结果只在漫绘下对图标单独着色', (tester) async {
        final base = ThemeData(brightness: brightness);
        final theme = useInk ? InkTheme.apply(base) : base;
        final ink = theme.extension<InkTheme>();
        final cs = theme.colorScheme;
        await tester.pumpWidget(wrapWithApp(const Text('页面'), theme: theme));
        final context = tester.element(find.text('页面'));
        for (final error in [false, true]) {
          showToast(context, '结果说明', isError: error);
          await tester.pumpAndSettle();
          final icon = tester.widget<Icon>(
            find.byIcon(error ? AppGlyph.errorOutline : AppGlyph.checkCircle),
          );
          final foreground = error
              ? cs.onErrorContainer
              : cs.onPrimaryContainer;
          expect(
            icon.color,
            ink == null
                ? foreground
                : error
                ? ink.danger
                : ink.success,
          );
          expect(
            tester.widget<Text>(find.text('结果说明')).style?.color,
            ink?.ink ?? foreground,
          );
          await tester.tap(find.text('结果说明'));
          await tester.pumpAndSettle();
          expect(find.text('结果说明'), findsNothing);
        }
      });
    }
  }
}
