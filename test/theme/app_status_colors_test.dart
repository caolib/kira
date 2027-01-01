import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/theme/app_status_colors.dart';
import 'package:kira/theme/ink_theme.dart';

import '../test_helpers.dart';

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  for (final brightness in Brightness.values) {
    testWidgets('$brightness 浏览页跟随墨线，阅读环境保留状态色', (tester) async {
      final base = ThemeData(brightness: brightness);
      final themed = InkTheme.apply(base);
      await tester.pumpWidget(
        wrapWithApp(
          const Column(
            children: [
              Text('浏览'),
              ReaderTheme(child: Text('阅读')),
            ],
          ),
          theme: themed,
        ),
      );
      final page = tester.element(find.text('浏览'));
      final reader = tester.element(find.text('阅读'));
      final ink = InkTheme.maybeOf(page)!;
      expect(AppStatusColors.successOf(page), ink.success);
      expect(AppStatusColors.warningOf(page), ink.warning);
      expect(AppStatusColors.infoOf(page), ink.info);
      expect(AppStatusColors.hotOf(page), ink.ink);
      expect(
        AppStatusColors.successOf(reader),
        AppStatusColors.success(base.colorScheme),
      );
      expect(
        AppStatusColors.warningOf(reader),
        AppStatusColors.warning(base.colorScheme),
      );
      expect(AppStatusColors.infoOf(reader), base.colorScheme.primary);
      expect(AppStatusColors.hotOf(reader), AppStatusColors.hotAccent);
    });
  }
}
