import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/widgets/back_to_top_button.dart';

import '../test_helpers.dart';

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  for (final useInk in [true, false]) {
    testWidgets('紧凑布局下回顶按钮边缘可点，阴影不响应（墨线 $useInk）', (tester) async {
      final base = ThemeData(visualDensity: VisualDensity.compact);
      final theme = useInk ? InkTheme.apply(base) : base;
      var taps = 0;
      await tester.pumpWidget(
        wrapWithApp(
          Center(child: BackToTopButton(onPressed: () => taps++)),
          theme: theme,
        ),
      );
      final button = find.byType(FilledButton);
      final rect = tester.getRect(button);
      expect(rect.size, const Size.square(48));
      final surface = tester.widget<Material>(
        find.descendant(of: button, matching: find.byType(Material)),
      );
      expect(
        surface.color,
        theme.extension<InkTheme>()?.paper ?? base.colorScheme.primaryContainer,
      );
      await tester.tapAt(rect.centerRight - const Offset(1, 0));
      expect(taps, 1);
      await tester.tapAt(rect.centerRight + const Offset(1, 0));
      expect(taps, 1);
    });
  }
}
