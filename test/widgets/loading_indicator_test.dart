import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/theme/reader_chrome.dart';
import 'package:kira/widgets/app_loading_indicator.dart';
import 'package:kira/widgets/app_loading_indicator/ink_loading_painter.dart';

import '../test_helpers.dart';

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  for (final theme in [ThemeData.light(), InkTheme.apply(ThemeData.dark())]) {
    testWidgets('${theme.brightness} 图片占位放大到 64dp，黑色画布始终使用浅色墨线', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrapWithApp(
          const Column(
            children: [
              AppLoadingIndicator.image(),
              AppLoadingIndicator(),
              SizedBox.square(
                dimension: 36,
                child: AppLoadingIndicator.image(),
              ),
            ],
          ),
          theme: theme,
        ),
      );
      final indicators = find.byType(AppLoadingIndicator);
      expect(tester.getSize(indicators.at(0)), const Size.square(64));
      expect(tester.getSize(indicators.at(1)), const Size.square(48));
      expect(tester.getSize(indicators.at(2)), const Size.square(36));
      final image = tester.widget<CustomPaint>(
        find.descendant(
          of: indicators.first,
          matching: find.byType(CustomPaint),
        ),
      );
      final painter = image.painter as InkLoadingPainter;
      expect(painter.ink, ReaderChrome.onSurface);
      expect(painter.paper, ReaderChrome.surface);
      expect(painter.dark, isTrue);
    });
  }
}
